"""Lines of points seen from above: lengths, directions, regular spacing.

The road, the streets and the streams are such lines.
"""

import multiprocessing

import numpy as np
from scipy.ndimage import gaussian_filter1d

LARGE_BATCH = 5000  # points


def distances_along(points):
    """Distance along the line from its first point to each of the others; only the first two columns count."""
    return np.r_[0, np.cumsum(np.hypot(*np.diff(points[:, :2], axis=0).T))]


def resample(points, step):
    """Points at regular intervals along a line (all the columns are interpolated)."""
    known = distances_along(points)
    wanted = np.linspace(0, known[-1], max(2, int(round(known[-1] / step)) + 1))
    return np.stack([np.interp(wanted, known, points[:, k]) for k in range(points.shape[1])], 1)


def tangents(points):
    """Unit vectors along the line, one per point."""
    t = np.gradient(points[:, :2], axis=0)
    return t / np.maximum(np.hypot(*t.T), 1e-9)[:, None]


def to_the_left(tangent):
    """Unit vectors towards the left of someone who follows these directions."""
    return np.c_[-tangent[:, 1], tangent[:, 0]]


def smoothed(points, sigma):
    """The line without its angles; sigma in number of points."""
    return np.stack([gaussian_filter1d(points[:, k], sigma, mode="nearest") for k in (0, 1)], 1)


def runs(mask):
    """Stretches where the mask is true: [(first, after the last)]."""
    bounds = np.flatnonzero(np.diff(np.r_[0, np.asarray(mask).astype(int), 0]))
    return list(zip(bounds[::2], bounds[1::2], strict=True))


def search_threads(points):
    """Threads of a neighbour search: all the cores (-1) for a large batch, a single one otherwise.

    Starting them would cost more than a small search; and the processes of a pool already share the cores.
    """
    alone = multiprocessing.parent_process() is None
    return -1 if alone and len(points) > LARGE_BATCH else 1
