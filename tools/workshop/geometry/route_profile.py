"""Long profile of the route: altitude of the road, and where it leaves the ground (tunnels, galleries, bridges).

The relief of IGN gives the altitude of the road wherever it lies on the ground; it sometimes shifts the platform on
steep slopes, and knows nothing of the tunnels and the bridges. A linear programme finds the road closest to it that a
real road could be.
"""

from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass

import numpy as np
from scipy.ndimage import binary_closing, binary_opening, gaussian_filter1d
from scipy.optimize import linprog
from scipy.sparse import csr_matrix, diags, eye, hstack, vstack
from scipy.spatial import cKDTree

from workshop.frame import STEP
from workshop.road.model import Tunnel
from workshop.road.tunnels.shape import GALLERY, look_of
from workshop.shapes.polylines import distances_along, runs

STEEPEST = 0.13
SHARPEST_HUMP = 0.0035  # change of slope per metre
UNKNOWN_WEIGHT = 0.02  # of the points where the ground does not give the altitude of the road, others counting for 1
SECTION, OVERLAP = 2400, 300  # points solved together, points shared by two sections
ON_THE_ROADWAY = (-1.5, 0, 1.5)  # offsets where the ground is read (m)
BURIED = 5  # the road is in a tunnel when the ground is higher than it by this much (m)
RAISED = 1.2  # a bridge is one when the road is higher than the ground by this much (m)


@dataclass
class Profile:
    """One value for each point of the route."""

    altitude: np.ndarray  # of the road (m)
    surveyed_ground: np.ndarray  # altitude of the relief (m)
    in_tunnel: np.ndarray  # closed or open on one side
    in_gallery: np.ndarray
    on_bridge: np.ndarray
    tunnels: list

    @property
    def in_closed_tunnel(self):
        return self.in_tunnel & ~self.in_gallery

    @property
    def at_grade(self):
        return ~self.in_closed_tunnel & ~self.on_bridge

    def fill(self):
        """Height of the road above the relief, where the relief has to be brought to it (m)."""
        apart = self.in_closed_tunnel | self.on_bridge
        return gaussian_filter1d(np.where(apart, 0, self.altitude - self.surveyed_ground), 2) * ~apart


def draw_profile(relief, segments, path, line, tags, say):
    """Altitude of the road, tunnels and bridges."""
    level = np.array([segments[n].level for n in line.segment])
    in_tunnel = tags.marked("tunnel", ("yes", "avalanche_protector")) | (level < 0)
    in_tunnel = binary_closing(np.pad(in_tunnel, 3), iterations=2)[3:-3]
    on_bridge = (level > 0) | tags.marked("bridge", ("yes",))
    ground = np.mean([relief(*line.beside(offset).T) for offset in ON_THE_ROADWAY], axis=0)
    altitude, known = _altitude(ground, in_tunnel, on_bridge, _surveyed_road(segments, path, line))
    gap = np.abs(altitude - ground)[known]
    say(
        f"long profile: median distance to the ground {np.median(gap):.2f} m, "
        f"95th percentile {np.percentile(gap, 95):.1f} m, max {gap.max():.1f} m"
    )
    above_ground = altitude - ground
    in_tunnel = _completed_tunnels(in_tunnel, level, above_ground)
    on_bridge = binary_closing(np.pad(on_bridge & (above_ground > RAISED), 5), iterations=3)
    on_bridge = binary_opening(on_bridge, iterations=1)[5:-5] & ~in_tunnel
    found = _describe_tunnels(in_tunnel, tags)
    in_gallery = np.zeros(len(in_tunnel), bool)
    for tunnel in found:
        in_gallery[tunnel.start : tunnel.end] = tunnel.look == GALLERY
    return Profile(altitude, ground, in_tunnel, in_gallery, on_bridge, found)


def _surveyed_road(segments, path, line):
    """Altitude of the road in BD TOPO, precise on the structures: value and distance of the nearest measure."""
    measures = []
    for n, _ in path:
        points = segments[n].points
        done = distances_along(points)
        every_metre = np.arange(0, done[-1], 1.0)
        measures.append(np.stack([np.interp(every_metre, done, points[:, k]) for k in range(3)], 1))
    measures = np.vstack(measures)
    measures = measures[np.isfinite(measures[:, 2]) & (measures[:, 2] > 50)]
    distance, nearest = cKDTree(measures[:, :2]).query(line.axis)
    return measures[nearest, 2], distance


