"""Roads that BD TOPO draws with two carriageways, although there is a single one.

On the aerial photo there is one roadway: in its middle, hatching, lanes for those who turn left, small islands
(road/aerial_photo.py). The route, which followed one of the carriageways, is brought to the middle of the roadway,
with as many points as before: the kilometres after it do not change. The other carriageway is no longer a street.
"""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d

from workshop.frame import STEP
from workshop.road.aerial_photo import ISLANDS, LANE, MEDIANS
from workshop.shapes.polygons import polygons_of
from workshop.shapes.polylines import runs

OUTSIDE = 3.0  # from the axes of the carriageways to the edges of the roadway, both sides together (m)
SOFTENED = 3  # standard deviation of the distance between the carriageways, in points of the route
INSIDE_LINE = 0.25  # from the white line around an island to its kerb (m)
ROUNDED = 0.3  # radius of the corners of an island; what is narrower than twice as much is only painted (m)


class Median(NamedTuple):
    """A stretch of the route with something between its two directions."""

    first: int  # points of the axis of the route
    last: int  # included
    drawing: tuple  # see road/aerial_photo.py
    lane: float  # on each side (m)
    width: np.ndarray  # of the roadway, one value per point (m)
    segments: set  # of BD TOPO that are now part of the route


class Island(NamedTuple):
    outline: shapely.Polygon  # of its kerb
    kinds: dict  # {kind: the part of it that is so}
    ends: tuple  # (point of the route, whole or not, metres to the left): start and end


# ---------------------------------------------------------------- one roadway instead of two
def bring_together(segments, path, line):
    """Moves the route and the segments of these places to the middle of the roadway. Returns the axis of the route, and
    the stretches found.
    """
    axis, medians = line.axis.copy(), []
    for place in MEDIANS:
        nearest = line.segment[line.tree.query(place.near)[1]]
        out = _carriageway(segments, [rank for rank, _ in path], nearest)
        back = _way_back(segments, segments[out[-1]].end, segments[out[0]].start)
        nodes = {node for rank in out + back for node in (segments[rank].start, segments[rank].end)}
        between = {n for n, s in enumerate(segments) if s.start in nodes and s.end in nodes}
        points = np.flatnonzero(np.isin(line.segment, out))
        first, last = int(points[0]), int(points[-1])
        other = shapely.LineString(np.vstack([segments[rank].points[:, :2] for rank in back]))
        apart = np.minimum(shapely.distance(other, shapely.points(line.axis)), place.most_apart)
        apart[:first] = apart[last + 1 :] = 0
        apart = gaussian_filter1d(apart, SOFTENED)
        axis += line.left * apart[:, None] / 2
        width = apart[first : last + 1] + OUTSIDE
        if place.widths:
            width = np.interp(np.arange(last + 1 - first) * STEP, *zip(*place.widths, strict=True))
        medians.append(Median(first, last, place.drawing, place.lane, width, between))
        around = shapely.LineString(axis[max(first - 9, 0) : last + 10])
        for rank in between:
            _lay_on(segments[rank], around)
    return axis, medians


def _carriageway(segments, path, rank):
    """The segments of the path that follow one another on the same carriageway."""
    one_way = [segments[n].one_way and not segments[n].roundabout for n in path]
    return next(path[a:b] for a, b in runs(one_way) if rank in path[a:b])


def _way_back(segments, start, end):
    """The segments of the other carriageway, from one node to the other."""
    leaving = {}
    for rank, segment in enumerate(segments):
        if segment.one_way and segment.nature.startswith("Route"):
            leaving.setdefault(segment.start, []).append(rank)
    ways = [[rank] for rank in leaving[start]]
    while ways:
        way = ways.pop(0)
        node = segments[way[-1]].end
        if node == end:
            return way
        ways += [[*way, rank] for rank in leaving.get(node, []) if rank not in way]
    raise ValueError("no way back between these nodes")


