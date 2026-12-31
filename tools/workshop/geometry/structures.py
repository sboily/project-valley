"""Places the bridges of the route and of the streets."""

import numpy as np
import shapely

from workshop.download.briancon import TOWN
from workshop.frame import STEP, tile_of
from workshop.geometry.bridge_frame import EDGE, Deck, OtherRoads
from workshop.geometry.bridges import build_bridge
from workshop.geometry.shared_decks import SharedDecks
from workshop.geometry.stone_bridges import ARCH_SPAN
from workshop.geometry.under_bridges import is_a_bridge
from workshop.road.topography import UNPAVED
from workshop.road.twin_carriageways import BEYOND, roadway_of_bridge
from workshop.shapes.polylines import distances_along, resample, runs, tangents, to_the_left

LONGEST_STONE_BRIDGE = 34  # on the route (m)
LONGEST_STONE_STREET_BRIDGE = 30  # m
MOST_ADDED = 25  # length added to an end that would stand on the road below (m)
HIGHEST_BUMP = 0.12  # on that length, where the ground is a little above the road (m)
SAME_STREET = 0.7  # between the ends of two parts of a street (m)
STRAIGHT_ON = 0.75  # cosine of the angle between them


def add_bridges(relief, route, paving, tiles):
    shapely.prepare(paving.streets_and_car_parks)
    shared = SharedDecks(route, paving)
    shared.lay(tiles)
    _bridge_route(route, paving, tiles)
    others, ends = _all_roads(route, paving), StreetEnds(route.streets)
    for street in route.streets:
        if street.level > 0:
            _bridge_street(street, relief, route, others, ends, shared.footprint, tiles, paving.laid)


def _lengthened(line, half_width, others, before, after):
    """The bridge, longer where one of its solid ends would stand on a road that passes askew below.

    line: points of its axis every metre (x, y, altitude); before, after: where its road goes on from both ends.
    """
    for further in (before, after):
        line = line[::-1]
        longer = np.vstack([line, resample(np.vstack([line[-1], further]), 1.0)[1:]]) if len(further) else line
        for count in range(len(line), min(len(longer), len(line) + MOST_ADDED) + 1):
            if not _end_on_road(longer[:count], half_width + EDGE, others):
                line = longer[:count]
                break
    return line


def _end_on_road(line, half_width, others):
    ahead = tangents(line[:, :2])[-1]
    across, back = np.meshgrid(np.linspace(-half_width, half_width, 9), np.arange(-0.5, 2.6, 0.5))
    places = line[-1, :2] + across.reshape(-1, 1) * to_the_left(ahead[None])[0] - back.reshape(-1, 1) * ahead
    return others.below(places, line[-1, 2]).any()


class StreetEnds:
    """Where a street goes on after its end: the part that follows it, else straight on."""

    def __init__(self, streets):
        lines = [np.c_[street.points[:, :2], street.altitude] for street in streets]
        self.lines = lines + [line[::-1] for line in lines]
        self.on_bridge = [street.level > 0 for street in streets] * 2
        self.starts = np.array([line[0, :2] for line in self.lines])

    def after(self, line):
        """The next points; none if another bridge takes over."""
        ahead = tangents(line[:, :2])[-1]
        near = np.flatnonzero(np.hypot(*(self.starts - line[-1, :2]).T) < SAME_STREET)
        straight = {k: tangents(self.lines[k][:, :2])[0] @ ahead for k in near}
        best = max(straight, key=straight.get, default=None)
        if best is None or straight[best] < STRAIGHT_ON:
            far = np.arange(1.0, MOST_ADDED + 1)[:, None]
            return np.c_[line[-1, :2] + far * ahead, np.full(len(far), line[-1, 2])]
        return self.lines[best][1:] if not self.on_bridge[best] else np.zeros((0, 3))