def _altitude(ground, in_tunnel, on_bridge, surveyed_road):
    """Altitude of the road, and the points where the ground gives it."""
    on_ground = ~(np.convolve(in_tunnel, np.ones(9), "same") > 0) & ~(np.convolve(on_bridge, np.ones(3), "same") > 0)
    altitude, distance = surveyed_road
    points = np.arange(len(ground))
    elsewhere = np.where(distance < 15, altitude, np.interp(points, points[on_ground], ground[on_ground]))
    # a "bridge" at ground level is an ordinary road
    known = on_ground | on_bridge & ~in_tunnel & (np.abs(elsewhere - ground) < 0.8)
    wanted = np.where(known, ground, elsewhere)
    return gaussian_filter1d(_fit_by_sections(wanted, known), 3, mode="nearest"), known


def _fit_by_sections(wanted, known):
    """Solves by overlapping sections (fast), then blends them together."""
    n = len(wanted)
    total, weights = np.zeros(n), np.zeros(n)

    def solve(start):
        section = slice(start, min(n, start + SECTION + OVERLAP))
        return start, _fit(wanted[section], known[section])

    with ThreadPoolExecutor(6) as pool:
        for start, altitude in pool.map(solve, range(0, max(1, n - OVERLAP), SECTION)):
            end = start + len(altitude)
            weight = np.ones(len(altitude))
            if start:
                weight[:OVERLAP] = np.linspace(0, 1, OVERLAP + 2)[1:-1]
            if end < n:
                weight[-OVERLAP:] = np.linspace(1, 0, OVERLAP + 2)[1:-1]
            total[start:end] += weight * altitude
            weights[start:end] += weight
    return total / weights


def _fit(wanted, known):
    """Altitudes as close as possible to those wanted (in absolute difference, hence not sensitive to outliers), with a
    limited slope and curvature. Unknowns: the altitudes, then their distances to those wanted.
    """
    n = len(wanted)
    mean = wanted.mean()
    identity = eye(n, format="csr")
    slope = diags([-1.0, 1.0], [0, 1], shape=(n - 1, n), format="csr")
    curvature = diags([1.0, -2.0, 1.0], [0, 1, 2], shape=(n - 2, n), format="csr")

    def alone(matrix):
        """A constraint on the altitudes only."""
        return hstack([matrix, csr_matrix(matrix.shape)])

    constraints = vstack(
        [
            hstack([identity, -identity]),
            hstack([-identity, -identity]),
            alone(slope),
            alone(-slope),
            alone(curvature),
            alone(-curvature),
        ],
        format="csc",
    )
    difference = wanted - mean
    steepest = np.full(2 * (n - 1), STEEPEST * STEP)
    sharpest = np.full(2 * (n - 2), SHARPEST_HUMP * STEP**2)
    solution = linprog(
        np.r_[np.zeros(n), np.where(known, 1.0, UNKNOWN_WEIGHT)],
        A_ub=constraints,
        b_ub=np.concatenate([difference, -difference, steepest, sharpest]),
        bounds=[(None, None)] * n + [(0, None)] * n,
        method="highs-ipm",
        options=dict(presolve=True),
    )
    if solution.status != 0:
        raise RuntimeError(f"long profile: {solution.message}")
    return solution.x[:n] + mean


def _completed_tunnels(in_tunnel, level, above_ground):
    """Misplaced portals: extended as long as the mountain is clearly above the road. The short tunnels that BD TOPO
    does not know are arches or porches.
    """
    for a, b in runs(in_tunnel):
        if (b - a) * STEP < 60 and not (level[a:b] < 0).any():
            in_tunnel[a:b] = False
    buried = above_ground < -BURIED
    for _ in range(80):
        in_tunnel |= buried & np.any([np.roll(in_tunnel, shift) for shift in (1, -1, 2, -2)], axis=0)
    return binary_closing(np.pad(in_tunnel, 9), iterations=5)[9:-9]


def _describe_tunnels(in_tunnel, tags):
    """Name and look of each tunnel, from the way in its middle."""
    found = []
    for a, b in runs(in_tunnel):
        middle = tags.tags[(a + b) // 2]
        name = tags.names[(a + b) // 2] if middle.get("tunnel") else ""
        end = min(b, len(in_tunnel) - 1)
        look = look_of(name, middle.get("tunnel") == "avalanche_protector")
        found.append(Tunnel(a, end, look, name))
    return found
