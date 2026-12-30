"""The middle line of a drawn shape, one cell wide (thinning of Zhang and Suen, 1984)."""

import cv2
import numpy as np

# neighbours of a cell, clockwise from the north, each with its own bit
WEIGHTS = np.array([[128, 1, 2], [64, 0, 4], [32, 16, 8]], "f4")


def _removable():
    """For each arrangement of the eight neighbours and each of the two passes, whether the cell can go."""
    bits = (np.arange(256)[:, None] >> np.arange(8)) & 1
    count = bits.sum(1)
    changes = ((bits == 0) & (np.roll(bits, -1, 1) == 1)).sum(1)
    n, e, s, w = bits[:, 0], bits[:, 2], bits[:, 4], bits[:, 6]
    common = (count >= 2) & (count <= 6) & (changes == 1)
    first = common & (n * e * s == 0) & (e * s * w == 0)
    second = common & (n * e * w == 0) & (n * s * w == 0)
    return [first.astype("u1"), second.astype("u1")]


TABLES = _removable()


def thin(shape):
    """shape: True inside. Returns the same, reduced to its middle lines."""
    left = shape.astype("u1")
    while True:
        gone = 0
        for table in TABLES:
            around = cv2.filter2D(left, cv2.CV_32F, WEIGHTS, borderType=cv2.BORDER_CONSTANT).astype("u1")
            removed = cv2.LUT(around, table) & left
            gone += int(removed.sum())
            left -= removed
        if not gone:
            return left.astype(bool)
