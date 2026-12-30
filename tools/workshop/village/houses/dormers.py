"""Dormers: small gables and sheds that the laser model shows above the main slopes of a roof, with clean lines."""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import label
from shapely.ops import polygonize

from workshop.village.houses.roof_planes import THICKNESS, altitude
from workshop.village.houses.roof_slopes import Slope

LOWEST = 0.3  # above the slope (m)
FEWEST_CELLS = 10
NARROWEST, WIDEST = 1.4, 9.5  # m
LEAST_FILLED = 0.36  # part of its rectangle that a dormer covers: less is a tree or an aerial
GENTLEST_ROOF = 0.2  # slope of the roofs that have dormers
WORST_MISFIT = 0.3  # m
GABLE_FROM = 0.25  # slope of its two sides
NEAR_EDGE = 1.0  # a dormer this close to the wall continues it (m)
REACH = 30.0  # m
LONGEST_BACK = 1.5  # what a dormer may have behind the last place where the laser sees it (m)
SLIVER = 0.02  # m²
LARGEST_WINDOW = 1.3  # m


class Dormer(NamedTuple):
    planes: list  # one, or two on each side of a ridge
    outlines: list  # rectangle of each plane
    foot: np.ndarray  # middle of its front, on the ground
    outward: np.ndarray  # direction of its front
    width: float
    on_wall: bool  # its front continues the wall below

    def top(self, u):
        """Altitude of its roof above its front, at u from its middle."""
        across = np.array([self.outward[1], -self.outward[0]])
        x, y = self.foot + across * u
        return float(min(altitude(plane, x, y) for plane in self.planes))

    def opening(self, low):
        """(width, bottom, height) of the window that its front may hold above this altitude, or None."""
        width = min(LARGEST_WINDOW, self.width - 0.6)
        top = min(self.top(-width / 2), self.top(width / 2)) - THICKNESS - 0.12
        height = min(LARGEST_WINDOW, top - low - 0.25)
        return (width, top - height, height) if height > 0.45 else None


class _Frame(NamedTuple):
    """Downhill (s) and across (t), from a place on a slope."""

    origin: np.ndarray
    down: np.ndarray
    across: np.ndarray

    def places(self, s, t):
        return self.origin + np.multiply.outer(s, self.down) + np.multiply.outer(t, self.across)

    def plane(self, along, over, height):
        """The plane height + along s + over t."""
        normal = along * self.down + over * self.across
        return np.r_[normal, height - normal @ self.origin]

    def rectangle(self, s0, s1, t0, t1):
        return shapely.Polygon(self.places(np.array([s0, s1, s1, s0]), np.array([t0, t0, t1, t1])))


def _gable(s, t, z, middle):
    """(misfit, over, height of the ridge) of a horizontal ridge in the middle."""
    matrix = np.c_[-np.abs(t - middle), np.ones(len(t))]
    (steepness, ridge), *_ = np.linalg.lstsq(matrix, z, rcond=None)
    return np.median(np.abs(matrix @ (steepness, ridge) - z)), steepness, ridge


def _shed(s, z):
    matrix = np.c_[s, np.ones(len(s))]
    (along, height), *_ = np.linalg.lstsq(matrix, z, rcond=None)
    return np.median(np.abs(matrix @ (along, height) - z)), along, height


def _read(places, z, plane, footprint):
    """The dormer that these places of the laser model show on a slope, or None."""
    steepness = np.hypot(plane[0], plane[1])
    down = -np.asarray(plane[:2]) / steepness
    frame = _Frame(places.mean(0), down, np.array([-down[1], down[0]]))
    s, t = (places - frame.origin) @ frame.down, (places - frame.origin) @ frame.across
    (s0, s1), (t0, t1) = (np.percentile(q, (2, 98)) + (-0.25, 0.25) for q in (s, t))
    width = t1 - t0
    if not NARROWEST < width < WIDEST or len(s) * 0.25 < LEAST_FILLED * width * (s1 - s0):
        return None
    middles = (t0 + t1) / 2 + np.linspace(-0.15, 0.15, 7) * width
    (misfit, over, ridge), middle = min(((_gable(s, t, z, m), m) for m in middles), key=lambda fit: fit[0][0])
    flat_misfit, along, height = _shed(s, z)
    is_gable = over > GABLE_FROM and misfit < 0.8 * flat_misfit
    if min(misfit, flat_misfit) > WORST_MISFIT or (not is_gable and abs(along) > 1.2):
        return None
    top = altitude(plane, *frame.origin)  # of the slope below
    back = (top - ridge) / steepness if is_gable else (top - height) / max(steepness + along, 0.1)
    back = float(np.clip(back, s0 - LONGEST_BACK, s0 + 1.0))
    if is_gable:
        half = max(middle - t0, t1 - middle)
        t0, t1 = middle - half, middle + half
        planes = [frame.plane(0.0, side * over, ridge - side * over * middle) for side in (1, -1)]
        parts = [(t0, middle), (middle, t1)]
    else:
        planes, parts = [frame.plane(along, 0.0, height)], [(t0, t1)]
    front = frame.origin + down * s1 + frame.across * (t0 + t1) / 2
    on_wall = not footprint.contains(shapely.Point(front + down * NEAR_EDGE))
    end = s1 + REACH if on_wall else s1
    return Dormer(planes, [frame.rectangle(back, end, *part) for part in parts], front, down, t1 - t0, on_wall)


