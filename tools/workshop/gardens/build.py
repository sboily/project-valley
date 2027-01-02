"""Step "gardens": ornamental trees and flowers of the valley of Serre Chevalier.

For each tile of the valley:
  assets/gardens/<tile>.gardens   how many trees its .trees file has, how many of them these replace, their ranks, then
                                  the trees that are drawn instead or added (vegetation/instances.py). The .trees file
                                  is left as it is, for the games that do not know the gardens.
  assets/flowers/<tile>.flowers   clumps of flowers, hidden in winter
  assets/parks/<tile>.parks       grounds and furnishings of the public gardens in Briançon

With BRANCH, does the same for the tiles of the side road that lie in the valley.
"""

import shutil
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy.spatial import cKDTree

from workshop.frame import TILE
from workshop.gardens import parks
from workshop.gardens.planting import VALUES, Roadside, TileGarden, flower_buffer, tree_buffer
from workshop.paths import ASSETS, ASSETS_OF_ROUTE, BRANCH, MESHES
from workshop.route_file import RouteFile

START = 94.5  # where the valley starts: km of the route, a little before Le Lauzet
PROCESSES = 8


def _valley():
    """The road of the valley, and the tiles around it."""
    route = RouteFile(ASSETS_OF_ROUTE / "route.json")
    first = round(START * 1000 / route.step)
    axis = route.plan[first:]
    road = Roadside(cKDTree(axis), route.half_width[first:], with_parks=bool(route.briancon) and not BRANCH)
    tiles = {
        (int(x), int(y))
        for shift in np.array(np.meshgrid((-1, 0, 1), (-1, 0, 1))).reshape(2, -1).T * TILE * 0.55
        for x, y in np.floor((axis + shift) / TILE)
    }
    if road.with_parks:
        tiles.update(parks.plans())
    return road, sorted(tile for tile in tiles if (MESHES / f"{tile[0]}_{tile[1]}.npz").exists())


def _plant(tile, road):
    name = f"{tile[0]}_{tile[1]}"
    file = ASSETS / "trees" / f"{name}.trees"
    trees = np.fromfile(file, "<f4").reshape(-1, VALUES) if file.exists() else np.zeros((0, VALUES), "<f4")
    garden = TileGarden(tile, road, trees)
    replaced, grown = garden.grow_trees()
    flowers = garden.grow_flowers()
    if road.with_parks and tile in parks.plans():
        replaced, grown, flowers = parks.furnish(garden, replaced, grown, flowers)
    if len(replaced) or len(grown.kinds):
        head = np.r_[len(trees), len(replaced), replaced].astype("<i4").tobytes()
        (ASSETS / "gardens" / f"{name}.gardens").write_bytes(head + tree_buffer(tile, grown, garden.draws).tobytes())
    if len(flowers.kinds):
        (ASSETS / "flowers" / f"{name}.flowers").write_bytes(flower_buffer(tile, flowers, garden.draws).tobytes())
    return len(replaced), len(grown.kinds), len(flowers.kinds)


def main():
    for folder in ("gardens", "flowers", "parks"):
        shutil.rmtree(ASSETS / folder, ignore_errors=True)
        (ASSETS / folder).mkdir(parents=True)
    road, tiles = _valley()
    with ProcessPoolExecutor(PROCESSES) as pool:
        counts = np.array(list(pool.map(_plant, tiles, [road] * len(tiles))))
    replaced, grown, flowers = counts.sum(0)
    print(f"{len(tiles)} tiles: {replaced} trees replaced, {grown} drawn, {flowers} clumps of flowers")
