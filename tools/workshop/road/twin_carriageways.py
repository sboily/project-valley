"""Roads with two carriageways, where both cross the same bridge side by side.

BD TOPO draws each carriageway on its own: the route follows one, the other is a street like any other. On the bridges
of the towns only paint separates them: same altitude, and a single deck (geometry/shared_decks.py). Fast roads keep
two bridges, with a barrier on each.
"""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.shapes.polylines import runs

WIDEST_GAP = 3.2  # between the two carriageways (m)
SAME_LEVEL = 0.6  # difference between their surveyed altitudes (m)
PARALLEL = 0.9  # cosine of the angle between them
TOWN = 50  # km/h
BEYOND = 4  # points of the route before and after the bridge
FAR_ASIDE = 30.0  # wider than any bridge (m)


def beside_bridge(street, route):
    """Which points of the street are on the other carriageway of a bridge; point of the route nearest to each."""
    distance, k = route.axis_tree.query(street.points[:, :2])
    if not street.one_way or street.roundabout or street.level < 0:
        return np.zeros(len(k), bool), k
    around_bridge = np.convolve(route.on_bridge, np.ones(2 * BEYOND + 1), "same") > 0.5
    gap = distance - route.half_width[k] - street.half_width
    parallel = np.abs((street.tangent * route.tangent[k]).sum(1)) > PARALLEL
    level = np.abs(street.points[:, 2] - route.altitude[k]) < SAME_LEVEL
    in_town = route.one_way[k] & (route.speed[k] <= TOWN)
    return around_bridge[k] & in_town & (gap < WIDEST_GAP) & parallel & level, k


class SharedBridge(NamedTuple):
    """Polygons around a bridge with two carriageways."""

    whole: shapely.Geometry  # both of them, with what separates them
    gap: shapely.Geometry  # what separates them
    gap_on_ground: shapely.Geometry  # its part before and after the bridge
    first: int  # point of the route where the bridge starts
    known: slice  # points of the route between which the three polygons are drawn


def shared_bridges(route):
    found = []
    beside = [(street, *beside_bridge(street, route)) for street in route.streets]
    beside = [(street, there, k) for street, there, k in beside if there.any()]
    for first, last in runs(route.on_bridge):
        a, b = max(first - BEYOND, 0), min(last + BEYOND, len(route.axis))
        others = [
            _band(street.points[i:j, :2], street.left[i:j], street.half_width)
            for street, there, k in beside
            for i, j in runs(there & (k >= a) & (k < b))
            if j - i > 1
        ]
        if not others:
            continue
        paved = shapely.union_all([_band(route.axis[a:b], route.left[a:b], route.half_width[a:b]), *others])
        reach = WIDEST_GAP / 2 + 0.1
        whole = paved.buffer(reach).buffer(-reach)
        gap = whole.difference(paved)
        bridge = slice(max(first - 1, 0), last + 1)
        in_the_air = _band(route.axis[bridge], route.left[bridge], FAR_ASIDE)
        found.append(SharedBridge(whole, gap, gap.difference(in_the_air), first, slice(a, b)))
    return found


def roadway_of_bridge(route, bridges, first):
    """What the bridge of the route that starts at this point carries: the axis and the half width of the roadway, one
    value per point of the route. bridges: those that it shares with its other carriageway.
    """
    axis, half_width = route.axis.copy(), route.half_width.copy()
    for bridge in bridges:
        if bridge.first != first:
            continue
        ranks = np.arange(bridge.known.start, bridge.known.stop)
        away = route.left[ranks, None] * np.array([[-FAR_ASIDE], [FAR_ASIDE]])
        across = shapely.intersection(shapely.linestrings(route.axis[ranks, None] + away), bridge.whole)
        ends = [
            (shapely.get_coordinates(line) - route.axis[k]) @ route.left[k]
            for k, line in zip(ranks, across, strict=True)
        ]
        both = [n for n, k in enumerate(ranks) if len(ends[n]) and np.ptp(ends[n]) > 2 * route.half_width[k] + 1]
        low, high = (np.interp(ranks, ranks[both], [side(ends[n]) for n in both]) for side in (np.min, np.max))
        axis[ranks] += route.left[ranks] * (low + high)[:, None] / 2
        half_width[ranks] = (high - low) / 2
    return axis, half_width


def _band(axis, left, half_width):
    offset = left * np.broadcast_to(half_width, len(axis))[:, None]
    return shapely.Polygon(np.vstack([axis + offset, (axis - offset)[::-1]])).buffer(0)
