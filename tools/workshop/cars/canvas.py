"""What the cars of the sheet are drawn with: surfaces, and three images drawn together."""

from typing import NamedTuple

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from workshop.cars.sheet import CELL, SWATCH, SWATCHES

OVERSAMPLING = 2
RELIEF_STEPS = 4  # per millimetre, around 128
SOFT_EDGE = 1.6  # blur of the relief: how round the edges look (pixels of the finished cell)


class Surface(NamedTuple):
    colour: tuple  # red, green, blue
    paint: int = 0  # share of the paint of the car that shows through (255: only the paint)
    roughness: int = 120
    metal: int = 0
    relief: float = 0.0  # height above the bodywork (mm)
    lamp: bool = False  # lights up, in its own colour


GLASS = Surface((9, 12, 14), roughness=14, relief=-5)
GLASS_INSIDE = Surface((22, 24, 26), roughness=14, relief=-5)  # seats and steering wheel seen through it
BLACK = Surface((17, 17, 18), roughness=165, relief=2)
SEAL = Surface((12, 12, 13), roughness=120, relief=-2)
HOLE = Surface((7, 7, 8), roughness=200, relief=-24)
JOINT = Surface((30, 30, 32), paint=200, roughness=170, relief=-7)
LAMP_GLASS = Surface((34, 37, 40), roughness=14, relief=1)
REFLECTOR = Surface((176, 182, 188), roughness=40, metal=230, relief=-3)
HEADLIGHT = Surface((236, 240, 244), roughness=22, lamp=True)
RED_GLASS = Surface((72, 5, 6), roughness=20, relief=3)
RED = Surface((140, 6, 8), roughness=24, relief=3, lamp=True)
ORANGE = Surface((200, 88, 10), roughness=36, relief=2, lamp=True)
REVERSING_LIGHT = Surface((190, 190, 194), roughness=30, metal=60, relief=2)
CHROME = Surface((176, 178, 181), roughness=40, metal=230, relief=4)
GREY = Surface((56, 57, 59), roughness=110, metal=60, relief=-2)
PALE_STRIPE = Surface((120, 128, 135), roughness=90)
HANDLE = Surface((225, 225, 225), paint=255, roughness=70, relief=12)
RECESS = Surface((120, 120, 122), paint=255, roughness=80, relief=-8)
SOLAR_PANEL = Surface((14, 18, 34), roughness=40, metal=30, relief=10)
PAINT = Surface((255, 255, 255), paint=255, roughness=62)
WHITE_PANEL = Surface((214, 214, 210), roughness=95)
PANEL_RIB = Surface((196, 196, 193), roughness=95, relief=-5)
ALUMINIUM = Surface((150, 152, 155), roughness=95, metal=150, relief=8)
PLATE = Surface((226, 226, 220), roughness=95, relief=5)
PLATE_BAND = Surface((20, 50, 150), roughness=95, relief=5)
UNDERSIDE = Surface((9, 9, 9), roughness=220)

PLAIN = {
    "dark": UNDERSIDE,
    "black": BLACK,
    "chrome": CHROME,
    "grey": GREY,
    "glass": GLASS,
    "red": RED,
    "paint": PAINT,
}  # colours of the SWATCHES


class Canvas:
    """The images of a cell; coordinates in pixels of the finished cell. What is drawn last covers the rest."""

    def __init__(self, side=CELL):
        self.side = side
        size = side * OVERSAMPLING, side * OVERSAMPLING
        self._images = {
            "colour": Image.new("RGB", size, PAINT.colour),
            "paint": Image.new("L", size, PAINT.paint),
            "finish": Image.new("RGB", size, self._finish(PAINT)),
            "lamp": Image.new("L", size, 0),
        }
        self._draws = {name: ImageDraw.Draw(image) for name, image in self._images.items()}

    @staticmethod
    def _finish(surface):
        return surface.roughness, surface.metal, int(np.clip(128 + surface.relief * RELIEF_STEPS, 0, 255))

    def _fills(self, surface):
        fills = surface.colour, surface.paint, self._finish(surface), 255 * surface.lamp
        return zip(self._draws.values(), fills, strict=True)

    def fill(self, shape, surface):
        for part in getattr(shape, "geoms", [shape]):
            if part.geom_type == "Polygon" and not part.is_empty:
                outline = [(x * OVERSAMPLING, y * OVERSAMPLING) for x, y in part.exterior.coords]
                for draw, fill in self._fills(surface):
                    draw.polygon(outline, fill=fill)

    def line(self, points, surface, width):
        points = [(x * OVERSAMPLING, y * OVERSAMPLING) for x, y in points]
        width = max(1, int(width * OVERSAMPLING))
        for draw, fill in self._fills(surface):
            draw.line(points, fill=fill, width=width, joint="curve")

    def outline(self, shape, surface, width):
        """Line around a shape, half inside and half outside."""
        self.line(shape.exterior.coords, surface, width)

    def framed(self, shape, surface, frame, width):
        """A shape with a border of another surface around it."""
        self.fill(shape.buffer(width), frame)
        self.fill(shape, surface)

    def text(self, place, text, size):
        font = ImageFont.load_default(size=int(size * OVERSAMPLING))
        place = tuple(v * OVERSAMPLING for v in place)
        self._draws["colour"].text(place, text, font=font, fill=(20, 20, 22), anchor="mm")

    def write(self, place, text, font, colour, anchor="mm"):
        """font: at the size of the drawing in progress, OVERSAMPLING times larger than the finished one."""
        place = tuple(v * OVERSAMPLING for v in place)
        self._draws["colour"].text(place, text, font=font, fill=colour, anchor=anchor)
        self._draws["paint"].text(place, text, font=font, fill=0, anchor=anchor)

    def finish(self):
        """Colour with the share of paint, then roughness, metal, relief and what does not light up."""
        for rank, name in enumerate(SWATCHES):
            right = self.side - rank * SWATCH
            self.fill(shapely.box(right - SWATCH, self.side - SWATCH, right, self.side), PLAIN[name])
        size = self.side, self.side
        images = {name: image.resize(size, Image.BOX) for name, image in self._images.items()}
        colour, finish = images["colour"], images["finish"]
        colour.putalpha(images["paint"])  # after the reduction: the colours stay under a transparency of zero
        roughness, metal, relief = finish.split()
        relief = relief.filter(ImageFilter.GaussianBlur(SOFT_EDGE))
        unlit = images["lamp"].point(lambda v: 255 - v * 3 // 4)  # never zero, for the same reason
        return colour, Image.merge("RGBA", (roughness, metal, relief, unlit))


def polygon(points):
    return shapely.Polygon(points).buffer(0)


def rounded(shape, radius):
    """Its corners, inner and outer, become arcs."""
    return shape.buffer(-radius).buffer(2 * radius).buffer(-radius)


def stretched_disc(centre, radius, wide=1.0):
    return shapely.affinity.scale(shapely.Point(centre).buffer(radius), wide, 1.0)
