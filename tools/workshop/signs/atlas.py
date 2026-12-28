"""The sheet of the signs: a single image on which each sign is drawn once (signs.png)."""

import json
from typing import NamedTuple

import numpy as np
from PIL import Image, ImageDraw, ImageFont

RED = (196, 16, 34)
BLUE = (0, 74, 158)
YELLOW = (252, 199, 0)
GREEN = (0, 108, 66)
BLACK = (18, 18, 20)
WHITE = (246, 246, 242)

SCALE = 2  # the drawings are made twice as large, then reduced: smooth edges


class Cell(NamedTuple):
    """Where a sign is on the sheet (texture coordinates), and its size."""

    left: float
    bottom: float
    right: float
    top: float
    width: float  # m
    height: float  # m


class Canvas:
    """A drawing in progress; `draw` has the ordinary shapes, in pixels of the enlarged drawing."""

    def __init__(self, width, height, font):
        self.image = Image.new("RGBA", (width * SCALE, height * SCALE), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)
        self.width, self.height = self.image.size
        self.font = font

    def _font(self, size, weight):
        font = ImageFont.truetype(self.font, size)
        font.set_variation_by_axes([weight])
        return font

    def text(self, place, text, size, colour, weight=800, anchor="mm", width=None):
        """width: greatest length, for which the size is reduced if necessary."""
        font = self._font(size, weight)
        while width and self.draw.textlength(text, font=font) > width and size > 8:
            size -= 2
            font = self._font(size, weight)
        self.draw.text(place, text, font=font, fill=colour, anchor=anchor)

    def arrow(self, points, thickness, colour, head=2.6):
        """Rounded line that ends with a head, `head` times as large as the line."""
        points = [np.array(point, float) for point in points]
        self.draw.line([tuple(point) for point in points], fill=colour, width=int(thickness), joint="curve")
        forward = points[-1] - points[-2]
        forward /= np.hypot(*forward)
        across = np.array([-forward[1], forward[0]])
        tip, start = points[-1], points[0]
        to_side = across * thickness * head * 0.62
        corners = tip + forward * thickness * head * 0.8, tip + to_side, tip - to_side
        self.draw.polygon([tuple(corner) for corner in corners], fill=colour)
        self.draw.ellipse((*(start - thickness / 2), *(start + thickness / 2)), fill=colour)

    def panel(self, inset, radius, colour):
        """Rounded rectangle, `inset` pixels inside the drawing."""
        self.draw.rounded_rectangle((inset, inset, self.width - inset, self.height - inset), radius, fill=colour)


class SignAtlas:
    """Arranges the drawings in rows on a single image.

    The tiles know a sign by its place on the sheet: a sign that moved would change all of them, and players would have
    to download them again. So the places are kept in a file, and new signs go below those already there.
    """

    SIZE = 4096
    GAP = 6

    def __init__(self, font, places):
        """places: file with the place of each sign, name -> x, y, width, height (pixels)."""
        self.font = str(font)
        self.image = Image.new("RGBA", (self.SIZE, self.SIZE), (128, 130, 132, 0))
        self.file = places
        self.places = json.loads(places.read_text()) if places.exists() else {}
        self.x = 4
        self.y = max((y + height + self.GAP for _, y, _, height in self.places.values()), default=4)
        self.row_height = 0
        self.cells = {}  # name of the sign -> Cell

    def canvas(self, width, height):
        """A new drawing that will take width x height pixels on the sheet."""
        return Canvas(width, height, self.font)

    def add(self, name, canvas, width, height):
        """Puts a finished drawing on the sheet; width, height: of the real sign (m)."""
        size = canvas.width // SCALE, canvas.height // SCALE
        image = _without_fringe(canvas.image.resize(size, Image.LANCZOS))
        if self.places.get(name, [0, 0, 0, 0])[2:] != [*size]:
            self.places[name] = [*self._free_place(*size), *size]
        x, y = self.places[name][:2]
        self.image.paste(image, (x, y))
        self.cells[name] = Cell(
            x / self.SIZE,
            1 - (y + size[1]) / self.SIZE,
            (x + size[0]) / self.SIZE,
            1 - y / self.SIZE,
            width,
            height,
        )

    def _free_place(self, width, height):
        if self.x + width + self.GAP > self.SIZE:
            self.x, self.y, self.row_height = 4, self.y + self.row_height + self.GAP, 0
        if self.y + height >= self.SIZE:
            raise ValueError("the sheet of signs is full")
        place = self.x, self.y
        self.x += width + self.GAP
        self.row_height = max(self.row_height, height)
        return place

    def save(self, image):
        self.image.save(image)
        lines = (f"{json.dumps(name, ensure_ascii=False)}: {json.dumps(place)}" for name, place in self.places.items())
        self.file.write_text("{\n" + ",\n".join(lines) + "\n}\n")


def _without_fringe(image):
    """The mean colour spills under the transparent edges: no dark fringe from a distance."""
    pixels = np.asarray(image)
    weights = pixels[..., 3].ravel().astype(float) + 1
    mean = np.average(pixels[..., :3].reshape(-1, 3), axis=0, weights=weights)
    backdrop = Image.new("RGBA", image.size, (*(int(v) for v in mean), 0))
    backdrop.paste(image, (0, 0), image)
    backdrop.putalpha(image.getchannel("A"))
    return backdrop
