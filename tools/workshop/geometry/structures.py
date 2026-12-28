"""Places the bridges of the route and of the streets."""

import numpy as np
import shapely

from workshop.frame import STEP, tile_of
from workshop.geometry.bridges import ARCH_SPAN, Deck, OtherRoads, build_bridge
from workshop.road.topography import UNPAVED
from workshop.shapes.polylines import distances_along, resample, runs

LONGEST_STONE_BRIDGE = 34  # on the route (m)
LONGEST_STONE_STREET_BRIDGE = 30  # m


def add_bridges(relief, route, paving, tiles):
    shapely.prepare(paving.streets_and_car_parks)
    _bridge_route(route, paving, tiles)
    others = _all_roads(route, paving)
    for street in route.streets:
        if street.level > 0:
            _bridge_street(street, relief, route, others, tiles)


def _bridge_route(route, paving, tiles):
    others = OtherRoads(paving.streets_and_car_parks, route.street_height)
    n = len(route.axis)
    for a, b in runs(route.on_bridge):
        part = slice(max(a - 1, 0), min(b + 1, n))
        k = (part.start + part.stop) // 2
        columns = route.axis[part], route.altitude[part], route.surveyed_ground[part], route.half_width[part]
        line = resample(np.c_[columns], 1.0)
        deck = Deck(line[:, :2], line[:, 2], line[:, 3], float(line[:, 4].max()))
        short = (part.stop - part.start) * STEP < LONGEST_STONE_BRIDGE
        segment = min(k, n - 2)
        tile = tile_of((route.axis[segment] + route.axis[segment + 1]) / 2)
        stone = short and route.speed[k] <= 80 and not route.one_way[k]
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


def _bridge_street(street, relief, route, others, tiles):
    """Roadway of a street in the air, and the bridge that carries it if it is really above the ground."""
    axis, altitude = street.points[:, :2], street.altitude
    tile = tile_of(axis[len(axis) // 2])
    if tile not in tiles:
        return
    distance, k = route.axis_tree.query(axis)
    on_route = (distance < route.half_width[k] - 0.3) & (np.abs(route.altitude[k] - altitude) < 1.2)
    i = np.flatnonzero(~(on_route[:-1] & on_route[1:]))  # the rest is already covered by the main road
    if len(i) < 2:
        return
    done = distances_along(axis)
    offset = street.left * street.half_width
    left, right = np.c_[axis + offset, altitude - 0.02], np.c_[axis - offset, altitude - 0.02]
    u = np.full(len(i), 50.0)  # no marking there
    uv = np.stack([np.c_[u, done[i]], np.c_[u, done[i + 1]], np.c_[u, done[i + 1]], np.c_[u, done[i]]], 1)
    tiles[tile]["streets"].quads("roadway", right[i], right[i + 1], left[i + 1], left[i], uv, (0.0, 0.0, 0.0))
    line = resample(np.c_[axis, altitude], 1.0)
    road, ground = line[:, 2], relief(*line[:, :2].T)
    if np.max(road - ground) > 1.0:
        deck = Deck(line[:, :2], road, np.minimum(ground, road - 0.6), street.half_width)
        length = distances_along(line)[-1]
        old = street.nature == UNPAVED  # the high bridge of a fortified town, in a single arch
        stone = old or (length < LONGEST_STONE_STREET_BRIDGE and street.importance >= 4)
        build_bridge(tiles[tile]["structures"], deck, stone, others, length if old else ARCH_SPAN)
