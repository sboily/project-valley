"""Chimneys and roof windows."""

import numpy as np
import shapely
from scipy.ndimage import label

from workshop.village.drawing.colours import GLASS, STONE, linear
from workshop.village.houses.roof_planes import altitude, main_axis

MOST_CHIMNEYS = 3
POT = linear("8a5a42")
WINDOW_FRAME = linear("55585a")


def _chimney(mesh, centre, along, size, levels, colour, detailed):
    """size: half its length (m); levels: altitudes (bottom, top)."""
    bottom, top = levels
    width = min(size, 0.4)
    shaft = np.clip(colour * 0.95, 0.05, 0.8)
    mesh.block("v_plaster", centre, along, (size, width), (bottom, top - 0.12), shaft)
    mesh.block("v_plaster", centre, along, (size + 0.08, width + 0.08), (top - 0.12, top), STONE * 0.7, underside=True)
    if detailed:
        mesh.block("v_plaster", centre, along, (size * 0.5, 0.16), (top, top + 0.28), POT)
        cap = (top + 0.28, top + 0.33)
        mesh.block("v_plaster", centre, along, (size * 0.75, 0.28), cap, STONE * 0.5, underside=True)


def _seen_by_laser(roof, footprint):
    """Chimneys (centre, half length, levels) among the cells that stick out of the slopes, the highest first."""
    scan = roof.scan
    slopes = np.full(scan.surface.shape, np.nan)
    for slope in roof.slopes:
        m = shapely.contains_xy(slope.outline, scan.x, scan.y)
        slopes[m] = altitude(slope.plane, scan.x[m], scan.y[m])
    inside = roof.cells & shapely.contains_xy(footprint.buffer(-0.4), scan.x, scan.y)
    height = np.nan_to_num(np.where(inside, scan.surface - slopes, 0))
    cells = height > 0.4
    if cells.mean() >= 0.12:  # the slopes do not explain this roof
        return []
    pieces, count = label(cells)
    chimneys = []
    for k in sorted(range(1, count + 1), key=lambda k: -height[pieces == k].max()):
        q = pieces == k
        size, h = q.sum(), height[q].max()
        if not 1 <= size <= 8 or not 0.6 < h < 3.2:
            continue
        w = height[q]
        centre = np.array([(scan.x[q] * w).sum(), (scan.y[q] * w).sum()]) / w.sum()
        top = scan.surface[q].max()
        chimneys.append((centre, np.clip(np.sqrt(size) * 0.2, 0.28, 0.55), (top - h - 0.7, top)))
    return chimneys[:MOST_CHIMNEYS]


def _middle(slope):
    return np.array(slope.outline.representative_point().coords[0])


def draw_chimneys(mesh, house, roof, colour, annex):
    axis = main_axis(house.footprint)
    along = np.array([np.cos(axis), np.sin(axis)])
    chimneys = _seen_by_laser(roof, house.footprint)
    if not chimneys and not annex and house.footprint.area > 60:  # every house has one
        largest = max(roof.slopes, key=lambda slope: slope.outline.area)
        centre = _middle(largest)
        z = altitude(largest.plane, *centre)
        chimneys = [(centre, 0.36, (z - 0.8, z + 1.1))]
    for centre, size, levels in chimneys:
        _chimney(mesh, centre, along, size, levels, colour, house.detailed)


def draw_roof_windows(mesh, slopes, rng):
    for outline, plane in slopes:
        slope = np.hypot(*plane[:2])
        if outline.area < 28 or not 0.2 < slope < 1.4 or rng.random() < 0.45:
            continue
        uphill = np.array(plane[:2]) / slope
        across = np.array([uphill[1], -uphill[0]])
        middle = np.array(outline.representative_point().coords[0])
        for _ in range(rng.integers(1, 4)):
            centre = middle + across * rng.uniform(-4, 4) + uphill * rng.uniform(-1, 1)
            corners = [
                centre + across * a + uphill * b for a, b in ((-0.42, -0.5), (0.42, -0.5), (0.42, 0.5), (-0.42, 0.5))
            ]
            if outline.buffer(-0.4).contains(shapely.Polygon(corners)):
                _roof_window(mesh, centre, corners, plane)


def _roof_window(mesh, centre, corners, plane):
    """Frame, then a pane slightly above it."""
    normal = np.r_[-np.array(plane[:2]), 1] / np.hypot(1, np.hypot(*plane[:2]))
    for height, material, colour, size in ((0.05, "v_plaster", WINDOW_FRAME, 1.15), (0.07, "v_glass", GLASS, 1.0)):
        places = [centre + (p - centre) * size for p in corners]
        raised = [np.r_[p, altitude(plane, *p)] + normal * height for p in places]
        mesh.quad(material, raised, [(0, 0), (1, 0), (1, 1), (0, 1)], colour)