def find_dormers(slopes, scan, inside, footprint):
    """slopes: the main ones; inside: cells of the roof."""
    x, y = scan.x[inside], scan.y[inside]
    owner = np.full(inside.shape, -1)
    above = np.zeros(inside.shape)
    for k, (outline, plane) in enumerate(slopes):
        if np.hypot(plane[0], plane[1]) > GENTLEST_ROOF:
            seen = np.zeros(inside.shape, bool)
            seen[inside] = shapely.contains_xy(outline, x, y)
            owner[seen] = k
            above[seen] = scan.surface[seen] - altitude(plane, scan.x[seen], scan.y[seen])
    pieces, count = label(above > LOWEST)
    dormers = []
    for piece in range(1, count + 1):
        cells = pieces == piece
        if cells.sum() < FEWEST_CELLS:
            continue
        slope = slopes[np.bincount(owner[cells]).argmax()]
        dormer = _read(np.c_[scan.x[cells], scan.y[cells]], scan.surface[cells], slope.plane, footprint)
        if dormer:
            dormers.append(dormer)
    return dormers


def add_dormers(slopes, dormers):
    """The slopes of the whole roof."""
    if not dormers:
        return slopes
    parts = [part for dormer in dormers for part in zip(dormer.outlines, dormer.planes, strict=True)]
    whole = shapely.union_all([slope.outline for slope in slopes]).buffer(0.01)
    lines = [slope.outline.boundary for slope in slopes]
    lines += [outline.boundary.intersection(whole) for outline, _ in parts]
    for outline, plane in parts:
        lines += [_meeting(plane, slope, outline) for slope in slopes if slope.outline.intersects(outline)]
    shapes = {}  # number of the plane -> pieces
    planes = [slope.plane for slope in slopes] + [plane for _, plane in parts]
    for piece in polygonize(shapely.unary_union([line for line in lines if not line.is_empty])):
        place = piece.representative_point()
        below = next((k for k, slope in enumerate(slopes) if slope.outline.contains(place)), None)
        if below is None or piece.area < SLIVER**2:
            continue
        best, top = below, altitude(planes[below], place.x, place.y) + 0.005
        for k, (outline, plane) in enumerate(parts, len(slopes)):
            if outline.contains(place) and altitude(plane, place.x, place.y) > top:
                best, top = k, altitude(plane, place.x, place.y)
        best = next(k for k, plane in enumerate(planes) if plane is planes[best])
        shapes.setdefault(best, []).append(piece)
    joined = [(part, planes[k]) for k, group in shapes.items() for part in shapely.get_parts(shapely.union_all(group))]
    return [Slope(shapely.geometry.polygon.orient(p), plane) for p, plane in joined if p.area > SLIVER]


def _meeting(plane, slope, outline):
    """Where a dormer comes out of a slope."""
    d = plane - slope.plane
    steepness = np.hypot(d[0], d[1])
    if steepness < 1e-6:
        return shapely.LineString()
    normal = d[:2] / steepness
    middle = np.array(outline.centroid.coords[0])
    place = middle - normal * (middle @ normal + d[2] / steepness)
    direction = np.array([-normal[1], normal[0]])
    line = shapely.LineString([place - direction * 2 * REACH, place + direction * 2 * REACH])
    return line.intersection(outline).intersection(slope.outline.buffer(0.01))
