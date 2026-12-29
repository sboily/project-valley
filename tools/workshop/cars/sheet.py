"""The sheet of the parked cars and of the traffic: one cell per model, the last one for the wheels and the wood of the
picnic tables.

Blender imports this module too: NumPy only.
"""

import numpy as np

CELL = 1024  # pixels
COLUMNS, ROWS = 4, 4  # of the sheet
WHEEL_CELL = COLUMNS * ROWS - 1
# Plain squares in the bottom right corner of each cell, from right to left, for the parts that no view shows
SWATCH = 14  # pixels
SWATCHES = ("dark", "black", "chrome", "grey", "glass", "red", "paint")
# In the last cell, in pixels
CENTRES = ((256, 256), (256, 768), (768, 768))  # of the designs of wheels
TYRE_EDGE, RIM = 249, 178  # radii


def on_sheet(pixels, cell):
    """Texture coordinates of pixels of a cell."""
    column, row = cell % COLUMNS, cell // COLUMNS
    u = (pixels[..., 0] + column * CELL) / (COLUMNS * CELL)
    return np.stack([u, 1 - (pixels[..., 1] + row * CELL) / (ROWS * CELL)], -1)


def swatch(name, cell):
    """Texture coordinates of the middle of a plain square."""
    x = CELL - SWATCH * (SWATCHES.index(name) + 0.5)
    return on_sheet(np.array([x, CELL - SWATCH / 2]), cell)
