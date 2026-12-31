"""Altitude of the ground and height of the forest under the lifts and the ski runs, from the 1 m survey of the
mountains (data/massif)."""

from functools import cache

import numpy as np
from scipy.ndimage import map_coordinates

from workshop.frame import TILE, tile_corner
from workshop.paths import DATA
from workshop.route_file import RouteFile

MARGIN = 16  # the survey of a tile goes beyond it by this much on each side (m)
GROUND_STEPS, HEIGHT_STEPS = 50, 5  # per metre


@cache
def _seen_from_route():
    """Tiles of the mountains around the route. Those that only a side road shows are surveyed too, but most players do
    not have them."""
    return set(RouteFile().detailed_mountains)


@cache
def _survey(tile):
    """Ground and vegetation, first row to the south; None where the mountain cannot be seen from the route."""
    file = DATA / "massif" / f"{tile[0]}_{tile[1]}.npz"
    if tile not in _seen_from_route() or not file.exists():
        return None
    with np.load(file) as grids:
        return grids["ground"][::-1] / GROUND_STEPS + float(grids["z0"]), grids["high"][::-1]


def altitude(places):
    """At (n, 2) places in Lambert-93; not a number outside the survey."""
    return _read(places, 0, order=1)


def vegetation(places):
    """Height of what stands there, trees or buildings (m); not a number outside the survey."""
    return _read(places, 1, order=0) / HEIGHT_STEPS


def _read(places, layer, order):
    found = np.full(len(places), np.nan)
    tiles = np.floor(places / TILE).astype(int)
    for tile in {tuple(t) for t in tiles.tolist()}:
        survey = _survey(tile)
        if survey is not None:
            here = (tiles == tile).all(1)
            # the first pixel covers the first metre: its middle is half a metre further
            x, y = (places[here] - tile_corner(tile)).T + MARGIN - 0.5
            found[here] = map_coordinates(survey[layer], [y, x], order=order, mode="nearest", output=float)
    return found
