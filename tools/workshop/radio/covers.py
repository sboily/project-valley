"""The tiles of the stations, drawn like record sleeves cut out of coloured paper: flat colours, one idea each, and the
style written large enough to be read while driving."""

import math

from PIL import Image, ImageDraw, ImageFont

from workshop.paths import SIGN_FONT

SIDE = 256  # pixels
OVERSAMPLING = 4
CORNER = 0.05  # radius of the rounded corners; this and all that follows are shares of the side
CREAM = (240, 231, 211)


class _Sleeve:
    """A square sheet, from (0, 0) at the top left to (1, 1)."""

    def __init__(self, ground):
        self.size = SIDE * OVERSAMPLING
        self.image = Image.new("RGB", (self.size, self.size), ground)
        self.pencil = ImageDraw.Draw(self.image)

    def shape(self, corners, colour):
        self.pencil.polygon([(x * self.size, y * self.size) for x, y in corners], fill=colour)

    def disc(self, x, y, radius, colour):
        box = [(x - radius) * self.size, (y - radius) * self.size, (x + radius) * self.size, (y + radius) * self.size]
        self.pencil.ellipse(box, fill=colour)

    def bar(self, left, top, right, bottom, colour):
        self.shape([(left, top), (right, top), (right, bottom), (left, bottom)], colour)

    def write(self, text, x, y, height, colour, weight=800):
        """From the left, on this baseline; height: that of the capitals."""
        font = ImageFont.truetype(str(SIGN_FONT), int(height / 0.70 * self.size))
        font.set_variation_by_axes([weight])
        self.pencil.text((x * self.size, y * self.size), text, font=font, fill=colour, anchor="ls")

    def finished(self):
        mask = Image.new("L", self.image.size)
        corner = [(0, 0), (self.size - 1, self.size - 1)]
        ImageDraw.Draw(mask).rounded_rectangle(corner, CORNER * self.size, fill=255)
        self.image.putalpha(mask)
        return self.image.resize((SIDE, SIDE), Image.LANCZOS)


def _jazz():
    """The range of Belledonne in front of a record that sets."""
    sheet = _Sleeve((21, 52, 92))
    for radius, colour in ((0.30, (229, 118, 42)), (0.105, CREAM), (0.028, (21, 52, 92))):
        sheet.disc(0.66, 0.34, radius, colour)
    sheet.shape(
        [(0, 0.62), (0.16, 0.44), (0.27, 0.53), (0.42, 0.36), (0.63, 0.60), (0.80, 0.47), (1, 0.64), (1, 1), (0, 1)],
        (92, 137, 170),
    )
    sheet.shape(
        [(0, 0.74), (0.20, 0.58), (0.38, 0.70), (0.58, 0.56), (0.80, 0.72), (1, 0.60), (1, 1), (0, 1)], (12, 30, 56)
    )
    sheet.write("jazz", 0.07, 0.90, 0.205, CREAM)
    return sheet


def _blues():
    """The strings of a guitar over its rosette, and the river underneath."""
    sheet = _Sleeve((233, 224, 201))
    for radius, colour in ((0.31, (38, 58, 110)), (0.255, (233, 224, 201)), (0.225, (24, 34, 66))):
        sheet.disc(0.5, 0.33, radius, colour)
    for k in range(6):
        x = 0.36 + 0.056 * k
        sheet.bar(x, 0, x + 0.010 - 0.001 * k, 0.7, (196, 122, 48))
    for y, colour in ((0.56, (74, 118, 168)), (0.63, (44, 80, 138)), (0.70, (24, 34, 66))):
        crest = [(k / 60, y + 0.022 * math.sin(k / 60 * 2 * math.pi * 2.5 + y * 40)) for k in range(61)]
        sheet.shape([*crest, (1, 1), (0, 1)], colour)
    sheet.write("blues", 0.065, 0.925, 0.185, CREAM)
    return sheet


def _rock():
    """The jagged ridge of the Écrins, struck by lightning."""
    sheet = _Sleeve((190, 30, 36))
    sheet.shape(
        [(0.60, 0), (0.80, 0), (0.66, 0.22), (0.78, 0.22), (0.47, 0.60), (0.57, 0.30), (0.45, 0.30)], (250, 205, 40)
    )
    ridge = [
        (0, 0.60),
        (0.09, 0.42),
        (0.14, 0.50),
        (0.24, 0.27),
        (0.31, 0.45),
        (0.36, 0.40),
        (0.46, 0.58),
        (0.56, 0.49),
    ]
    ridge += [(0.63, 0.56), (0.75, 0.37), (0.81, 0.49), (0.88, 0.43), (1, 0.62)]
    sheet.shape([*ridge, (1, 1), (0, 1)], (22, 20, 22))
    sheet.write("rock", 0.065, 0.915, 0.215, CREAM, 900)
    return sheet


def _techno():
    """Bars of light, as many as the beats of two bars, and the altitude that gives the station its name."""
    sheet = _Sleeve((17, 22, 24))
    heights = (0.20, 0.34, 0.27, 0.46, 0.24, 0.40, 0.31, 0.16)
    for k, height in enumerate(heights):
        left = 0.07 + 0.1095 * k
        for step in range(round(height / 0.052)):
            bottom = 0.60 - 0.052 * step
            sheet.bar(left, bottom - 0.036, left + 0.086, bottom, (206, 226, 58) if step < 6 else (240, 96, 60))
    sheet.write("techno", 0.065, 0.80, 0.140, CREAM)
    sheet.write("2058 m", 0.068, 0.925, 0.075, (206, 226, 58), 600)
    return sheet


COVERS = {"jazz": _jazz, "blues": _blues, "rock": _rock, "techno": _techno}


def draw_cover(key):
    return COVERS[key]().finished()
