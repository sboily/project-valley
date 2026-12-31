"""Control image of a tile: how far each point of the ground is from the streets, the water and the paths.

It tells the shader of the ground what to paint (red: streets, green: water, blue: paths, from -5 to 5 m; alpha: towns),
and the planting where nothing grows.
"""

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter

from workshop.frame import IMAGE_MARGIN, IMAGE_SIDE, TILE, tile_corner
from workshop.shapes.polygons import polygons_of

SIDE = 512  # pixels of a control image
NOTHING_NEAR = -9.0  # distance written when a tile holds nothing of a kind (m)
REACH = 5  # largest distance that the image can hold (m)
AROUND = 15  # what is read beyond the edge of the images, for the thickness of the lines (m)


class Canvas:
    """Black and white image of a tile on which shapes are painted, in Lambert-93."""

    def __init__(self, tile, side):
        west, south = tile_corner(tile)
        self.west, self.north = west - IMAGE_MARGIN, south + TILE + IMAGE_MARGIN
        self.zone = image_zone(tile)
        self.scale = side / IMAGE_SIDE
        self.image = Image.new("1", (side, side))
        self.pen = ImageDraw.Draw(self.image)

    def _pixels(self, line):
        x, y = shapely.get_coordinates(line).T
        return list(zip(((x - self.west) * self.scale).tolist(), ((self.north - y) * self.scale).tolist(), strict=True))

    def fill(self, shape, holes=True):
        for polygon in polygons_of(shape):
            if not holes or not polygon.interiors:
                self.pen.polygon(self._pixels(polygon.exterior), fill=1)
                continue
            # painted apart: its holes must not erase what other shapes cover there
            apart = Image.new("1", self.image.size)
            pen = ImageDraw.Draw(apart)
            pen.polygon(self._pixels(polygon.exterior), fill=1)
            for hole in polygon.interiors:
                pen.polygon(self._pixels(hole), fill=0)
            self.image.paste(1, (0, 0), apart)

    def stroke(self, line, width):
        """Line with round ends; width: in metres."""
        pixels, width = self._pixels(line), width * self.scale
        self.pen.line(pixels, fill=1, width=max(1, round(width)), joint="curve")
        for x, y in (pixels[0], pixels[-1]):
            self.pen.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=1)

    def inside(self):
        """(side, side) true where something is painted."""
        return np.array(self.image)


class PaintedGround:
    """Images of SIDE pixels laid on a tile and its margin. Distances to an edge: positive inside (m)."""

    def __init__(self, tile, surroundings, outlines, building_tree):
        """outlines: buildings, with the tree that finds them."""
        self.streets = _distance_inside(tile, (surroundings.streets, True), (surroundings.car_parks, False))
        self.water = _distance_inside(tile, (surroundings.streams, True), (surroundings.lakes, True))
        self.paths = _distance_inside(tile, (surroundings.paths, True))
        self.hard = np.maximum(self.streets, _distance_inside(tile, (surroundings.hard, True)))
        canvas = Canvas(tile, SIDE)
        for n in building_tree.query(canvas.zone):
            canvas.fill(outlines[n], holes=False)
        self.built = canvas.inside()
        self.town = np.clip(gaussian_filter(self.built.astype(float), 9) * 5, 0, 1)

    def save(self, file):
        distances = [0.5 + distance / (2 * REACH) for distance in (self.streets, self.water, self.paths)]
        image = (np.clip(np.dstack([*distances, self.town]), 0, 1) * 255).astype("u1")
        Image.fromarray(image, "RGBA").save(file)


def image_zone(tile):
    """Square covered by the images of a tile, and a little more."""
    (west, south), margin = tile_corner(tile), IMAGE_MARGIN + AROUND
    return shapely.box(west - margin, south - margin, west + TILE + margin, south + TILE + margin)


def _distance_inside(tile, *layers):
    """Distance to the edge of what some layers cover; layers: (layer, whether its polygons have holes)."""
    canvas = Canvas(tile, 2 * SIDE)
    for layer, holes in layers:
        layer.paint(canvas, holes)
    inside = canvas.inside()
    if not inside.any():
        return np.full((SIDE, SIDE), NOTHING_NEAR)
    distance = (distance_transform_edt(inside) - distance_transform_edt(~inside)) * IMAGE_SIDE / (2 * SIDE)
    return gaussian_filter(distance, 1.2).reshape(SIDE, 2, SIDE, 2).mean((1, 3))
