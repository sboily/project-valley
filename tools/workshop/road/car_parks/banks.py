"""Car parks that the map draws across a bank or a wall: only their flat parts are kept, each one at its own level."""

import numpy as np
import shapely
from scipy import ndimage

from workshop.shapes.polygons import grid_of_points, polygons_of, triangulate

STEEPEST = 0.22  # slope that no car park reaches
BANK = 0.28  # slope of the relief from which it is a bank
SMALLEST_BANK = 8  # under this, it is a bump, that levelling the car park takes away (m²)
SMALLEST_PART = 22.0  # flat part that is kept (m²)
NARROWEST = 4.0  # m
ROUNDING = 1.0  # of the edges of the banks, surveyed by squares (m)
STRAIGHT = 1.2  # the same edges are straight within this much (m)


def steep_area(outline, altitude):
    """Surface where cars would stand on a slope (m²). altitude(x, y): of the car park, once it is levelled."""
    points, triangles = triangulate(shapely.MultiPolygon([outline]), 3.0, 3.0)
    if not len(triangles):
        return 0.0
    a, b, c = np.moveaxis(np.c_[points, altitude(*points.T)][triangles], 1, 0)
    normal = np.cross(b - a, c - a)
    steep = np.hypot(normal[:, 0], normal[:, 1]) > STEEPEST * np.abs(normal[:, 2])
    return np.abs(normal[steep, 2]).sum() / 2


def find_banks(bounds, ground):
    """Where the relief is too steep for a car park. ground(points): its altitude."""
    x0, y0, x1, y1 = bounds
    points = grid_of_points((np.floor(x0), np.floor(y0), x1, y1), 1.0) + 0.5
    rows = int(round(points[-1, 1] - points[0, 1])) + 1
    east, west, north, south = (ground(points + shift) for shift in ((1, 0), (-1, 0), (0, 1), (0, -1)))
    steep = (np.hypot(east - west, north - south) / 2 > BANK).reshape(rows, -1)
    rank, _ = ndimage.label(steep, np.ones((3, 3)))
    size = np.bincount(rank.ravel())
    size[0] = 0
    squares = points[(size >= SMALLEST_BANK)[rank].ravel()]
    if not len(squares):
        return shapely.MultiPolygon()
    banks = shapely.union_all(shapely.box(*(squares - 0.5).T, *(squares + 0.5).T))
    return banks.buffer(ROUNDING, quad_segs=2).buffer(-ROUNDING, quad_segs=2).simplify(STRAIGHT)


def flat_parts(outline, banks):
    """What is left of an outline between the banks that cross it: its polygons."""
    flat = outline.difference(banks)
    flat = flat.buffer(-ROUNDING, join_style="mitre").buffer(ROUNDING, join_style="mitre").intersection(outline)
    parts = polygons_of(flat.simplify(0.12))
    return [part for part in parts if part.area > SMALLEST_PART and not part.buffer(-NARROWEST / 2).is_empty]
