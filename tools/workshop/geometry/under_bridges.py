"""Points of the terrain under the bridges: just under the road where it leaves the ground, then well below the deck."""

import numpy as np
import shapely

from workshop.shapes.polygons import between_lines
from workshop.shapes.polylines import resample, runs, tangents, to_the_left

ACROSS_BRIDGE = 2.5  # between the points across the end of a bridge of the route (m)
ALONG_BRIDGE = 3.0  # between the points under a bridge of a street (m)
UNDER_BRIDGE = 0.7  # least height of the road above the ground from the start of a bridge (m)
UNDER_ASPHALT = 0.15  # the same where the road is hardly above the ground: there is no bridge to be seen (m)
JUST_AFTER = 0.15  # from the last point of the road on the ground to the first below the deck, as a share of a step
BANK = (0.6, 3.0)  # from the end of the road on the ground (m)


def is_a_bridge(line, relief):
    """Whether this part of a street, points (x, y, altitude), is really above the ground."""
    return np.max(line[:, 2] - relief(*line[:, :2].T)) > 1.0


def ends_on_route(relief, route):
    """Where the route leaves the ground: a line across it, then the bank below the bridge. Yields places, altitudes."""
    for a, b in runs(route.on_bridge):
        for last, following in ((a - 1, a), (b, b - 1)):
            if not (0 <= last < len(route.axis) and route.at_grade[last]):
                continue
            onwards = route.axis[following] - route.axis[last]
            onwards /= np.hypot(*onwards)
            half_width = route.half_width[last] + route.footway[following]
            across = np.linspace(-1, 1, 2 * int(np.ceil(half_width / ACROSS_BRIDGE)) + 1)[1:-1]
            line = route.axis[last] + route.left[last] * (across * half_width)[:, None]
            yield line, np.full(len(line), route.altitude[last] - 0.3)
            for away in BANK:
                bank = line + onwards * away
                yield bank, np.minimum(relief(*bank.T), route.altitude[last] - UNDER_BRIDGE)


def below_the_route(route, places, altitudes):
    """Altitudes of the points of the terrain, without what the banks of a river would push through a deck."""
    decks, carried = [], route.half_width + route.footway
    for a, b in runs(route.on_bridge):
        k = np.arange(max(a - 1, 0), min(b + 1, len(route.axis)))
        axis = route.axis[k].copy()
        axis[0] += (axis[1] - axis[0]) * JUST_AFTER
        axis[-1] += (axis[-2] - axis[-1]) * JUST_AFTER
        decks.append(between_lines(*(axis + route.left[k] * side * carried[k, None] for side in (1, -1))))
    under = np.flatnonzero(shapely.contains_xy(_prepared(shapely.union_all(decks)), *places.T))
    k = route.axis_tree.query(places[under])[1]
    lowered = altitudes.copy()
    lowered[under] = np.minimum(altitudes[under], route.altitude[k] - UNDER_BRIDGE)
    return lowered


def _prepared(shape):
    shapely.prepare(shape)
    return shape


def under_streets(relief, route, footprints):
    """The bank at both ends of the bridges of the streets, then the ground all along. Yields places, altitudes."""
    on_ground = {node for street in route.streets if not street.level for node in (street.start, street.end)}
    for street in route.streets:
        if street.level <= 0:
            continue
        axis = resample(np.c_[street.points[:, :2], street.altitude], ALONG_BRIDGE)
        ahead = tangents(axis[:, :2])
        across = to_the_left(ahead)[:, None] * street.half_width * np.array([-0.9, 0, 0.9])[:, None]
        clearance = UNDER_BRIDGE if is_a_bridge(axis, relief) else UNDER_ASPHALT
        places = (axis[:, None, :2] + across).reshape(-1, 2)
        ground = np.minimum(route.ground(*places.T), np.repeat(axis[:, 2], 3) - clearance)
        free = footprints.leave_free(places, ground)[0]
        yield places[free], ground[free]
        for node, end, onwards in ((street.start, 0, ahead[0]), (street.end, -1, -ahead[-1])):
            if node not in on_ground:
                continue
            for away in BANK:
                bank = axis[end, :2] + across[end] + onwards * away
                bank = bank[~footprints.around(footprints.paved, bank) & footprints.off_the_route(bank, 0.5)]
                yield bank, np.minimum(relief(*bank.T), axis[end, 2] - clearance)
