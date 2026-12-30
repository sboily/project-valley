"""Cuts the trees that the cabins, the chairs, the pylons or the stations of the lifts would go through.

The laser survey of the forest took some pylons for trees, and the lines are laid from other surveys.
"""

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner
from workshop.paths import ASSETS

VALUES = 16  # per tree in a .trees file, see vegetation/instances.py
ASIDE, BELOW = 3.5, 4.5  # room around a cable: on each side, and under it for what hangs there (m)
AROUND_PYLON, AROUND_STATION = 2.5, 2.5  # m


def cut_trees(loops, pylons, stations):
    """loops, pylons: x, y, altitude, in Lambert-93; stations: outlines. Returns the numbers of trees and tiles."""
    cables, feet, stations = cKDTree(loops[:, :2]), cKDTree(pylons[:, :2]), shapely.unary_union(stations)
    cut = tiles = 0
    for tile in sorted(set(map(tuple, (loops[:, :2] // TILE).astype(int).tolist()))):
        file = ASSETS / "trees" / f"{tile[0]}_{tile[1]}.trees"
        if not file.exists():
            continue
        trees = np.fromfile(file, "<f4").reshape(-1, VALUES)
        west, south = tile_corner(tile)
        places = np.c_[west + trees[:, 3], south - trees[:, 11]]
        tops = trees[:, 7] + trees[:, 5]
        distance, nearest = cables.query(places, distance_upper_bound=ASIDE)
        under = np.isfinite(distance)
        under[under] = tops[under] > loops[nearest[under], 2] - BELOW
        under |= (feet.query(places)[0] < AROUND_PYLON) | shapely.contains_xy(stations, *places.T)
        if under.any():
            trees[~under].tofile(file)
            cut, tiles = cut + int(under.sum()), tiles + 1
    return cut, tiles
