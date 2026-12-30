"""Shares the outline of a roof between its planes.

The outline is cut along the ridges, the valleys and the steps; each piece then goes to the plane that fits it best.
"""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import distance_transform_edt
from shapely.ops import polygonize

from workshop.village.houses.roof_planes import altitude

CRUMB = 1.6  # pieces smaller than this go to their neighbour (m²)
OUT_OF_THE_QUESTION = 1e3


class Slope(NamedTuple):
    """Part of a roof. Two slopes on the same plane share the same array: compare them with "is"."""

    outline: shapely.Polygon
    plane: np.ndarray  # see roof_planes.altitude


def _line(place, direction, reach=400.0):
    return shapely.LineString([place - direction * reach, place + direction * reach])


def _owners(shape, masks):
    """Number of the plane of each cell of the scan; the cells without a plane get that of the nearest one."""
    owners = np.full(shape, -1)
    for k, cells in enumerate(masks):
        owners[cells] = k
    i, j = distance_transform_edt(owners < 0, return_distances=False, return_indices=True)
    return owners[i, j]


def _borders(owners, scan, inside):
    """{(plane, other plane): places where their cells touch}"""
    borders = {}
    everything, first, second = slice(None), slice(None, -1), slice(1, None)
    for here, there in (((everything, first), (everything, second)), ((first, everything), (second, everything))):
        m = (owners[here] != owners[there]) & inside[here] & inside[there]
        x, y = (scan.x[here][m] + scan.x[there][m]) / 2, (scan.y[here][m] + scan.y[there][m]) / 2
        for a, b, *place in zip(owners[here][m], owners[there][m], x, y, strict=True):
            borders.setdefault((min(a, b), max(a, b)), []).append(place)
    return borders


def _ridge(places, plane, other):
    """Line where two planes meet, and the places of their border that it does not explain."""
    d = plane - other
    slope = np.hypot(d[0], d[1])
    if slope <= 0.12:
        return None, places
    close = np.abs((places @ d[:2] + d[2]) / slope) < 0.7
    if close.mean() <= 0.35:
        return None, places
    normal = d[:2] / slope
    p = places[close].mean(0)
    p = p - normal * (p @ normal + d[2] / slope)
    line = _line(p, np.array([-normal[1], normal[0]]))
    return line, places[:0] if close.mean() > 0.75 else places[~close]


def _steps(places, axis):
    """Straight lines parallel to the walls, through the places that line up."""
    along = np.array([np.cos(axis), np.sin(axis)]), np.array([-np.sin(axis), np.cos(axis)])
    lines = []
    for direction, across in (along, along[::-1]):
        t = np.sort(places @ across)
        while len(t) >= 3:
            n = np.searchsorted(t, t + 0.75) - np.arange(len(t))
            k = n.argmax()
            if n[k] < 4:
                break
            middle = t[k : k + n[k]].mean()
            lines.append(_line(across * middle + direction * (places[0] @ direction), direction))
            t = np.r_[t[:k], t[k + n[k] :]]
    return lines


def _pieces(outline, borders, planes, axes):
    lines = []
    for (a, b), places in borders.items():
        if len(places) < 3:
            continue
        ridge, places = _ridge(np.array(places), planes[a], planes[b])
        if ridge is not None:
            lines.append(ridge)
        if len(places) >= 3:
            lines += min((_steps(places, axis) for axis in axes), key=len) if len(axes) > 1 else _steps(places, axes[0])
    near = outline.buffer(0.01)
    network = shapely.unary_union([outline.boundary] + [line.intersection(near) for line in lines])
    return [p for p in polygonize(network) if outline.contains(p.representative_point())]


class _Choice:
    """Best plane of each piece."""

    def __init__(self, scan, inside, planes, owners):
        self.x, self.y, self.z = scan.x[inside], scan.y[inside], scan.surface[inside]
        self.planes = planes
        self.owners = owners[inside]
        a, b, c = planes[:, :1], planes[:, 1:2], planes[:, 2:]
        self.misfit = np.minimum(np.abs(self.z[None] - a * self.x - b * self.y - c), 0.6)  # one line per plane
        self.highest = np.percentile(self.z, 99.5) + 0.9
        self.lowest = np.percentile(self.z, 1) - 2.2

    def _nearest_cell(self, place):
        return np.argmin((self.x - place.x) ** 2 + (self.y - place.y) ** 2)

    def __call__(self, piece, extend_edges):
        """extend_edges: an overhang without any cell gets the plane that best extends the neighbouring edge."""
        seen = shapely.contains_xy(piece, self.x, self.y)
        corners = altitude(self.planes.T[..., None], *np.array(piece.exterior.coords).T)
        absurd = (corners.max(1) > self.highest) | (corners.min(1) < self.lowest)
        penalty = np.where(absurd, OUT_OF_THE_QUESTION, 0)
        place = piece.representative_point()
        if seen.sum() >= 2:
            return int((self.misfit[:, seen].sum(1) + penalty).argmin())
        if extend_edges:
            gap = np.abs(self.planes @ [place.x, place.y, 1.0] - self.z[self._nearest_cell(place)])
            return int((gap + penalty).argmin())
        if absurd.any():
            return int((self.misfit[:, seen].sum(1) + penalty).argmin())
        return int(self.owners[self._nearest_cell(place)])


def _merge(pieces, choice):
    """Pieces of the same plane joined together: [(polygon, number of the plane)]"""
    merged = []
    for k in set(choice):
        shape = shapely.unary_union([p for p, chosen in zip(pieces, choice, strict=True) if chosen == k])
        merged += [(p, k) for p in getattr(shape, "geoms", [shape])]
    return merged


def _absorb_crumbs(pieces, choice, merged):
    """Gives the crumbs to their longest neighbour; False when there are none."""
    crumbs = [p for p, _ in merged if p.area < CRUMB]
    large = [(p, k) for p, k in merged if p.area >= CRUMB]
    for crumb in crumbs:
        neighbours = [(crumb.intersection(p).length, k) for p, k in large if p.intersects(crumb)]
        if neighbours:
            _, best = max(neighbours)
            for n, piece in enumerate(pieces):
                if crumb.contains(piece.representative_point()):
                    choice[n] = best
    return bool(crumbs)


def cut_into_slopes(outline, scan, inside, fitted, axes, extend_edges):
    """fitted: planes and masks, see roof_planes.fit_planes; axes: directions of the walls. Returns a list of Slope."""
    planes, masks = fitted
    if len(planes) == 1:
        return [Slope(outline, planes[0])]
    owners = _owners(scan.surface.shape, masks)
    pieces = _pieces(outline, _borders(owners, scan, inside), planes, axes)
    if not pieces:
        return [Slope(outline, planes[0])]
    choose = _Choice(scan, inside, np.array(planes), owners)
    choice = [choose(piece, extend_edges) for piece in pieces]
    merged = _merge(pieces, choice)
    if _absorb_crumbs(pieces, choice, merged):
        merged = _merge(pieces, choice)
    return [
        Slope(shapely.geometry.polygon.orient(p), planes[k])
        for p, k in merged
        if p.geom_type == "Polygon" and p.area > 0.05
    ]
