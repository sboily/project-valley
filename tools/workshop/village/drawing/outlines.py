"""Plane outlines and curves that the drawings share."""

import numpy as np
import shapely


def rectangle(u, v, width, height):
    """Corners, counterclockwise from the bottom left."""
    return np.array([[u, v], [u + width, v], [u + width, v + height], [u, v + height]])


def arch(u, v, width, height, rise=None, count=9):
    """Outline of an arched opening: bottom left, bottom right, then the arch from right to left.

    rise: height of the arch itself, up to half the width (round arch); count: number of points of the arch.
    """
    f = min(width / 2, height * 0.45) if rise is None else rise
    r = (width * width / 4 + f * f) / (2 * f)
    a = np.arcsin(min(width / 2 / r, 1))
    a = np.pi - a if f > width / 2 + 1e-6 else a
    t = np.linspace(a, -a, count)
    return np.vstack(
        [[u, v], [u + width, v], np.c_[u + width / 2 + r * np.sin(t), v + height - r + r * np.cos(t)]],
    )


def hanging(start, end, sag, count=9):
    """Points of a hose or a chain that hangs between two places."""
    t = np.linspace(0, 1, count)[:, None]
    p = np.asarray(start) * (1 - t) + np.asarray(end) * t
    p[:, 2] -= sag * 4 * (t * (1 - t))[:, 0]
    return p


def triangulate(shape):
    """Counterclockwise triangles of a polygon, one after the other: (3 n, 2)."""
    triangles = [
        np.array(t.exterior.coords)[:3]
        for g in getattr(shape, "geoms", [shape])
        if g.geom_type == "Polygon" and g.area > 1e-4
        for t in shapely.constrained_delaunay_triangles(g).geoms
    ]
    if not triangles:
        return np.zeros((0, 2))
    w = np.stack(triangles)
    d1, d2 = w[:, 1] - w[:, 0], w[:, 2] - w[:, 0]
    clockwise = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0] < 0
    w[clockwise] = w[clockwise][:, ::-1]
    return w.reshape(-1, 2)
