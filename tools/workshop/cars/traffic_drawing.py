"""Draws the sheet of the parked cars and of the traffic: four views of each model of traffic_cars.py, a wheel, wood.

Two images: the colour, whose transparency says how much of the paint of each car shows through (255: only the
paint), and the properties (red: roughness, green: metal).
"""

from typing import NamedTuple

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFont

from workshop.cars.traffic_cars import CELL, COLUMNS, MODELS, ROWS, main_lines, views

OVERSAMPLING = 2
DARK_CORNER = 14  # pixels: colour of the underside
SHEET_SIZE = (CELL * COLUMNS, CELL * ROWS)
BOTH_SIDES = (1, -1)


class Surface(NamedTuple):
    colour: tuple  # red, green, blue, share of the paint of the car
    properties: tuple


GLASS = Surface((11, 14, 16, 0), (16, 0, 0))
BLACK = Surface((16, 16, 17, 0), (170, 0, 0))
JOINT = Surface((40, 40, 42, 255), (150, 0, 0))
HEADLIGHT = Surface((205, 212, 218, 0), (26, 90, 0))
BULB = Surface((245, 248, 250, 0), (20, 40, 0))
RED = Surface((120, 6, 8, 0), (34, 0, 0))
ORANGE = Surface((190, 84, 10, 0), (40, 0, 0))
REVERSING_LIGHT = Surface((200, 200, 205, 0), (30, 40, 0))
CHROME = Surface((170, 172, 175, 0), (46, 220, 0))
GREY = Surface((52, 53, 55, 0), (120, 40, 0))
PALE_STRIPE = Surface((120, 128, 135, 0), (90, 0, 0))
HANDLE = Surface((90, 90, 92, 200), (70, 60, 0))
CREASE = Surface((205, 205, 205, 255), (62, 0, 0))
ROOF_JOINT = Surface((60, 60, 62, 255), (120, 0, 0))
SOLAR_PANEL = Surface((14, 18, 34, 0), (40, 30, 0))
PAINT = Surface((255, 255, 255, 255), (62, 0, 0))
PLATE = Surface((232, 232, 226, 0), (110, 0, 0))
PLATE_BAND = Surface((20, 50, 150, 0), (110, 0, 0))


class Canvas:
    """The two images of a cell, drawn together; coordinates in pixels of the finished cell."""

    def __init__(self):
        size = CELL * OVERSAMPLING, CELL * OVERSAMPLING
        self.colour = Image.new("RGBA", size, PAINT.colour)
        self.properties = Image.new("RGB", size, PAINT.properties)
        self._draw_colour = ImageDraw.Draw(self.colour)
        self._draw_properties = ImageDraw.Draw(self.properties)

    def fill(self, shape, surface):
        for part in getattr(shape, "geoms", [shape]):
            if part.geom_type == "Polygon" and not part.is_empty:
                outline = [(x * OVERSAMPLING, y * OVERSAMPLING) for x, y in part.exterior.coords]
                self._draw_colour.polygon(outline, fill=surface.colour)
                self._draw_properties.polygon(outline, fill=surface.properties)

    def line(self, points, surface, width):
        points = [(x * OVERSAMPLING, y * OVERSAMPLING) for x, y in points]
        width = max(1, int(width * OVERSAMPLING))
        self._draw_colour.line(points, fill=surface.colour, width=width, joint="curve")
        self._draw_properties.line(points, fill=surface.properties, width=width, joint="curve")

    def text(self, place, text, size):
        font = ImageFont.load_default(size=int(size * OVERSAMPLING))
        place = tuple(v * OVERSAMPLING for v in place)
        self._draw_colour.text(place, text, font=font, fill=(20, 20, 22, 0), anchor="mm")

    def finish(self):
        """The two images at their final size."""
        corner = ((CELL - DARK_CORNER) * OVERSAMPLING,) * 2 + (CELL * OVERSAMPLING,) * 2
        self._draw_colour.rectangle(corner, fill=(9, 9, 9, 0))
        self._draw_properties.rectangle(corner, fill=(220, 0, 0))
        size = CELL, CELL
        colour = self.colour.convert("RGB").resize(size, Image.BOX)  # apart: it stays under a transparency of zero
        colour.putalpha(self.colour.getchannel("A").resize(size, Image.BOX))
        return colour, self.properties.resize(size, Image.BOX)


