"""Nested right-angled triangles (RTIN): a mesh drawn from a grid of altitudes, fine where the relief needs it, large
elsewhere.

Each triangle may be split in two at the middle of its long side. It is, wherever leaving that point out would move the
ground by more than the allowed error, there or in a smaller triangle: neighbours are then always split together, and
the mesh has no holes.
"""

import numpy as np


def nested_triangles(altitudes, tolerance):
    """(n, 3, 2) corners (column, row), counterclockwise when the rows go north, of the triangles that cover a square
    grid of 2^k + 1 points; the difference to the grid stays below `tolerance`, given at each point.
    """
    return _split(_errors(altitudes, tolerance))


def _errors(altitudes, tolerance):
    """Error made without each point, or without a point that depends on it, as a share of the tolerance."""
    last = len(altitudes) - 1
    errors = np.zeros(altitudes.shape)

    def note(y, x, side_a, side_b, dependents):
        """y, x: middles of long sides; side_a, side_b: altitudes at the ends of these sides; dependents: offsets of
        smaller middles.
        """
        error = np.abs((side_a + side_b) / 2 - altitudes[y, x]) / tolerance[y, x]
        for dy, dx in dependents:
            a, b = y + dy, x + dx
            inside = (a >= 0) & (a <= last) & (b >= 0) & (b <= last)
            error = np.maximum(error, np.where(inside, errors[np.clip(a, 0, last), np.clip(b, 0, last)], 0))
        errors[y, x] = error

    half = 1
    while half < last:
        quarter = half // 2
        diagonals = [(a * quarter, b * quarter) for a in (-1, 1) for b in (-1, 1)] if quarter else []
        whole, middle = np.arange(0, last + 1, 2 * half), np.arange(half, last, 2 * half)
        y, x = _pairs(whole, middle)
        note(y, x, altitudes[y, x - half], altitudes[y, x + half], diagonals)
        x, y = y, x
        note(y, x, altitudes[y - half, x], altitudes[y + half, x], diagonals)
        y, x = _pairs(middle, middle)
        # long side along one diagonal or the other, alternately
        d = np.where(((x - half) // (2 * half) + (y - half) // (2 * half)) % 2 == 0, half, -half)
        straight = [(0, half), (0, -half), (half, 0), (-half, 0)]
        note(y, x, altitudes[y - half, x - d], altitudes[y + half, x + d], straight)
        half *= 2
    return errors


def _pairs(a, b):
    return (m.ravel() for m in np.meshgrid(a, b, indexing="ij"))


def _split(errors):
    """Splits the two halves of the square as long as the error is too large."""
    last = len(errors) - 1
    triangles = np.array([[[0, 0], [last, last], [last, 0]], [[last, last], [0, 0], [0, last]]])
    done = []
    while len(triangles):
        ends = triangles[:, 0] + triangles[:, 1]
        middle = ends // 2
        split = (ends % 2 == 0).all(1) & (errors[middle[:, 1], middle[:, 0]] > 1)
        done.append(triangles[~split])
        a, b, c = (triangles[split, k] for k in range(3))
        middle = middle[split]
        triangles = np.concatenate([np.stack([c, a, middle], 1), np.stack([b, c, middle], 1)])
    return np.concatenate(done)[:, ::-1]
