"""Roads that BD TOPO draws with two carriageways, although only paint separates them.

On the aerial photo there is a single roadway: in its middle, a lane for those who turn left, hatched where nobody
turns. The route, which followed one of the carriageways, is brought to the middle of the roadway, with as many points
as before: the kilometres after it do not change. The other carriageway is no longer a street.
"""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d

from workshop.shapes.polylines import runs

LANE = 3.2  # width of each lane, the middle one included (m)
OUTSIDE = 3.0  # from the axes of the carriageways to the edges of the roadway, both sides together (m)
SOFTENED = 3  # standard deviation of the width of the median, in points of the route


class Place(NamedTuple):
    """What the aerial photo of IGN shows there; Lambert-93 (m)."""

    near: tuple  # any place on that stretch
    turning: tuple  # both ends of the turning lane
    changeover: tuple  # where it passes from those who drive back to those who drive out: ends of the slanted line
    arrows_out: tuple  # painted for those who drive towards Briançon
    arrows_back: tuple  # and towards Grenoble


PLACES = (
    Place(  # Villeneuve, bridge over the Guisane
        near=(981340, 6433415),
        turning=((981293, 6433446), (981368.5, 6433400.5)),
        changeover=((981334.5, 6433420.5), (981355, 6433410.8)),
        arrows_out=((981352.2, 6433410.5), (981360.2, 6433404.8)),
        arrows_back=((981305.2, 6433440.5), (981324.5, 6433429)),
    ),
)


class Median(NamedTuple):
    """A stretch of the route with a painted median; points of its axis."""

    first: int
    last: int  # included
    turning: tuple
    changeover: tuple
    arrows_out: tuple
    arrows_back: tuple
    apart: np.ndarray  # between the axes of the two carriageways, one value per point (m)
    segments: set  # of BD TOPO that are now part of the route


def bring_together(segments, path, line):
    """Moves the route and the segments of these places to the middle of the roadway. Returns the axis of the route, and
    the stretches found.
    """
    axis, medians = line.axis.copy(), []
    for place in PLACES:
        nearest = line.segment[line.tree.query(place.near)[1]]
        out = _carriageway(segments, [rank for rank, _ in path], nearest)
        back = _way_back(segments, segments[out[-1]].end, segments[out[0]].start)
        nodes = {node for rank in out + back for node in (segments[rank].start, segments[rank].end)}
        between = {n for n, s in enumerate(segments) if s.start in nodes and s.end in nodes}
        points = np.flatnonzero(np.isin(line.segment, out))
        other = shapely.LineString(np.vstack([segments[rank].points[:, :2] for rank in back]))
        apart = shapely.distance(other, shapely.points(line.axis))
        apart[: points[0]] = apart[points[-1] + 1 :] = 0
        apart = gaussian_filter1d(apart, SOFTENED)
        axis += line.left * apart[:, None] / 2

        def rank_of(there):
            return int(line.tree.query(there)[1])

        medians.append(
            Median(
                int(points[0]),
                int(points[-1]),
                *(tuple(rank_of(there) for there in places) for places in place[1:]),
                apart[points[0] : points[-1] + 1],
                between,
            )
        )
        around = shapely.LineString(axis[max(points[0] - 9, 0) : points[-1] + 10])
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
        section.full_width[here] = np.maximum(joined, median.apart + OUTSIDE)
        section.one_way[here] = False
        section.lanes[here] = np.where(section.full_width[here] > 2.6 * LANE, 3, 2)
        half_median[here] = np.maximum(section.full_width[here] / 2 - LANE, 0)
    return half_median
