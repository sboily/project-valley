"""Ski runs, cross-country trails and snow guns of the valley of Serre Chevalier, from OpenStreetMap, in
data/ski_runs.json."""

import json

from workshop.download import client
from workshop.download.corridor import to_degrees
from workshop.download.files import whole_file
from workshop.download.ski_lifts import AREA, SERVERS
from workshop.paths import DATA

FILE = DATA / "ski_runs.json"
WANTED = '(way["piste:type"];relation["piste:type"][type=multipolygon];node[man_made=snow_cannon];);out geom;'


def download_ski_runs():
    if FILE.exists():
        return
    west, south = to_degrees(AREA.west, AREA.south)
    east, north = to_degrees(AREA.east, AREA.north)
    answer = SERVERS.ask(f"[out:json][timeout:50][bbox:{south:.5f},{west:.5f},{north:.5f},{east:.5f}];{WANTED}")
    if answer is None:
        raise client.DownloadError("Overpass: the ski runs failed")
    elements = answer.json()["elements"]
    with whole_file(FILE) as out:
        out.write(json.dumps(elements).encode())
    print("ski runs:", len(elements), "elements of OpenStreetMap", flush=True)
