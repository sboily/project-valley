"""Ski lifts of the valley of Serre Chevalier, in data/ski_lifts.json.

- "topo": the cables of BD TOPO (IGN), whose points are the pylons; most have the altitude of the cable;
- "map": those of OpenStreetMap, which know every pylon, the seats, the passengers per hour and the time that it takes.
"""

import json

from workshop.download import client, ign
from workshop.download.corridor import Area, to_degrees
from workshop.download.files import whole_file
from workshop.paths import DATA

FILE = DATA / "ski_lifts.json"
AREA = Area(972000, 6427000, 987000, 6437500)  # from Le Monêtier-les-Bains to Briançon, Lambert-93
SERVERS = client.Overpass((client.MAIN, client.KUMI, client.PRIVATE_COFFEE), attempts=8, timeout=60, pause=3)


def download_ski_lifts():
    if FILE.exists():
        return
    west, south = to_degrees(AREA.west, AREA.south)
    east, north = to_degrees(AREA.east, AREA.north)
    answer = SERVERS.ask(
        f"[out:json][timeout:50][bbox:{south:.5f},{west:.5f},{north:.5f},{east:.5f}];way[aerialway];out geom;"
    )
    if answer is None:
        raise client.DownloadError("Overpass: the ski lifts failed")
    topo = ign.objects("BDTOPO_V3:transport_par_cable", AREA)
    with whole_file(FILE) as out:
        out.write(json.dumps(dict(topo=topo, map=answer.json()["elements"])).encode())
    print("ski lifts:", len(topo), "cables of BD TOPO,", len(answer.json()["elements"]), "of OpenStreetMap", flush=True)
