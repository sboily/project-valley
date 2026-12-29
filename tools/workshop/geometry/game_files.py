"""Files that describe the roads to the game: route.json (the route) and road_network.bin (all the roads)."""

import json

import numpy as np

from workshop import frame
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, STEP, TILE
from workshop.paths import ASSETS, ROUTE
from workshop.shapes.polylines import runs

EVERY = 2  # the game reads one point of the route out of two
ONE_WAY, ROUNDABOUT, PRIVATE = 8, 16, 32  # added to the importance of a road, from 1 to 6


def write_route(route, places, tiles, mountains, stations):
    """places: towns and passes; tiles: those with a detailed mesh along the route; stations: petrol stations."""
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
        tiles=[list(tile) for tile in tiles],
        massif=[list(tile) for tile in mountains.tiles],
        off_corridor=[list(tile) for tile in mountains.outside],
        stations=stations,
    )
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


def write_road_network(route):
    """All the roads, the route first, for the map and for putting the car back on the road.

    Little-endian: number of roads, number of points; for each road, its number of points, then its kind, then its half
    width; all the points (x, y, z of the game); the names, one per line.
    """
    kinds, half_widths, names = [0], [float(np.median(route.half_width))], [""]
    lines = [np.c_[route.axis, route.altitude][::EVERY]]
    for street in route.streets:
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
