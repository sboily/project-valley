"""Objects of OpenStreetMap along the road, asked from the public Overpass servers leg by leg and piece by piece.

- data/osm_<leg>_<piece>.json: roads and buildings at the edge of the route, villages, passes;
- data/surroundings_<leg>_<piece>.json: other streets, paths, water and car parks, used to paint the ground;
- data/signs_<leg>_<piece>.json: signs, traffic lights, stops, give-ways and zebra crossings.
"""

import json
import math

import numpy as np

from workshop.download import bd_topo, client
from workshop.download.corridor import SURVEYED, axis, file_of, itinerary, points_at, to_degrees
from workshop.download.files import whole_file

ROADSIDE = client.Overpass((client.KUMI, client.MAIN), attempts=8, timeout=100, pause=3)
ROADSIDE_PIECE = 6000  # m
SURROUNDINGS = client.Overpass(
    (client.KUMI, client.MAIN, client.PRIVATE_COFFEE), attempts=4, timeout=45, pause=2, threads=2
)
SURROUNDINGS_PIECE = 4000  # m
SURROUNDINGS_REQUEST = 1000  # m: public servers refuse the big requests
SIGNS = client.Overpass(
    (client.MAIN, client.KUMI, client.PRIVATE_COFFEE), attempts=24, timeout=55, pause=2, longest_pause=20
)
SIGNS_PIECE = 500  # points of the axis


def _line(route, distances):
    """These points of the route, as Overpass wants them: latitude, longitude, latitude…"""
    longitudes, latitudes = route.degrees_at(distances)
    return ",".join(f"{lat:.5f},{lon:.5f}" for lat, lon in zip(latitudes, longitudes, strict=True))


def download_roadside():
    for leg in SURVEYED:
        _roadside_of(leg)


def _roadside_of(leg):
    route = itinerary([leg])
    starts = np.arange(0, route.length, ROADSIDE_PIECE)

    def piece(k):
        file = file_of("osm", leg, k)
        if file.exists():
            return
        end = min(starts[k] + ROADSIDE_PIECE + 50, route.length)
        line = _line(route, np.arange(starts[k] - 50, end, 60))
        buildings = f"way[building](around:170,{line});relation[building][type=multipolygon](around:170,{line});"
        answer = ROADSIDE.ask(f"""[out:json][timeout:80];
(way[highway](around:40,{line});{buildings});out geom;
node[place~"^(city|town|village|hamlet|suburb)$"](around:900,{line});out;
node[natural=saddle](around:400,{line});out;""")
        if answer is None:
            raise client.DownloadError(f"Overpass: piece {k} failed")
        with whole_file(file) as out:
            out.write(answer.content)
        print("osm", leg.name, k, len(answer.content) // 1024, "kB", flush=True)

    client.in_parallel(piece, range(len(starts)), ROADSIDE.threads)


def _surroundings_of(route, start, end, first_server):
    """Everything around a piece of the route, by kind and identifier; None if the servers do not answer."""
    found = {}
    for place in np.arange(start, end, SURROUNDINGS_REQUEST):
        line = _line(route, np.arange(place, min(place + SURROUNDINGS_REQUEST, route.length) + 1, 125))
        query = f"""[out:json][timeout:60];
(way[highway](around:330,{line});way[natural=water](around:500,{line});relation[natural=water](around:500,{line});
way[amenity=parking](around:300,{line});way[waterway~"^(river|stream|canal)$"](around:400,{line}););out geom;"""
        answer = SURROUNDINGS.ask(query, first_server)
        if answer is None:
            return None
        found |= {(element["type"], element["id"]): element for element in answer.json()["elements"]}
    return found


def download_surroundings():
    for leg in SURVEYED:
        _surroundings_along(leg)


def _surroundings_along(leg):
    route = itinerary([leg])
    starts = np.arange(0, route.length, SURROUNDINGS_PIECE)

    def piece(k):
        file = file_of("surroundings", leg, k)
        if file.exists():
            return
        end = min(starts[k] + SURROUNDINGS_PIECE, route.length)
        found = _surroundings_of(route, starts[k], end, k)
        if found is None:
            found = bd_topo.like_openstreetmap(route, points_at(np.arange(starts[k], end + 1, 100), route.plan))
            print("surroundings", leg.name, k, ": Overpass unavailable, using IGN BD TOPO", flush=True)
        with whole_file(file) as out:
            out.write(json.dumps({"elements": list(found.values())}).encode())
        print("surroundings", leg.name, k, len(found), "objects", flush=True)

    client.in_parallel(piece, range(len(starts)), SURROUNDINGS.threads)


def download_signs():
    for leg in SURVEYED:
        _signs_along(leg)


def _signs_along(leg):
    line = axis([leg])
    longitudes, latitudes = to_degrees(line[:, 0], line[:, 1])

    def piece(k):
        file = file_of("signs", leg, k)
        if file.exists():
            return
        near = slice(k * SIGNS_PIECE, (k + 1) * SIGNS_PIECE + 10)
        lat, lon = latitudes[near], longitudes[near]
        zone = f"{lat.min() - 0.0009:.5f},{lon.min() - 0.0012:.5f},{lat.max() + 0.0009:.5f},{lon.max() + 0.0012:.5f}"
        kinds = "stop|give_way|traffic_signals|crossing|mini_roundabout|speed_camera|milestone|bus_stop"
        answer = SIGNS.ask(
            f'[out:json][timeout:50][bbox:{zone}];(node[highway~"^({kinds})$"];node[traffic_sign];'
            "node[railway=level_crossing];)->.s;.s out;way(bn.s)[highway];out;",
            k,
        )
        if answer is None:
            print("signs", leg.name, k, ": Overpass unavailable, using the default rules", flush=True)
            return
        with whole_file(file) as out:
            out.write(answer.content)
        print("signs", leg.name, k, len(answer.json()["elements"]), flush=True)

    client.in_parallel(piece, range(math.ceil(len(line) / SIGNS_PIECE)), SIGNS.threads)
