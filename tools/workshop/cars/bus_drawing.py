"""Draws the sheet of a bus: both sides, the roof, the front and the rear (see traffic_drawing.py for the two images).

The livery only borrows its layout from the real buses: the name of the company is written in plain letters, and the
mountains are ours.
"""

import numpy as np
import shapely
from PIL import ImageFont

from workshop.cars.bus_shape import SHEET, views
from workshop.cars.canvas import (
    BLACK,
    CHROME,
    GLASS,
    GLASS_INSIDE,
    HEADLIGHT,
    HOLE,
    JOINT,
    LAMP_GLASS,
    ORANGE,
    OVERSAMPLING,
    PAINT,
    RED,
    RED_GLASS,
    REFLECTOR,
    REVERSING_LIGHT,
    SEAL,
    Canvas,
    Surface,
    polygon,
)
from workshop.paths import SIGN_FONT

COMPANY = "Resalp"
PALE, DARK, AMBER = (236, 238, 236), (29, 76, 99), (222, 96, 40)
# a ridge, as a line of the pen: shares of its width and height
RIDGE = ((0, 0), (0.16, 0.42), (0.22, 0.34), (0.4, 0.86), (0.47, 0.7), (0.56, 1.0), (0.7, 0.5), (0.77, 0.6), (1, 0))
FOLDS = (((0.56, 1.0), (0.52, 0.6), (0.6, 0.42), (0.5, 0.1)), ((0.4, 0.86), (0.36, 0.5), (0.3, 0.3), (0.34, 0.05)))


