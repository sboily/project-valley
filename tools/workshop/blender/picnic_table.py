"""Picnic table of the car parks: boards cut in the photo of planks drawn on the sheet of the parked cars."""

import math

import numpy as np

from workshop.blender.shapes import Shape, joined
from workshop.cars.traffic_cars import WHEEL_CELL, on_sheet

CORNERS = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)])
FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
# The planks take the right half of their cell, in pixels
PLANKS_LEFT, PLANKS_TOP = 518, 8
PLANKS_RIGHT, PLANKS_BOTTOM = 1018, 506


def _board(centre, half_size, tilt=0.0):
    """A block of wood turned by `tilt` around x. Where the photo is cut depends on its place: no two look alike."""
    centre, half_size = np.array(centre, float), np.array(half_size, float)
    square = CORNERS * half_size
    c, s = math.cos(tilt), math.sin(tilt)
    turned = np.c_[square[:, 0], square[:, 1] * c - square[:, 2] * s, square[:, 1] * s + square[:, 2] * c] + centre
    along = int(np.argmax(half_size))  # the grain of the wood follows the longest side
    start = [PLANKS_LEFT + (abs(centre[0] * 97) % 60), PLANKS_TOP + (abs(centre[1] * 1313) % 380)]
    vertices, triangles, uv = [], [], []
    for face in FACES:
        flat = square[list(face)]
        across = [axis for axis in range(3) if axis != along and np.ptp(flat[:, axis]) > 1e-6]
        width = flat[:, across[0]] * 420 if across else flat[:, along] * 0
        pixels = np.c_[(flat[:, along] + half_size[along]) * 200 % 505, width]
        pixels = np.minimum(pixels - pixels.min(0) + start, [PLANKS_RIGHT, PLANKS_BOTTOM])
        first = len(vertices)
        vertices += list(turned[list(face)])
        for corners in ([0, 1, 2], [0, 2, 3]):
            triangles.append([first + corner for corner in corners])
            uv.append(on_sheet(pixels[corners], WHEEL_CELL))
    return Shape(np.array(vertices), np.array(triangles), np.array(uv))


def table_shape():
    """1.9 m long, along x."""
    boards = [_board((0, y, 0.74), (0.95, 0.068, 0.022)) for y in (-0.30, -0.15, 0, 0.15, 0.30)]
    boards += [_board((0, y, 0.44), (0.95, 0.12, 0.022)) for y in (-0.72, 0.72)]  # benches
    for x in (-0.62, 0.62):
        boards += [
            _board((x, 0, 0.40), (0.045, 0.80, 0.03)),
            _board((x, 0, 0.70), (0.045, 0.36, 0.025)),
            _board((x, 0.36, 0.36), (0.03, 0.045, 0.41), 0.42),
            _board((x, -0.36, 0.36), (0.03, 0.045, 0.41), -0.42),
        ]
    return joined([board.turned_outwards() for board in boards])
