"""Altitude of the ground under the lifts, from the 1 m survey of the mountains (data/massif)."""

from functools import cache

import numpy as np
from scipy.ndimage import map_coordinates

from workshop.frame import TILE, tile_corner
from workshop.paths import DATA

MARGIN = 16  # the survey of a tile goes beyond it by this much on each side (m)


@cache
def _survey(tile):
    """First row to the south; None where the mountain cannot be seen from the road: nobody surveyed it."""
    file = DATA / "massif" / f"{tile[0]}_{tile[1]}.npz"
    if not file.exists():
        return None
    with np.load(file) as grids:
        return grids["ground"][::-1] / 50 + float(grids["z0"])


def altitude(places):
    """At (n, 2) places in Lambert-93; not a number outside the survey."""
    found = np.full(len(places), np.nan)
    tiles = np.floor(places / TILE).astype(int)
    for tile in {tuple(t) for t in tiles.tolist()}:
        survey = _survey(tile)
        if survey is not None:
            here = (tiles == tile).all(1)
            # the first pixel covers the first metre: its middle is half a metre further
            x, y = (places[here] - tile_corner(tile)).T + MARGIN - 0.5
            found[here] = map_coordinates(survey, [y, x], order=1, mode="nearest")
    return found
