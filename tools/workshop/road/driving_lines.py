"""Lines followed by the automatic drivers: race opponents and assisted driving.

For each point of the axis of the route (every 6 m, route.json), three offsets from the axis, positive to the right
coming from Grenoble:
- closed road: the whole road is allowed; the line that turns the least, touching the inside of the bends;
- outward, inward: the same, without leaving the right-hand lane (in the driving direction), when there is traffic.
Where the road is one-way, the three are the same.

Writes driving_lines.bin: number of points, then for each point the three offsets (m), the curvature of each line (1/m,
positive to the left coming from Grenoble), the vertical curvature of the road (1/m, negative on a crest) and the half
width (m).
"""

import numpy as np
from scipy import sparse
from scipy.linalg import cho_solve_banded, cholesky_banded
from scipy.ndimage import gaussian_filter1d, minimum_filter1d

from workshop.paths import ASSETS
from workshop.route_file import RouteFile

EDGE = 1.35  # from the middle of the car to the edge of the road (m): 35 cm of margin for the widest car
MIDDLE = 1.15  # from the middle of the car to the centre line, when keeping to one's lane (m)
SMOOTHNESS = 0.02  # weight of the changes of offset, against that of the curvature
PENALTY = 0.02  # of the ADMM method: weight of the difference between its two solutions
ROUNDS = 1500
SIDEWAYS, FASTEST = 6.5, 40.0  # of a good driver, for the ideal times printed (m/s², m/s)


def straightest_line(axis, right, low, high):
    """Offsets, between `low` and `high`, that give the smallest possible curvature.

    Bounded least squares, solved by the ADMM method: a free solution (banded matrix) and a bounded one get closer.
    """
    count = len(axis)
    second = sparse.diags([1.0, -2.0, 1.0], [0, 1, 2], shape=(count - 2, count))
    first = sparse.diags([-1.0, 1.0], [0, 1], shape=(count - 1, count))
    high = np.maximum(high, low + 0.02)
    bends = [second @ sparse.diags(right[:, k]) for k in (0, 1)]
    hessian = sum(bend.T @ bend for bend in bends) + SMOOTHNESS**2 * first.T @ first
    gradient = sum(bend.T @ (second @ axis[:, k]) for k, bend in enumerate(bends))
    matrix = (hessian + PENALTY * sparse.identity(count)).todia()
    factor = cholesky_banded(np.stack([np.r_[np.zeros(k), matrix.diagonal(k)] for k in (2, 1, 0)]))
    bounded, gap = np.zeros(count), np.zeros(count)
    for _ in range(ROUNDS):
        free = cho_solve_banded((factor, False), PENALTY * (bounded - gap) - gradient)
        bounded = np.clip(free + gap, low, high)
        gap += free - bounded
    print(f"   difference between the two solutions: {np.abs(free - bounded).max():.3f} m")
    return bounded


def curvature(points):
    """1/m, positive to the left. points: x = east, z = south."""
    step = np.diff(points, axis=0)
    heading = np.unwrap(np.arctan2(-step[:, 1], step[:, 0]))
    length = np.hypot(*step.T)
    turn = np.diff(heading) / ((length[1:] + length[:-1]) / 2)
    return gaussian_filter1d(np.r_[turn[0], turn, turn[-1]], 0.8)


def one_way_points(route):
    """True where the route is one-way, with a small margin."""
    found = np.zeros(len(route.points), bool)
    kilometre = np.arange(len(route.points)) * route.step / 1000
    for start, end in route.one_way:
        found |= (kilometre >= start - 0.012) & (kilometre <= end + 0.012)
    return found


def print_ideal_time(name, line_curvature, step):
    radius = 1 / np.maximum(np.abs(line_curvature), 1e-6)
    speed = np.minimum(np.sqrt(SIDEWAYS * radius), FASTEST)
    print(
        f"{name:13s} shortest radius {radius.min():5.1f} m, bends under 40 m: {(radius < 40).sum() * step:5.0f} m, "
        f"ideal time at {SIDEWAYS} m/s² sideways: {(step / speed).sum() / 60:.1f} min"
    )


def main():
    route = RouteFile()
    axis, step = route.points[:, [0, 2]], route.step
    tangent = np.gradient(axis, axis=0)
    tangent /= np.hypot(*tangent.T)[:, None]
    right = np.c_[-tangent[:, 1], tangent[:, 0]]
    one_way = one_way_points(route)
    edge = np.maximum(minimum_filter1d(route.half_width, 3) - EDGE, 0.3)
    middle = np.minimum(MIDDLE + route.half_median, edge - 0.1)
    lines = [
        straightest_line(axis, right, -edge, edge),
        straightest_line(axis, right, np.where(one_way, -edge, middle), edge),
        straightest_line(axis, right, -edge, np.where(one_way, edge, -middle)),
    ]
    curvatures = [curvature(axis + right * line[:, None]) for line in lines]
    altitude = gaussian_filter1d(route.points[:, 1], 1.5)
    vertical = np.gradient(np.gradient(altitude, step), step)
    table = np.stack([*lines, *curvatures, vertical, route.half_width], 1)
    (ASSETS / "driving_lines.bin").write_bytes(np.array([len(axis)], "<i4").tobytes() + table.astype("<f4").tobytes())
    for name, of_line in zip(("axis", "closed road", "outward", "inward"), [curvature(axis), *curvatures], strict=True):
        print_ideal_time(name, of_line, step)
