"""Files of the plants and of the rocks: buffers of Godot's MultiMesh, 16 numbers per instance.

Three rows of four numbers (axes of the model and place, in the frame of the game: y up, z south, from the corner of the
tile), then the tint and a fourth number whose meaning depends on the file.
"""

import numpy as np

from workshop.frame import tile_corner


def upright(tile, places, altitudes, size, turn, colors, alpha):
    """(n, 16) buffer of objects standing upright; size: length, height, width (m); turn: angle around the vertical."""
    corner_x, corner_y = tile_corner(tile)
    length, height, width = size
    cos, sin, zero = np.cos(turn), np.sin(turn), np.zeros(len(places))
    return np.c_[
        length * cos,
        zero,
        width * sin,
        places[:, 0] - corner_x,
        zero,
        height,
        zero,
        altitudes,
        -length * sin,
        zero,
        width * cos,
        -(places[:, 1] - corner_y),
        colors,
        alpha,
    ].astype("<f4")
