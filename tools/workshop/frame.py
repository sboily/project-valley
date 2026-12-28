"""Frame shared by everything the "geometry" step builds.

Metres, Lambert-93: x = east, y = north, z = altitude. The world is cut into square tiles named (column, row) = (x //
TILE, y // TILE). The game counts from the corner of one of them, with y = up and z = south.
"""

import numpy as np
import shapely

from workshop.download import corridor

TILE = corridor.TILE  # side of a tile (m)
IMAGE_MARGIN = 32  # the images laid on a tile go beyond it by this much on each side (m)
IMAGE_SIDE = TILE + 2 * IMAGE_MARGIN  # what they cover (m)
ORIGIN_TILE = (1830, 12584)
ORIGIN_EAST, ORIGIN_NORTH = ORIGIN_TILE[0] * TILE, ORIGIN_TILE[1] * TILE

STEP = 3.0  # between two points of the axis of the route (m)


def tile_of(place):
    """Name of the tile that holds a point."""
    return int(place[0] // TILE), int(place[1] // TILE)


def tile_corner(tile):
    """South-west corner of a tile."""
    return tile[0] * TILE, tile[1] * TILE


def photo_uv(places):
    """Texture coordinates, on the images laid on a tile, of places counted from its corner."""
    return np.clip((places[:, :2] + IMAGE_MARGIN) / IMAGE_SIDE, 0, 1)


def tile_square(tile):
    west, south = tile_corner(tile)
    return shapely.box(west, south, west + TILE, south + TILE)
