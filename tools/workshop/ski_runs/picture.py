"""Picture of the groomed snow: how far each place is from the edge of a run."""

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt

from workshop import godot_import
from workshop.download.ski_lifts import AREA
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.shapes.polygons import polygons_of

CELL = 4  # m
FINER = 2  # the outlines are drawn on a grid this many times finer
EDGE = 128  # value of the edge of a run; more inside
STEPS = 8  # per metre


def draw(file, zones):
    """Returns the frame of the picture: x and z of its corner in the game, width and height (m)."""
    width, height = (int(side / CELL) for side in (AREA.east - AREA.west, AREA.north - AREA.south))
    canvas = Image.new("1", (width * FINER, height * FINER))
    pen = ImageDraw.Draw(canvas)
    scale = FINER / CELL
    # from the largest one down: a hole in a run may hold another run
    for polygon in sorted(polygons_of(shapely.unary_union(zones)), key=lambda polygon: -polygon.area):
        for ring, inside in [(polygon.exterior, 1)] + [(hole, 0) for hole in polygon.interiors]:
            x, y = np.array(ring.coords)[:, :2].T
            pen.polygon(list(zip((x - AREA.west) * scale, (AREA.north - y) * scale, strict=True)), fill=inside)
    run = np.array(canvas)
    distance = (distance_transform_edt(run) - distance_transform_edt(~run)) / scale
    distance = distance.reshape(height, FINER, width, FINER).mean((1, 3))
    Image.fromarray(np.clip(EDGE + distance * STEPS, 0, 255).round().astype("u1")).save(file)
    godot_import.raw_texture(file)
    return [AREA.west - ORIGIN_EAST, ORIGIN_NORTH - AREA.north, width * CELL, height * CELL]