class BusDrawing:
    def __init__(self, bus):
        self.bus, self.views, self.canvas = bus, views(bus), Canvas(SHEET)
        self.panel = Surface(tuple(bytes.fromhex(bus.lower_panel)), roughness=70)
        self.on_dark = bus.stripe is None  # the lower half of the sides is dark: pale letters

    def draw(self):
        for view in (self.views.right, self.views.left):
            self._side(view, right=view is self.views.right)
        self._roof()
        self._front()
        self._rear()
        return self.canvas.finish()

    @staticmethod
    def _box(view, start, end, low, high):
        (x0, y0), (x1, y1) = view.at(start, low), view.at(end, high)
        return shapely.box(min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1))

    def _write(self, view, place, text, height, colour, weight=700, anchor="mm"):
        """height: of the capitals (m)."""
        font = ImageFont.truetype(str(SIGN_FONT), round(height / 0.70 * view.scale * OVERSAMPLING))
        font.set_variation_by_axes([weight])
        x, y = view.at(*place)
        self.canvas.write((x, y), text, font, colour, anchor)

    # ---------------------------------------------------------------- sides
    def _side(self, view, right):
        bus, fill = self.bus, self.canvas.fill
        low, high = bus.window_line
        end = bus.length
        fill(self._box(view, -0.1, end + 0.1, 0.25, 0.62), PAINT)
        fill(self._box(view, 0.32, end - 0.2, 0.62, low), self.panel)
        if bus.stripe:
            fill(self._box(view, 0.32, end - 0.2, low - 0.34, low - 0.12), self._plain(bus.stripe))
        glass = self._box(view, -0.1, end - 0.32, low, high)
        self.canvas.framed(glass.buffer(-6).buffer(6), GLASS, SEAL, 4)
        self._seats(view, glass)
        for x in bus.pillars:
            fill(self._box(view, x - 0.02, x + 0.02, low, high), SEAL._replace(relief=-3))
        for x in (*np.arange(1.95, end - 0.8, 1.5),):  # joints of the panels
            self.canvas.line([view.at(x, 0.34), view.at(x, low - 0.03)], JOINT._replace(paint=0), 1.4)
        self._names(view, right)
        if right:
            self._doors(view)
        for axle in bus.axles:
            x, y = view.at(axle, bus.wheel_radius)
            fill(shapely.Point(x, y).buffer((bus.wheel_radius + 0.10) * view.scale), BLACK)
        fill(self._box(view, 0.02, 0.2, 0.62, 0.8), LAMP_GLASS)
        for x in np.arange(1.5, end, 2.3):
            fill(self._box(view, x, x + 0.1, 0.52, 0.56), ORANGE)
        fill(self._box(view, end - 0.07, end + 0.1, 0.95, 1.6), RED_GLASS)

    @staticmethod
    def _plain(code):
        return Surface(tuple(bytes.fromhex(code)), roughness=70)

    def _seats(self, view, glass):
        """Rows of seats, seen through the windows."""
        low = self.bus.window_line[0]
        first, last = self.bus.seats
        for x in np.arange(first, last, 0.82):
            back = polygon(
                [view.at(x + a, z) for a, z in ((-0.1, low), (0.16, low), (0.12, low + 0.42), (-0.02, low + 0.46))]
            )
            self.canvas.fill(glass.intersection(back), GLASS_INSIDE)
        self.canvas.line([view.at(first - 0.4, low + 1.05), view.at(last, low + 1.05)], GLASS_INSIDE, 3)  # handrail
        wheel = view.at(0.75, low + 0.05)
        self.canvas.fill(glass.intersection(shapely.Point(wheel).buffer(0.2 * view.scale)), GLASS_INSIDE)

    def _doors(self, view):
        for start, end in self.bus.doors:
            low, high = 0.42, self.bus.window_line[1] - 0.06
            self.canvas.fill(self._box(view, start - 0.03, end + 0.03, low - 0.04, high + 0.04), SEAL)
            middle = (start + end) / 2
            for a, b in ((start + 0.03, middle - 0.015), (middle + 0.015, end - 0.03)):
                self.canvas.fill(
                    self._box(view, a + 0.03, b - 0.03, low + 0.05, high - 0.05).buffer(-3).buffer(3), GLASS
                )
            for x in (middle - 0.08, middle + 0.08):
                self.canvas.line([view.at(x, 1.0), view.at(x, 1.7)], CHROME, 3)

    def _names(self, view, right):
        """The name of the company between the wheels and near one end, and a drawing of mountains."""
        bus = self.bus
        middle = 0.62 + (bus.window_line[0] - 0.62) * (0.48 if self.on_dark else 0.32)
        colour = PALE if self.on_dark else DARK
        width, height = (1.15, 0.5) if right else (1.6, 0.56)
        # where the ridge starts and where the name does: the text always reads towards the right of the view
        ridge, name = (bus.doors[1][1] + 0.15, bus.doors[1][0] - 0.2) if right else (3.9, 5.9)
        for line, tint, pen in ((RIDGE, colour, 3.0), *((fold, AMBER, 2.4) for fold in FOLDS)):
            points = [(ridge + (1 - u if right else u) * width, middle + (v - 0.5) * height) for u, v in line]
            self.canvas.line([view.at(*point) for point in points], Surface(tint, roughness=70), pen)
        self._write(view, (name, middle), COMPANY, 0.30 if right else 0.34, colour, 700, "lm")
        self._write(view, (bus.length - 0.75 if right else 0.75, middle), COMPANY, 0.19, colour, 600, "lm")

    # ---------------------------------------------------------------- roof
    def _roof(self):
        view, bus = self.views.top, self.bus
        for x in np.arange(1.4, bus.length - 0.6, 1.3):
            self.canvas.line([view.at(x, -bus.half_width), view.at(x, bus.half_width)], JOINT, 2)
        for x in (1.0, bus.length - 1.6):
            hatch = self._box(view, x, x + 0.8, -0.4, 0.4)
            self.canvas.framed(hatch, PAINT._replace(relief=14), JOINT, 3)

    # ---------------------------------------------------------------- front and rear
    def _across(self, view, half_widths, low, high):
        """Area between two heights, from one offset to the other on both sides of the axis."""
        w = self.bus.half_width
        a, b = half_widths
        return self._box(view, w - b, w + b, low, high) if a == 0 else self._pair(view, a, b, low, high)

    def _pair(self, view, a, b, low, high):
        w = self.bus.half_width
        return shapely.union_all([self._box(view, w + a, w + b, low, high), self._box(view, w - b, w - a, low, high)])

    def _front(self):
        view, bus, canvas = self.views.front, self.bus, self.canvas
        w, (low, high) = bus.half_width, bus.windscreen
        roof = max(z for _, z in bus.outline)
        canvas.fill(self._across(view, (0, w + 0.1), high - 0.02, roof - 0.12), BLACK._replace(roughness=30))
        canvas.framed(self._across(view, (0, w + 0.1), low, high), GLASS, SEAL, 4)
        canvas.fill(self._across(view, (0, w * 0.92), low, low + 0.10), GLASS_INSIDE)
        canvas.fill(shapely.Point(view.at(w + 0.55, low + 0.12)).buffer(0.24 * view.scale), GLASS_INSIDE)
        for start in (0.1, 0.62):  # wipers
            canvas.line([view.at(w - start, low + 0.02), view.at(w - start + 0.75, low + 0.24)], BLACK, 4)
        canvas.fill(self._across(view, (0, w + 0.1), 0.78, low - 0.03), self.panel)
        if bus.stripe:
            canvas.fill(self._across(view, (0, w + 0.1), low - 0.2, low - 0.08), self._plain(bus.stripe))
        self._write(
            view, (w, (0.80 + low) / 2 - (0.06 if bus.stripe else 0)), COMPANY, 0.13, PALE if self.on_dark else DARK
        )
        canvas.fill(self._across(view, (0, w * 0.55), 0.34, 0.48), HOLE)
        lamps = self._pair(view, w * 0.62, w + 0.1, 0.60, 0.80).buffer(-4).buffer(4)
        canvas.framed(lamps, LAMP_GLASS, JOINT, 2)
        for side in (1, -1):
            for y, radius in ((0.72, 0.07), (0.86, 0.055)):
                centre = shapely.Point(view.at(w + side * w * y, 0.70))
                canvas.fill(centre.buffer(radius * 1.25 * view.scale), REFLECTOR)
                canvas.fill(centre.buffer(radius * view.scale), HEADLIGHT)
        canvas.fill(self._pair(view, w * 0.93, w + 0.1, 0.63, 0.77), ORANGE)

    def _rear(self):
        view, bus, canvas = self.views.rear, self.bus, self.canvas
        w, high = bus.half_width, bus.window_line[1]
        canvas.fill(self._across(view, (0, w + 0.1), 0.62, 1.22), self.panel)
        window = self._across(view, (0, w * 0.80), high - 0.95, high - 0.05).buffer(-10).buffer(10)
        canvas.framed(window, GLASS, SEAL, 4)
        for z in np.arange(0.72, 1.1, 0.07):
            canvas.line([view.at(w - 0.62, z), view.at(w + 0.62, z)], HOLE, 4)
        self._write(view, (w, (1.22 + high - 0.95) / 2), COMPANY, 0.17, (34, 52, 58))
        for low, top, surface in ((1.22, 1.62, RED), (1.02, 1.2, ORANGE), (0.86, 1.0, REVERSING_LIGHT)):
            canvas.framed(self._pair(view, w * 0.84, w * 0.985, low, top), surface, RED_GLASS, 2)
        canvas.fill(self._across(view, (0, w + 0.1), 0.25, 0.5), BLACK)
        canvas.framed(self._across(view, (0, 0.35), high + 0.02, high + 0.10), RED, RED_GLASS, 5)