def polygon(points):
    return shapely.Polygon(points).buffer(0)


def rounded(shape, radius):
    return shape.buffer(-radius).buffer(radius)


class CarDrawing:
    """The four views of one model. What is drawn last covers what was drawn before."""

    def __init__(self, car):
        self.car = car
        self.canvas = Canvas()
        self.views = views(car)
        self.lines = main_lines(car, np.arange(0, car.length + 0.001, 0.01))

    def _at(self, s, values):
        """Value of one of the main lines at the point s."""
        return float(np.interp(s, self.lines.s, values))

    def draw(self):
        self.draw_side()
        self.draw_top()
        self.draw_front()
        self.draw_rear()
        return self.canvas.finish()

    # ---------------------------------------------------------------- side
    def draw_side(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        s, sill = self.lines.s, self.lines.sill
        canvas.fill(self._between(s, sill * 0 - 0.05, sill + (0.24 if car.raised else 0.15)), BLACK)
        arch = car.wheel_radius + (0.10 if car.raised else 0.065)
        for axle in car.axles:
            wheel = shapely.Point(at(axle, car.wheel_radius))
            canvas.fill(wheel.buffer(arch * self.views.side.scale), BLACK)
        self._side_windows()
        if car.camper:
            self._camper_side()
        self._doors()
        rear = car.length - 0.5
        belt = [self._at(x, self.lines.belt) for x in (0.9, 1.4, rear)]
        canvas.line([at(0.55, belt[0] - 0.10), at(1.4, belt[1] - 0.13), at(rear, belt[2] - 0.15)], CREASE, 2.5)
        self._side_lamps()

    def _between(self, s, bottom, top):
        """Area of the side view between two lines."""
        at = self.views.side.upright
        low = [at(*p) for p in zip(s, bottom, strict=True)]
        high = [at(*p) for p in zip(s, top, strict=True)]
        return polygon(low + high[::-1])

    def _side_windows(self):
        view, s = self.views.side, self.lines.s
        start, end = self.car.side_windows
        bottom, top = self.lines.belt + 0.035, self.lines.roof - 0.085
        glazed = (s >= start) & (s <= end) & (top - bottom > 0.01)
        if not glazed.any():
            return
        window = rounded(self._between(s[glazed], bottom[glazed], top[glazed]), 5)
        self.canvas.fill(window.buffer(2.5), BLACK)
        self.canvas.fill(window, GLASS)
        for x in self.car.pillars:
            left, right = view.upright(x - 0.035, 0)[0], view.upright(x + 0.035, 0)[0]
            pillar = shapely.box(left, view.y, right, view.y + view.height)
            self.canvas.fill(window.intersection(pillar), BLACK)

    def _camper_side(self):
        """Windows, decorative stripes, technical flap."""
        canvas, at = self.canvas, self.views.side.upright
        for start, end in ((2.45, 3.35), (3.95, 5.15)):
            window = shapely.box(*at(start, 2.0), *at(end, 1.45)).buffer(4)
            canvas.fill(window, BLACK)
            canvas.fill(window.buffer(-4), GLASS)
        for z, surface, width in ((1.16, GREY, 7), (1.09, PALE_STRIPE, 3)):
            canvas.line([at(1.2, z - 0.02), at(3.0, z), at(5.7, z + 0.07)], surface, width)
        flap = shapely.box(*at(3.75, 1.0), *at(4.15, 0.62))
        canvas.fill(flap.buffer(1).difference(flap.buffer(-1)), JOINT)

    def _doors(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        bottom = float(np.median(self.lines.sill)) + 0.13
        first, second, last = car.doors
        for x in car.doors:
            belt = self._at(x, self.lines.belt)
            joint = [
                at(x + 0.05 * (x == first), belt + (0.0 if x == first else 0.02)),
                at(x, belt - 0.12),
                at(x + 0.03 * (x == last and not car.camper), bottom + 0.12),
                at(x + 0.05, bottom),
            ]
            canvas.line(joint, JOINT, 1.7)
        canvas.line([at(first + 0.05, bottom), at(last + 0.03, bottom)], JOINT, 1.6)
        for x in (second - 0.22, second + 0.12) if car.camper else (second - 0.22, last - 0.24):
            belt = self._at(x, self.lines.belt)
            handle = shapely.box(*at(x, belt - 0.085), *at(x + 0.17, belt - 0.125))
            canvas.fill(handle.buffer(1.2), HANDLE)

    def _side_lamps(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        z = self._at(0.3, self.lines.belt)
        headlight = [
            at(0.02, z - 0.16),
            at(0.10, z - 0.03),
            at(0.52, z + 0.035),
            at(0.40, z - 0.10),
            at(0.12, z - 0.17),
        ]
        canvas.fill(rounded(polygon(headlight), 1.5), HEADLIGHT)
        end, z_rear = car.length, self._rear_light_height()
        if car.rear_doors:
            rear_light = [at(end, 1.35), at(end - 0.11, 1.35), at(end - 0.11, 0.80), at(end, 0.80)]
        else:
            rear_light = [
                at(end, z_rear - 0.02),
                at(end - 0.12, z_rear + 0.02),
                at(end - 0.42, z_rear - 0.02),
                at(end - 0.30, z_rear - 0.14),
                at(end, z_rear - 0.17),
            ]
        canvas.fill(rounded(polygon(rear_light), 1.5), RED)
        canvas.fill(shapely.box(*at(0.62, z - 0.06), *at(0.70, z - 0.10)), ORANGE)

    def _rear_light_height(self):
        return self._at(self.car.length - 0.2, self.lines.belt)

    # ---------------------------------------------------------------- top
    def draw_top(self):
        """Half view: the other side is the same."""
        car, canvas, at = self.car, self.canvas, self.views.top.flat
        self._window_from_above(car.windscreen, 0.05)
        self._window_from_above(car.rear_window, 0.06)
        width = car.half_width
        base = car.windscreen[0]
        roof_start, roof_end = car.windscreen[1], car.rear_window[0]
        edge = self._at(base, self.lines.roof_half_width) - 0.02
        canvas.fill(shapely.box(*at(base - 0.07, 0), *at(base + 0.01, edge)), BLACK)  # wipers
        bonnet = [at(0.16, 0), at(0.17, width * 0.60), at(0.30, width * 0.74), at(base - 0.02, width * 0.86)]
        canvas.line(bonnet, JOINT, 1.7)
        canvas.line([at(roof_start + 0.05, width * 0.60), at(roof_end - 0.1, width * 0.60)], ROOF_JOINT, 2.2)
        if car.roof_bars:
            bar = [at(roof_start + 0.25, width * 0.68), at(roof_end - 0.25, width * 0.68)]
            canvas.line(bar, CHROME if car.roof_bars == "chrome" else BLACK, 5)
        if car.camper:
            for start, end, surface in ((2.5, 3.2, GLASS), (4.7, 5.3, GLASS), (3.4, 4.5, SOLAR_PANEL)):
                canvas.fill(shapely.box(*at(start, 0), *at(end, 0.32)).buffer(2), GREY)
                canvas.fill(shapely.box(*at(start + 0.06, 0), *at(end - 0.06, 0.26)), surface)

    def _window_from_above(self, window, setback):
        at, lines = self.views.top.flat, self.lines
        start, end = window
        inside = (lines.s >= start) & (lines.s <= end)
        edge = lines.roof_half_width + (lines.half_width * 0.955 - lines.roof_half_width) * 0.15
        side = [at(x, y - setback) for x, y in zip(lines.s[inside], edge[inside], strict=True)]
        glass = polygon([at(start, 0), *side, at(end, 0)]).buffer(-1).buffer(1)
        self.canvas.fill(glass.buffer(3), BLACK)
        self.canvas.fill(glass, GLASS)

    # ---------------------------------------------------------------- front
    def draw_front(self):
        car, canvas, at = self.car, self.canvas, self.views.front.upright
        scale, width = self.views.front.scale, car.half_width
        bottom, top = (self._at(s, self.lines.roof) for s in car.windscreen)
        self._pane(at, car.windscreen, (0.04, 0.06), (bottom, top - 0.01), 4)
        bumper = car.underside + 0.10
        canvas.fill(self._strip(at, (width, width), (0, bumper + 0.06)), BLACK)
        canvas.fill(rounded(self._strip(at, (width * 0.50, width * 0.58), (bumper + 0.08, bumper + 0.19)), 2), BLACK)
        nose, bonnet = self._at(0.0, self.lines.roof), self._at(0.12, self.lines.roof)
        middle = (nose + bonnet) / 2
        canvas.fill(rounded(self._strip(at, (width * 0.42, width * 0.50), (nose - 0.08, bonnet - 0.03)), 3), BLACK)
        for z in np.arange(nose - 0.06, bonnet - 0.03, 0.032):  # grille
            canvas.line([at(-width * 0.45, z), at(width * 0.45, z)], GREY, 1.4)
        canvas.line([at(-width * 0.5, bonnet - 0.025), at(width * 0.5, bonnet - 0.025)], CHROME, 2.2)
        canvas.fill(shapely.Point(at(0, middle - 0.03)).buffer(0.055 * scale), CHROME)
        for side in BOTH_SIDES:
            headlight = [
                at(side * width * 0.54, bonnet - 0.04),
                at(side * width * 0.92, bonnet + 0.035),
                at(side * width * 0.97, bonnet - 0.06),
                at(side * width * 0.60, nose - 0.05),
            ]
            canvas.fill(rounded(polygon(headlight), 1.5), HEADLIGHT)
            canvas.fill(shapely.Point(at(side * width * 0.72, middle)).buffer(0.045 * scale), BULB)
            canvas.fill(shapely.Point(at(side * width * 0.70, bumper + 0.13)).buffer(0.045 * scale), HEADLIGHT)
        self._plate(self.views.front, bumper + 0.20)

    def _strip(self, at, half_widths, heights):
        """Symmetrical area between two heights, each with its half width."""
        (first, second), (low, high) = half_widths, heights
        return polygon([at(-first, low), at(first, low), at(second, high), at(-second, high)])

    def _pane(self, at, window, margins, heights, radius):
        """Windscreen or rear window, given by its two ends along the car."""
        half_widths = [
            self._at(s, self.lines.roof_half_width) - margin for s, margin in zip(window, margins, strict=True)
        ]
        glass = rounded(self._strip(at, half_widths, heights), radius)
        self.canvas.fill(glass.buffer(2.5), BLACK)
        self.canvas.fill(glass, GLASS)

    def _plate(self, view, z):
        at = view.upright
        high, low = z + 0.055, z - 0.055
        self.canvas.fill(shapely.box(*at(-0.26, high), *at(0.26, low)), PLATE)
        self.canvas.fill(shapely.box(*at(-0.26, high), *at(-0.225, low)), PLATE_BAND)
        self.canvas.fill(shapely.box(*at(0.225, high), *at(0.26, low)), PLATE_BAND)
        self.canvas.text(at(0, z), self.car.plate, 0.085 * view.scale)

    # ---------------------------------------------------------------- rear
    def draw_rear(self):
        car, canvas, at = self.car, self.canvas, self.views.rear.upright
        width = car.half_width
        top, bottom = (self._at(s, self.lines.roof) for s in car.rear_window)
        if car.rear_doors:
            top, bottom = top - 0.10, top - (0.75 if car.camper else 0.55)
        else:
            top, bottom = top - 0.02, bottom + 0.02
        self._pane(at, car.rear_window, (0.09, 0.08), (top, bottom), 5)
        if car.rear_doors:
            canvas.line([at(0, top + 0.08), at(0, 0.55)], JOINT, 2.0)
            canvas.fill(shapely.box(*at(-0.035, top + 0.03), *at(0.035, bottom - 0.03)), PAINT)
        for side in BOTH_SIDES:
            if car.rear_doors:
                self._tall_rear_light(side)
            else:
                self._rear_light(side)
        bumper = car.underside + 0.13
        canvas.fill(self._strip(at, (width, width), (0, bumper + 0.13)), BLACK)
        canvas.line([at(-width, bumper + 0.28), at(width, bumper + 0.28)], JOINT, 1.8)
        self._plate(self.views.rear, bumper + (0.33 if car.rear_doors else 0.40))
        for side in BOTH_SIDES:  # reflectors
            inner, outer = side * width * 0.62, side * width * 0.86
            high, low = bumper + 0.09, bumper + 0.055
            canvas.fill(polygon([at(inner, high), at(outer, high), at(outer, low), at(inner, low)]), RED)

    def _tall_rear_light(self, side):
        at, width = self.views.rear.upright, self.car.half_width
        inner, outer = side * (width - 0.10), side * width
        for high, low, surface in ((1.35, 0.80, RED), (1.13, 1.03, ORANGE)):
            self.canvas.fill(polygon([at(inner, high), at(outer, high), at(outer, low), at(inner, low)]), surface)

    def _rear_light(self, side):
        at, width, z = self.views.rear.upright, self.car.half_width, self._rear_light_height()
        glass = [
            at(side * width * 0.50, z - 0.05),
            at(side * width * 1.0, z),
            at(side * width * 1.0, z - 0.17),
            at(side * width * 0.56, z - 0.14),
        ]
        self.canvas.fill(rounded(polygon(glass), 1.5), RED)
        reversing = [
            at(side * width * 0.60, z - 0.085),
            at(side * width * 0.72, z - 0.075),
            at(side * width * 0.72, z - 0.12),
            at(side * width * 0.60, z - 0.125),
        ]
        self.canvas.fill(polygon(reversing), REVERSING_LIGHT)


def draw_wheel_and_wood(wood):
    """Last cell: rim and tyre in the top left quarter, wood of the picnic tables in the top right one."""
    colour = Image.new("RGB", (CELL, CELL), (12, 12, 13))
    properties = Image.new("RGB", (CELL, CELL), (215, 0, 0))
    draws = ImageDraw.Draw(colour), ImageDraw.Draw(properties)
    c = 256  # centre of the wheel

    def disc(radius, *fills):
        for draw, fill in zip(draws, fills, strict=False):  # without a second one: the properties stay
            draw.ellipse((c - radius, c - radius, c + radius, c + radius), fill=fill)

    disc(250, (20, 20, 21))
    disc(176, (150, 152, 156), (70, 200, 0))
    disc(158, (17, 17, 18), (180, 0, 0))
    for angle in np.arange(5) * 2 * np.pi / 5 + 0.3:
        for spread in (-0.16, 0.16):
            near, far = angle + spread * 0.5, angle + spread
            spoke = [
                (c + np.cos(near) * 34, c + np.sin(near) * 34),
                (c + np.cos(far) * 166, c + np.sin(far) * 166),
            ]
            for draw, fill in zip(draws, ((158, 160, 164), (70, 200, 0)), strict=True):
                draw.line(spoke, fill=fill, width=24)
    disc(46, (140, 142, 146), (80, 200, 0))
    colour.paste(wood.resize((512, 512)).convert("RGB"), (512, 0))
    colour.putalpha(0)
    draws[1].rectangle((512, 0, 1024, 512), fill=(215, 0, 0))
    return colour, properties


def draw_sheets(wood):
    """The colour and the properties of all the models. wood: photo of planks."""
    sheets = Image.new("RGBA", SHEET_SIZE), Image.new("RGB", SHEET_SIZE)
    cells = [CarDrawing(car).draw() for car in MODELS.values()]
    cells.append(draw_wheel_and_wood(wood))
    for cell, images in enumerate(cells):
        for sheet, image in zip(sheets, images, strict=True):
            sheet.paste(image, (cell % COLUMNS * CELL, cell // COLUMNS * CELL))
    return sheets
