"""Cuts the few trees and bushes that stand on a ski run: the laser survey is some years old, and it took poles and snow
guns for trees."""

import numpy as np
import shapely

from workshop.frame import TILE, tile_corner, tile_square
from workshop.paths import ASSETS

VALUES = 16  # per plant in a file, see vegetation/instances.py
KINDS = ("trees", "bushes")
EDGE = 2.0  # what grows this close to the edge of a run stays: the map is not that precise (m)


def clear(zones):
    """zones: polygons of the runs. Returns the number of plants that are gone."""
    cleared = shapely.unary_union(zones).buffer(-EDGE)
    shapely.prepare(cleared)
    west, south, east, north = (int(v // TILE) for v in cleared.bounds)
    cut = 0
    for tile in ((i, j) for i in range(west, east + 1) for j in range(south, north + 1)):
        if not shapely.intersects(cleared, tile_square(tile)):
            continue
        for kind in KINDS:
            file = ASSETS / kind / f"{tile[0]}_{tile[1]}.{kind}"
            if file.exists():
                cut += _clear_file(file, tile, cleared)
    return cut


def _clear_file(file, tile, cleared):
    plants = np.fromfile(file, "<f4").reshape(-1, VALUES)
    west, south = tile_corner(tile)
    gone = shapely.contains_xy(cleared, west + plants[:, 3], south - plants[:, 11])
    if gone.any():
        plants[~gone].tofile(file)
    return int(gone.sum())
