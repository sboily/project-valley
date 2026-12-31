"""Files that describe the roads to the game: route.json (the route) and road_network.bin (all the roads)."""

import json
from typing import NamedTuple

import numpy as np
from scipy.spatial import cKDTree

from workshop import frame
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, STEP, TILE
from workshop.paths import ASSETS, ASSETS_OF_ROUTE, BRANCH, ROUTE
from workshop.shapes.polylines import runs

EVERY = 2  # the game reads one point of the route out of two
SAME_STREET = 3.0  # a street of a branch that stays this close to those of the route is one of them (m)
ONE_WAY, ROUNDABOUT, PRIVATE = 8, 16, 32  # added to the importance of a road, from 1 to 6


class Tiles(NamedTuple):
    """Names of the tiles of the game."""

    around_route: list
    mountains: list  # surveyed in detail
    outside: list  # those of the mountains that are not around the route

    def among(self, some):
        """Those that are among some others."""
        return Tiles(*([tile for tile in tiles if tile in some] for tiles in self))


def write_route(route, places, tiles, stations, message_boards, town=None):
    """places: towns and passes; stations: petrol stations; message_boards: the electronic ones."""
    ranks = np.arange(0, len(route.axis), EVERY)
    content = dict(
        step=STEP * EVERY,
        tile=TILE,
        tile_origin=list(frame.ORIGIN_TILE),
        lambert93_origin=[ORIGIN_EAST, ORIGIN_NORTH],
        points=[_in_game(route.axis[k], route.altitude[k]) for k in ranks],
        width=[round(float(2 * route.half_width[k]), 1) for k in ranks],
        speed=[int(route.speed[k]) for k in ranks],
        tunnels=[[_kilometre(t.start), _kilometre(t.end), t.look, t.name] for t in route.tunnels],
        places=places,
        roads=_road_names(route),
        unique=[[_kilometre(start), _kilometre(end)] for start, end in runs(route.one_way)],
        medians=[
            [int(start), [round(float(half), 2) for half in route.half_median[::EVERY][start:end]]]
            for start, end in runs(route.half_median[::EVERY] > 0)
        ],
        tiles=[list(tile) for tile in tiles.around_route],
        massif=[list(tile) for tile in tiles.mountains],
        off_corridor=[list(tile) for tile in tiles.outside],
        stations=stations,
        message_boards=message_boards,
    )
    if town:
        content["briancon"] = town
    with open(ROUTE, "w") as file:
        json.dump(content, file, ensure_ascii=False, separators=(",", ":"))


def _in_game(place, altitude):
    """x east, y up, z south."""
    x, z = float(place[0] - ORIGIN_EAST), float(ORIGIN_NORTH - place[1])
    return [round(x, 2), round(float(altitude), 2), round(z, 2)]


def _kilometre(rank):
    return round(rank * STEP / 1000, 3)


def _road_names(route):
    """[kilometre from which the road has another name, number, name]"""
    changes = []
    for k, name in enumerate(zip(route.refs, route.names, strict=True)):
        if not changes or changes[-1][1:] != [*name]:
            changes.append([_kilometre(k), *name])
    return changes


def _known_streets():
    """The places of the streets of the route, as its own file gives them, to look for the nearest one."""
    data = (ASSETS_OF_ROUTE / "road_network.bin").read_bytes()
    roads, points = np.frombuffer(data, "<i4", 2)
    lengths = np.frombuffer(data, "<i4", roads, 8)
    places = np.frombuffer(data, "<f4", 3 * points, 8 + 12 * roads).reshape(-1, 3)[lengths[0] :]
    return cKDTree(np.c_[places[:, 0] + ORIGIN_EAST, ORIGIN_NORTH - places[:, 2]])


def write_road_network(route):
    """All the roads, the route first, for the map and for putting the car back on the road.

    Little-endian: number of roads, number of points; for each road, its number of points, then its kind, then its half
    width; all the points (x, y, z of the game); the names, one per line. For a branch, only the streets that the route
    does not have.
    """
    kinds, half_widths, names = [0], [float(np.median(route.half_width))], [""]
    lines = [np.c_[route.axis, route.altitude][::EVERY]]
    known = _known_streets() if BRANCH else None
    for street in route.streets:
        if known and known.query(street.points[:, :2])[0].max() < SAME_STREET:
            continue
        flags = ONE_WAY * bool(street.one_way) + ROUNDABOUT * bool(street.roundabout) + PRIVATE * bool(street.private)
        kinds.append(street.importance + flags)
        half_widths.append(street.half_width)
        lines.append(np.c_[street.points[:, :2], street.altitude])
        names.append(" · ".join(filter(None, (street.number, street.name))).replace("\n", " "))
    places = np.vstack(lines)
    places = np.c_[places[:, 0] - ORIGIN_EAST, places[:, 2], ORIGIN_NORTH - places[:, 1]]
    with open(ASSETS / "road_network.bin", "wb") as file:
        file.write(np.array([len(lines), len(places)], "<i4").tobytes())
        file.write(np.array([len(line) for line in lines], "<i4").tobytes())
        file.write(np.array(kinds, "<i4").tobytes())
        file.write(np.array(half_widths, "<f4").tobytes())
        file.write(places.astype("<f4").tobytes())
        file.write("\n".join(names).encode())
