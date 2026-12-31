"""Command "download": relief, aerial photos, roads and buildings of the region, from IGN and OpenStreetMap.

    uv run workshop download [data set…]     (everything by default)

Can be run again: what is already in data/ or in the textures of the game is not downloaded again.
"""

import sys
import time

from workshop.download import (
    bd_topo,
    distant_tiles,
    mountains,
    near_tiles,
    openstreetmap,
    ski_lifts,
    ski_runs,
    timetables,
    villages,
)
from workshop.download.corridor import itinerary, tiles
from workshop.paths import DATA

DATA_SETS = {
    "osm": openstreetmap.download_roadside,
    "surroundings": openstreetmap.download_surroundings,
    "topo": bd_topo.download_layers,
    "signs": openstreetmap.download_signs,
    "relief": near_tiles.download_relief,
    "fine_relief": near_tiles.download_fine_relief,
    "photos": near_tiles.download_photos,
    "distant": distant_tiles.download_distant,
    "fine_distant": distant_tiles.download_fine_distant,
    "villages": villages.survey_villages,
    "ski_lifts": ski_lifts.download_ski_lifts,
    "ski_runs": ski_runs.download_ski_runs,
    "timetables": timetables.download_timetables,
    "massif": mountains.survey_mountains,  # after "fine_distant", which tells which mountains can be seen
}


def main():
    wanted = sys.argv[1:] or list(DATA_SETS)
    if unknown := set(wanted) - set(DATA_SETS):
        sys.exit(f"unknown: {', '.join(sorted(unknown))}. Choose from: {', '.join(DATA_SETS)}")
    DATA.mkdir(exist_ok=True)
    (DATA / ".gdignore").touch()
    print(f"itinerary: {itinerary().announced_length / 1000:.1f} km, {len(tiles())} tiles", flush=True)
    for name in wanted:
        start = time.time()
        DATA_SETS[name]()
        print(name, f"{time.time() - start:.0f} s", flush=True)
