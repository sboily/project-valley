"""Detailed survey of the mountains near the road (see visible_mountains.py), in data/massif/.

- cells_<leg>.json: tiles to survey because of this leg of the route;
- <tile>.npz: ground (steps of 2 cm above z0) and height of the vegetation (steps of 20 cm), 1 m per pixel;
- buildings.npz: outlines and heights of the buildings: a roof measured by the laser is not a tree;
- forest_<leg>.json: stands of the forest inventory (BD Forêt), which give the species of the trees;
- godot/assets/textures/ground/<tile>.jpg: photo, 56 cm per pixel.
"""

import json

import numpy as np
import shapely

from workshop.download import client, ign
from workshop.download.corridor import LEGS, TILE, Area, file_of, files_of
from workshop.download.files import whole_file
from workshop.download.near_tiles import around, save_photo, width_of
from workshop.download.visible_mountains import choose_tiles
from workshop.paths import DATA, TEXTURES

FOLDER = DATA / "massif"
CELLS, FOREST = "massif/cells", "massif/forest"  # files of each leg
MARGIN = 16  # around each tile (m)
PHOTO_WIDTH = 1024  # pixels
GROUND_STEPS, HEIGHT_STEPS = 50, 5  # per metre
BLOCK = 4  # the buildings are asked for by blocks of 4 x 4 tiles


def surveyed_tiles():
    """All the chosen tiles."""
    return sorted({tuple(tile) for file in files_of(CELLS) for tile in json.loads(file.read_text())})


def _choose_tiles(leg):
    file = file_of(CELLS, leg)
    if not file.exists():
        chosen = sorted(choose_tiles(leg))
        with whole_file(file) as out:
            out.write(json.dumps(chosen).encode())


def _survey(tile):
    file = FOLDER / f"{tile[0]}_{tile[1]}.npz"
    if file.exists():
        return
    area, width = around(tile, MARGIN), TILE + 2 * MARGIN
    ground = ign.ground(area, width, width)
    heights = ign.grid(ign.HEIGHTS, area, width, width)
    lowest = float(np.floor(ground[ground > ign.LOWEST].min()))
    with whole_file(file) as out:
        np.savez_compressed(
            out,
            z0=lowest,
            ground=np.clip(np.round((ground - lowest) * GROUND_STEPS), 0, 65535).astype("u2"),
            high=np.clip(np.round(np.where(heights > -50, heights, 0) * HEIGHT_STEPS), 0, 255).astype("u1"),
        )


def _photograph(tile):
    file = TEXTURES / "ground" / f"{tile[0]}_{tile[1]}.jpg"
    if not file.exists() or width_of(file) < PHOTO_WIDTH:
        save_photo(tile, PHOTO_WIDTH)


def _forest(leg):
    """Kinds and outlines of the forest stands."""
    file = file_of(FOREST, leg)
    if file.exists():
        return
    corners = np.array(json.loads(file_of(CELLS, leg).read_text()))
    area = Area(*corners.min(0) * TILE, *(corners.max(0) + 1) * TILE)
    stands = ign.objects("LANDCOVER.FORESTINVENTORY.V2:formation_vegetale", area)
    useful = ("code_tfv", "tfv", "essence")
    kept = [
        dict(a={k: v for k, v in stand["properties"].items() if k in useful}, g=stand["geometry"]) for stand in stands
    ]
    with whole_file(file) as out:
        out.write(json.dumps(kept, ensure_ascii=False).encode())
    print("massif", leg.name, len(kept), "forest stands", flush=True)


def _read_buildings(file):
    """Tiles already covered, then outline (WKB) and height of each building, by identifier."""
    if not file.exists():
        return set(), {}
    with np.load(file) as known:
        tiles = {tuple(tile) for tile in known["cells"].tolist()}
        outlines, ends = known["wkb"].tobytes(), np.cumsum(known["sizes"]).tolist()
        starts = [0, *ends][:-1]
        names, heights = known["keys"].tolist(), known["heights"].tolist()
    buildings = {
        name: (outlines[start:end], height)
        for name, start, end, height in zip(names, starts, ends, heights, strict=True)
    }
    return tiles, buildings


def _buildings_of(block):
    side = BLOCK * TILE
    west, south = block[0] * side, block[1] * side
    found = {}
    for building in ign.objects("BDTOPO_V3:batiment", Area(west, south, west + side, south + side)):
        properties = building["properties"]
        outline = shapely.make_valid(shapely.force_2d(shapely.geometry.shape(building["geometry"])))
        found[properties["cleabs"]] = (shapely.to_wkb(outline), float(properties.get("hauteur") or 0))
    return found


def _survey_buildings(tiles):
    """Adds the buildings of the tiles that are not covered yet."""
    file = FOLDER / "buildings.npz"
    covered, buildings = _read_buildings(file)
    blocks = sorted({(i // BLOCK, j // BLOCK) for i, j in tiles if (i, j) not in covered})
    if not blocks:
        return
    for found in client.in_parallel(_buildings_of, blocks):
        buildings |= found
    covered |= {(a * BLOCK + i, b * BLOCK + j) for a, b in blocks for i in range(BLOCK) for j in range(BLOCK)}
    names = sorted(buildings)
    with whole_file(file) as out:
        np.savez_compressed(
            out,
            cells=np.array(sorted(covered)),
            keys=np.array(names),
            sizes=np.array([len(buildings[name][0]) for name in names]),
            heights=np.array([buildings[name][1] for name in names]),
            wkb=np.frombuffer(b"".join(buildings[name][0] for name in names), "u1"),
        )
    print("massif", len(names), "buildings", flush=True)


def survey_mountains():
    for leg in LEGS:
        _choose_tiles(leg)
        _forest(leg)
    tiles = surveyed_tiles()
    tasks = [(task, tile) for tile in tiles for task in (_survey, _photograph)]
    client.in_parallel(lambda task: task[0](task[1]), tasks, client.MANY_THREADS)
    _survey_buildings(tiles)
    print("massif", len(tiles), "cells", flush=True)