def _lay_on(segment, axis):
    """Puts a segment on the axis of the route, where the traffic will look for it, open both ways."""
    along = shapely.line_locate_point(axis, shapely.points(segment.points[:, :2]))
    segment.points[:, :2] = shapely.get_coordinates(shapely.line_interpolate_point(axis, along))
    segment.one_way = False


def widen(section, medians):
    """The roadway of these stretches: as wide as both carriageways together, never less than the road they join.
    Returns the half width of the median at each point of the route.
    """
    half_median = np.zeros(len(section.full_width))
    for median in medians:
        here = slice(median.first, median.last + 1)
        ends = section.full_width[[max(median.first - 3, 0), min(median.last + 3, len(half_median) - 1)]]
        joined = np.linspace(*ends, median.last + 1 - median.first)
        width = section.full_width[here] = np.maximum(joined, median.width)
        section.one_way[here] = False
        section.lanes[here] = np.select([width > 3.8 * LANE, width > 2.6 * LANE], [4, 3], 2)
        half_median[here] = np.maximum(width / 2 - median.lane, 0)
    return half_median


# ---------------------------------------------------------------- what is drawn on it
def trace(route, median, corners, closed=False):
    """The line through these corners: points of the route, whole or not, and metres to the left of its axis. Two
    neighbours are never farther apart than two points of the route.
    """
    metres, shares = np.array(corners, float).T
    ranks = np.minimum(median.first + metres / STEP, median.last)
    line = np.c_[ranks, shares]
    line = shapely.get_coordinates(
        shapely.segmentize(shapely.LineString(line if not closed else [*line, line[0]]), 1.0)
    )
    return line[:, 0], line[:, 1] * np.interp(line[:, 0], np.arange(len(route.axis)), route.half_median)


def lay_on_route(route, ranks, offsets):
    """Lambert-93 places at these points of the route, so many metres to the left of its axis, and their altitudes."""
    known = np.arange(len(route.axis))
    columns = (*route.axis.T, *route.left.T, route.altitude)
    x, y, left_x, left_y, altitude = (np.interp(ranks, known, column) for column in columns)
    return np.stack([x + left_x * offsets, y + left_y * offsets], -1), altitude


def outlines_of_islands(median):
    """Corners of the islands of a median; the neighbours of different kinds are only one."""
    parts = [shapely.Polygon(corners) for kind, *corners in median.drawing if kind in ISLANDS]
    return [shapely.get_coordinates(q.exterior.simplify(0))[:-1] for q in polygons_of(shapely.union_all(parts))]


def find_islands(route):
    """The islands of all the medians."""
    found = []
    for median in route.medians:
        flat = _Flat(route, median)
        parts = [(kind, flat.polygon(corners)) for kind, *corners in median.drawing if kind in ISLANDS]
        for corners in outlines_of_islands(median):
            kerb = flat.polygon(corners).buffer(-INSIDE_LINE - ROUNDED).buffer(ROUNDED, quad_segs=3)
            for island in polygons_of(kerb):
                kinds = {
                    kind: flat.on_ground(shapely.union_all([part for other, part in parts if other == kind]) & island)
                    for kind in ISLANDS
                }
                found.append(Island(flat.on_ground(island), kinds, flat.ends(island)))
    return found


class _Flat:
    """Plan where the road is straight: metres along the route, metres to the left of its axis."""

    def __init__(self, route, median):
        self.route, self.median = route, median

    def polygon(self, corners):
        ranks, offsets = trace(self.route, self.median, corners, closed=True)
        return shapely.Polygon(np.c_[ranks * STEP, offsets]).buffer(0)

    def on_ground(self, shape):
        return shapely.transform(shape, lambda flat: lay_on_route(self.route, flat[:, 0] / STEP, flat[:, 1])[0])

    @staticmethod
    def ends(island):
        start, _, end, _ = island.bounds
        points = shapely.get_coordinates(island)
        return tuple(
            (metres / STEP, float(np.mean(points[np.abs(points[:, 0] - metres) < 0.5, 1]))) for metres in (start, end)
        )
