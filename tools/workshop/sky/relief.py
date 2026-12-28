"""relief.bin: altitudes of the whole region, for the shadow of the mountains at any hour (terrain_shadow.gdshader).

Width and height (whole numbers); x and z of the north-west corner in the game, and spacing (m); then the altitudes, in
tenths of a metre, from north to south.
"""

import json

import numpy as np

from workshop.paths import DATA, ROUTE

SQUARE = 8000  # side of a file of data/far_fine (m)
CELLS = 256  # per side of a square: one altitude every 31.25 m
BORDER = 16  # points that a file shares with each of its neighbours


def _region():
    """Altitudes (m), and x and y of the south-west corner in Lambert 93."""
    files = sorted((DATA / "far_fine").glob("*.npz"))
    corners = np.array([[int(value) for value in file.stem.split("_")] for file in files])
    west, south = corners.min(0)
    columns, rows = (corners.max(0) - corners.min(0)) // SQUARE + 1
    region = np.zeros((rows * CELLS, columns * CELLS), "f4")
    for file, (x, y) in zip(files, corners, strict=True):
        with np.load(file) as square:
            fine = square["z"][BORDER:-BORDER, BORDER:-BORDER].astype("f4") / 10
        i, j = (rows - 1 - (y - south) // SQUARE) * CELLS, (x - west) // SQUARE * CELLS
        region[i : i + CELLS, j : j + CELLS] = fine.reshape(CELLS, 4, CELLS, 4).mean((1, 3))
    return region, west, south


def save_relief(folder):
    """Returns the number of altitudes from west to east and from north to south."""
    region, west, south = _region()
    height, width = region.shape
    origin = json.loads(ROUTE.read_text())["lambert93_origin"]
    north = south + height // CELLS * SQUARE
    corner = np.array([west - origin[0], origin[1] - north, SQUARE / CELLS], "<f4")
    altitudes = np.rint(region * 10).astype("<u2")
    size = np.array([width, height], "<i4")
    (folder / "relief.bin").write_bytes(size.tobytes() + corner.tobytes() + altitudes.tobytes())
    return width, height