def _bridge_route(route, paving, tiles):
    others = OtherRoads(paving.streets_and_car_parks, route.street_height)
    n, shared = len(route.axis), {bridge.first for bridge in paving.shared_bridges}
    for a, b in runs(route.on_bridge):
        part = slice(max(a - 1, 0), min(b + 1, n))
        k = (part.start + part.stop) // 2
        line, half_width = roadway_of_bridge(route, paving.shared_bridges, a)
        line, more = np.c_[line, route.altitude], (BEYOND - 1 if a in shared else MOST_ADDED // 4)
        around = slice(max(part.start - more, 0), min(part.stop + more, n))
        before, after = line[around.start : part.start][::-1], line[part.stop : around.stop]
        footway = float(route.footway[part].max())
        axis = _lengthened(resample(line[part], 1.0), half_width[part].max() + footway, others, before, after)
        along = shapely.line_locate_point(shapely.LineString(line[around, :2]), shapely.points(axis[:, :2]))
        half_width = np.interp(along, distances_along(line[around, :2]), half_width[around])
        deck = Deck(axis[:, :2], axis[:, 2], half_width, route.soil, footway)
        short = (part.stop - part.start) * STEP < LONGEST_STONE_BRIDGE
        segment = min(k, n - 2)
        tile = tile_of((route.axis[segment] + route.axis[segment + 1]) / 2)
        stone = short and route.speed[k] <= 80 and not route.one_way[k] and not footway
        if tile in tiles:
            build_bridge(tiles[tile]["structures"], deck, stone, others)


def _all_roads(route, paving):
    """Every road, bridges of the route included: the railing of a neighbouring carriageway must not bite into it."""
    k = np.flatnonzero(route.on_bridge[:-1] | route.on_bridge[1:])
    offset = route.left * route.half_width[:, None]
    left, right = route.axis + offset, route.axis - offset
    decks = shapely.polygons(np.stack([left[k], left[k + 1], right[k + 1], right[k]], 1))
    footprint = shapely.union_all([paving.main_road, paving.streets_and_car_parks, *(d for d in decks if d.is_valid)])
    shapely.prepare(footprint)

    def altitude(x, y):
        """The route wins over a street that passes below."""
        distance, k = route.axis_tree.query(np.c_[x, y])
        return np.where(distance < route.half_width[k] + 0.3, route.altitude[k], route.street_height(x, y))

    return OtherRoads(footprint, altitude)


def _roadway(facets, line, left, half_width, intervals, soil=None):
    """Asphalt along a line; intervals: numbers of those between two points that are to be covered; soil: ground that
    the road touches, on which it is then laid.
    """
    i, done, offset = intervals, distances_along(line), left * half_width
    left, right = (np.c_[line[:, :2] + side * offset, line[:, 2] - 0.02] for side in (1, -1))
    for edge in (left, right) if soil else ():
        edge[:, 2] = np.maximum(edge[:, 2], np.minimum(soil(*edge[:, :2].T) + 0.02, edge[:, 2] + HIGHEST_BUMP))
    u = np.full(len(i), 50.0)  # no marking there
    uv = np.stack([np.c_[u, done[i]], np.c_[u, done[i + 1]], np.c_[u, done[i + 1]], np.c_[u, done[i]]], 1)
    facets.quads("roadway", right[i], right[i + 1], left[i + 1], left[i], uv, (0.0, 0.0, 0.0))


def _join_paving(axis, half_width, surface):
    """Match the ends of the deck to the laid approaches, including steep, short ramps.

    Read the actual asphalt slightly beyond each seam, where the profile may have been
    blended with a nearby junction. Keep separate roads underneath the deck independent.
    """
    distance = distances_along(axis[:, :2])
    if distance[-1] < 0.1:
        return
    for end, adjacent, along in ((0, 1, distance), (-1, -2, distance[-1] - distance)):
        out = axis[end, :2] - axis[adjacent, :2]
        out /= max(np.linalg.norm(out), 1e-6)
        across = np.array([-out[1], out[0]])
        probes = axis[end, :2] + 0.08 * out + half_width * np.array([[-0.65], [0], [0.65]]) * across
        road = surface(probes, np.full(3, np.nan))
        if not np.isfinite(road).all() or np.ptp(road) > 0.18:
            continue
        change = road.mean() - (axis[end, 2] - 0.02)  # see _roadway
        if 0.06 < abs(change) < 0.65:
            axis[:, 2] += change * np.maximum(1 - along / min(distance[-1], 10.0), 0) ** 2


def _bridge_street(street, relief, route, others, ends, shared, tiles, surface):
    """Roadway of a street in the air, and the bridge that carries it if it is really above the ground."""
    axis = np.c_[street.points[:, :2], street.altitude]
    tile = tile_of(axis[len(axis) // 2, :2])
    if tile not in tiles:
        return
    distance, k = route.axis_tree.query(axis[:, :2])
    on_route = (distance < route.half_width[k] - 0.3) & (np.abs(route.altitude[k] - axis[:, 2]) < 1.2)
    i = np.flatnonzero(~(on_route[:-1] & on_route[1:]))  # the rest is already covered by the main road
    if not len(i):
        return
    if street.municipality == TOWN:
        _join_paving(axis, street.half_width, surface)
    _roadway(tiles[tile]["streets"], axis, street.left, street.half_width, i)
    # Even a culvert only one interval long needs its deck. The paving stops at both ends.
    if len(i) == 1:
        return
    line = resample(axis, 1.0)
    if not is_a_bridge(line, relief) or shapely.contains_xy(shared, *line[:, :2].T).mean() > 0.5:
        return  # nothing to carry, or carried by the bridge of the route
    line = _lengthened(line, street.half_width, others, ends.after(axis[::-1]), ends.after(axis))
    first, last = (np.hypot(*(line - axis[end]).T[:2]).argmin() for end in (0, -1))
    for added in (line[: first + 1], line[last:]):
        if len(added) > 1:
            left = to_the_left(tangents(added))
            _roadway(tiles[tile]["streets"], added, left, street.half_width, np.arange(len(added) - 1), route.soil)
    length = distances_along(line)[-1]
    old = street.nature == UNPAVED  # the high bridge of a fortified town, in a single arch
    stone = old or (length < LONGEST_STONE_STREET_BRIDGE and street.importance >= 4)
    deck = Deck(line[:, :2], line[:, 2], np.full(len(line), street.half_width), route.soil)
    build_bridge(tiles[tile]["structures"], deck, stone, others, length if old else ARCH_SPAN)
