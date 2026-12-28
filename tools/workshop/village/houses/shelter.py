"""Open shelter: posts, wall plates, back partition and bench, under a roof drawn elsewhere."""

import numpy as np

from workshop.village.drawing.panel import Panel
from workshop.village.houses.roof_cover import THICKNESS
from workshop.village.houses.roof_planes import altitude

BACK = 2  # side of the partition


def draw_frame(mesh, footprint, slopes, ground, wood):
    corners = np.array(footprint.minimum_rotated_rectangle.exterior.coords)[:4]
    centre = corners.mean(0)
    posts = [centre + (corner - centre) * 0.93 for corner in corners]

    def under_roof(place):
        return min(altitude(slope.plane, *place) for slope in slopes) - THICKNESS

    for i in range(4):
        start, end = posts[i], posts[(i + 1) % 4]
        side = Panel(mesh, start, end, float(ground(start[:1], start[1:])[0]))
        top = max(min(under_roof(start), under_roof(end)) - side.base, 2.0)
        length = side.length
        side.box("v_wood", (-0.09, 0.09), (-0.4, top + 0.1), (-0.09, 0.09), wood, True, "flrk")
        side.box("v_wood", (0, length), (top - 0.22, top), (-0.07, 0.07), wood, sides="fkb")
        if i == BACK:
            side.box("v_wood", (0.1, length - 0.1), (0.1, top - 0.3), (-0.05, 0), wood * 1.3, sides="fkt")
            side.box("v_wood", (0.3, length - 0.3), (0.42, 0.5), (-0.5, -0.05), wood * 1.4, sides="fktb")
