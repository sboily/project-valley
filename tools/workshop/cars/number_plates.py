"""Image from which the game puts together its French number plates (godot/src/car/number_plate.gd).

Cells of 64 x 128 pixels: the characters in black on white, the figures of the department in white on blue, the band of
the country and that of the department. It belongs to the program and not to the scenery: godot/images/.
"""

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from workshop.paths import GAME, SIGN_FONT

CELL = 64, 128
COLUMNS, ROWS = 16, 4
CHARACTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789- "
SMALL = "0123456789AB"  # departments, 2A and 2B included
COUNTRY, REGION = 60, 61  # cells of the two blue bands
OVERSAMPLING = 4
WHITE, BLACK, BLUE, YELLOW = (236, 237, 232), (16, 16, 18), (12, 48, 142), (250, 205, 20)
BOLDNESS = 700
CELL_WIDTH, PLATE_HEIGHT = 46.0, 110.0  # what a cell covers (mm)
CAPITAL = 76.0  # height of the characters (mm)
LETTER_WIDTH = 0.80  # the characters of a plate are narrower than those of the font


def _font(size):
    font = ImageFont.truetype(str(SIGN_FONT), size)
    font.set_variation_by_axes([BOLDNESS])
    return font


def _character(text, colour, ground, capital, width):
    """A cell with one character in its middle; capital: its height, as a share of that of the cell."""
    size = CELL[0] * OVERSAMPLING, CELL[1] * OVERSAMPLING
    cell = Image.new("RGB", size, ground)
    if text.strip():
        font = _font(int(size[1] * capital / 0.70))  # height of the capitals of this font: 70 % of its size
        glyph = Image.new("L", (size[1], size[1] * 2))
        ImageDraw.Draw(glyph).text((size[1] // 4, size[1] // 4), text, font=font, fill=255)
        glyph = glyph.crop(glyph.getbbox())
        stretch = size[0] / CELL_WIDTH * PLATE_HEIGHT / size[1] * width
        wide = min(int(glyph.width * stretch), int(size[0] * 0.92))
        glyph = glyph.resize((wide, glyph.height), Image.LANCZOS)
        place = (size[0] - glyph.width) // 2, (size[1] - glyph.height) // 2
        cell.paste(colour, place, glyph)
    return cell.resize(CELL, Image.LANCZOS)


def _country():
    """Circle of twelve stars above the letter F."""
    size = CELL[0] * OVERSAMPLING, CELL[1] * OVERSAMPLING
    cell = Image.new("RGB", size, BLUE)
    draw = ImageDraw.Draw(cell)
    squash = 110 / 44 * size[0] / size[1]  # the band is 44 mm wide and 110 high
    centre, radius = (size[0] / 2, size[1] * 0.29), size[1] * 0.125
    for k in range(12):
        angle = k * math.pi / 6
        x, y = centre[0] + math.sin(angle) * radius * squash, centre[1] - math.cos(angle) * radius
        points = []
        for n in range(10):
            reach = size[1] * (0.030 if n % 2 == 0 else 0.0125)
            points.append((x + math.sin(n * math.pi / 5) * reach * squash, y - math.cos(n * math.pi / 5) * reach))
        draw.polygon(points, fill=YELLOW)
    font = _font(int(size[1] * 0.42))
    draw.text((size[0] / 2, size[1] * 0.76), "F", font=font, fill=WHITE, anchor="mm")
    return cell.resize(CELL, Image.LANCZOS)


def _region():
    """Two peaks, above the place of the number of the department: no emblem of a real region."""
    size = CELL[0] * OVERSAMPLING, CELL[1] * OVERSAMPLING
    cell = Image.new("RGB", size, BLUE)
    draw = ImageDraw.Draw(cell)

    def peak(points, fill):
        draw.polygon([(x * size[0], y * size[1]) for x, y in points], fill=fill)

    peak(((0.12, 0.47), (0.42, 0.14), (0.72, 0.47)), WHITE)
    peak(((0.45, 0.47), (0.68, 0.25), (0.90, 0.47)), (170, 190, 225))
    peak(((0.30, 0.47), (0.42, 0.27), (0.56, 0.47)), BLUE)
    return cell.resize(CELL, Image.LANCZOS)


def draw_sheet():
    sheet = Image.new("RGB", (CELL[0] * COLUMNS, CELL[1] * ROWS), WHITE)
    cells = {n: _character(c, BLACK, WHITE, CAPITAL / PLATE_HEIGHT, LETTER_WIDTH) for n, c in enumerate(CHARACTERS)}
    for n, figure in enumerate(SMALL):
        cells[len(CHARACTERS) + n] = _character(figure, WHITE, BLUE, 0.78, 1.55)
    cells[COUNTRY], cells[REGION] = _country(), _region()
    cells[REGION + 1] = Image.new("RGB", CELL, (14, 14, 15))  # the holder
    for n, cell in cells.items():
        sheet.paste(cell, (n % COLUMNS * CELL[0], n // COLUMNS * CELL[1]))
    return sheet


def main():
    folder = GAME / "images"
    folder.mkdir(exist_ok=True)
    sheet = draw_sheet()
    sheet.save(folder / "number_plates.png", optimize=True)
    print(f"number plates: {np.prod(sheet.size) // 1000} thousand pixels")
