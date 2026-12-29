"""Draws the sheet of the parked cars and of the traffic: four views of each model of traffic_cars.py, wheels, wood.

Two images: the colour, whose transparency says how much of the paint of each car shows through (255: only the
paint), and the finish (red: roughness, green: metal, blue: relief, transparency: 255 except for the lamps).
"""

import numpy as np
import shapely
import shapely.affinity
from PIL import Image

from workshop.cars.canvas import (
    ALUMINIUM,
    BLACK,
    CHROME,
    GLASS,
    GLASS_INSIDE,
    GREY,
    HANDLE,
    HEADLIGHT,
    HOLE,
    JOINT,
    LAMP_GLASS,
    ORANGE,
    PAINT,
    PALE_STRIPE,
    PANEL_RIB,
    RECESS,
    RED,
    RED_GLASS,
    SEAL,
    SOLAR_PANEL,
    WHITE_PANEL,
    Canvas,
    polygon,
    rounded,
    stretched_disc,
)
from workshop.cars.sheet import CELL, COLUMNS, ROWS
from workshop.cars.traffic_cars import MODELS
from workshop.cars.traffic_ends import draw_front, draw_rear, tall_lights
from workshop.cars.traffic_shape import main_lines, views
from workshop.cars.traffic_wheels import draw_wheels_and_wood

SHEET_SIZE = (CELL * COLUMNS, CELL * ROWS)
CAMPER_WINDOWS = {"van": ((2.45, 3.35), (3.95, 5.15)), "motorhome": ((2.75, 3.6), (4.75, 6.05))}


class CarDrawing:
    """The views of one model."""

    def __init__(self, name):
        self.name, self.car = name, MODELS[name]
        self.canvas = Canvas()
        self.views = views(self.car)
        self.lines = main_lines(self.car, np.arange(0, self.car.body_end + 0.001, 0.01))

    def at(self, s, values):
        """Value of one of the main lines at the point s."""
        return float(np.interp(s, self.lines.s, values))

    def rear_light_height(self):
        return self.at(self.car.length - 0.2, self.lines.belt)

    def draw(self):
        self._draw_side()
        self._draw_top()
        draw_front(self)
        draw_rear(self)
        return self.canvas.finish()

    # ---------------------------------------------------------------- side
    def _draw_side(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        if car.box:
            self._box_side()
        s, sill = self.lines.s, self.lines.sill
        canvas.fill(self._between(s, sill * 0 - 0.05, sill + (0.24 if car.raised else 0.11)), BLACK)
        for axle in car.axles:
            wheel = shapely.Point(at(axle, car.wheel_radius))
            scale = self.views.side.scale
            if car.raised:
                canvas.fill(wheel.buffer((car.wheel_radius + 0.115) * scale), BLACK)
            else:
                canvas.fill(wheel.buffer((car.wheel_radius + 0.075) * scale), HANDLE._replace(relief=4))
            canvas.fill(wheel.buffer((car.wheel_radius + 0.05) * scale), HOLE)
        self._side_windows()
        if car.camper:
            self._camper_side()
        self._doors()
        if car.front != "lorry":
            self._bumper_joints()
        self._side_lamps()

    def _between(self, s, bottom, top):
        """Area of the side view between two lines."""
        at = self.views.side.upright
        low = [at(*p) for p in zip(s, bottom, strict=True)]
        high = [at(*p) for p in zip(s, top, strict=True)]
        return polygon(low + high[::-1])

    def _side_windows(self):
        car, view, s = self.car, self.views.side, self.lines.s
        start, end = car.side_windows
        bottom, top = self.lines.belt + 0.035, self.lines.roof - car.over_glass
        glazed = (s >= start) & (s <= end) & (top - bottom > 0.01)
        window = rounded(self._between(s[glazed], bottom[glazed], top[glazed]), 5)
        self.canvas.framed(window, GLASS, SEAL, 3)
        for x in self._seats(start, end):
            head = shapely.box(*view.upright(x - 0.12, 0), *view.upright(x + 0.12, 3))
            height = self.at(x, bottom) + min(0.24, 0.6 * (self.at(x, top) - self.at(x, bottom)))
            rest = stretched_disc(view.upright(x, height), 0.10 * view.scale, 0.8)
            back = polygon(
                [view.upright(x + a, z) for a, z in ((-0.13, 0), (0.17, 0), (0.09, height), (-0.05, height))]
            )
            self.canvas.fill(window.intersection(rest.union(back.intersection(head.buffer(20)))), GLASS_INSIDE)
        for x in car.pillars:
            left, right = view.upright(x - 0.035, 0)[0], view.upright(x + 0.035, 0)[0]
            pillar = shapely.box(left, view.y, right, view.y + view.height)
            self.canvas.fill(window.intersection(pillar), SEAL._replace(relief=-3))
        if car.front != "round" and not car.rear_doors and not car.box:  # a bright line under the windows
            belt = s[(s > start) & (s < end)]
            points = [view.upright(x, self.at(x, bottom) - 0.018) for x in belt[::10]]
            self.canvas.line(points, BLACK if car.raised else CHROME, 2.0)

    def _seats(self, start, end):
        """Where the seats are seen through the side windows."""
        if self.name == "bus":
            return np.arange(2.2, 8.0, 0.8)
        rows = [start + 0.95 if self.car.windscreen[1] - self.car.windscreen[0] > 0.5 else start + 0.75]
        while rows[-1] + 0.95 < end - 0.35:
            rows.append(rows[-1] + 0.95)
        return rows

    def _camper_side(self):
        """Windows, decorative stripes, technical flap."""
        canvas, at = self.canvas, self.views.side.upright
        end = self.car.length - 0.25
        for z, surface, width in ((1.16, GREY, 7), (1.09, PALE_STRIPE, 3)):
            canvas.line([at(1.2, z - 0.02), at(3.0, z), at(end, z + 0.07)], surface._replace(relief=0), width)
        for start, stop in CAMPER_WINDOWS[self.name]:
            window = shapely.box(*at(start, 2.0), *at(stop, 1.45)).buffer(3)
            canvas.framed(window, GLASS, BLACK, 3)
        flap = shapely.box(*at(3.75, 1.0), *at(4.15, 0.62))
        canvas.outline(flap, JOINT, 1.6)

    def _box_side(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        panel = polygon([at(*point) for point in car.box.outline])
        canvas.fill(panel.buffer(4), WHITE_PANEL)
        start, end = car.box.outline[0][0], car.length
        low, high = car.box.outline[0][1], car.tallest
        if car.camper:
            door = shapely.box(*at(3.75, 1.95), *at(4.4, 0.42))
            canvas.outline(rounded(door, 4), JOINT._replace(paint=0, colour=(90, 90, 92)), 1.8)
            return
        for x in np.arange(start + 0.42, end - 0.2, 0.42):
            canvas.line([at(x, low), at(x, high)], PANEL_RIB, 2.0)
        band = (start, low + 0.5), (start, low + 0.95), (end, high - 0.35), (end, high - 0.8)
        canvas.fill(polygon([at(*point) for point in band]), PAINT)
        for z in (low + 0.05, high - 0.05):
            canvas.line([at(start, z), at(end, z)], ALUMINIUM, 10)
        for x in (start + 0.04, end - 0.04):
            canvas.line([at(x, low), at(x, high)], ALUMINIUM, 9)
        for x in np.arange(start + 0.5, end, 1.1):  # side markers
            canvas.fill(shapely.box(*at(x, low + 0.075), *at(x + 0.10, low + 0.03)), ORANGE._replace(lamp=False))

    def _doors(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        bottom = float(np.median(self.lines.sill)) + (0.25 if car.raised else 0.13)
        first, *others = car.doors
        last = car.doors[-1]
        for x in car.doors:
            belt = self.at(x, self.lines.belt)
            joint = [
                at(x + 0.05 * (x == first), belt + (0.0 if x == first else 0.02)),
                at(x, belt - 0.12),
                at(x + 0.03 * (x == last and not car.camper), bottom + 0.12),
                at(x + 0.05, bottom),
            ]
            canvas.line(joint, JOINT, 1.8)
        canvas.line([at(first + 0.05, bottom), at(last + 0.03, bottom)], JOINT, 1.7)
        if self.name == "bus":
            self._bus_doors()
            return
        for x in [x - 0.24 for x in others]:
            belt = self.at(x, self.lines.belt)
            canvas.fill(stretched_disc(at(x + 0.085, belt - 0.11), 0.034 * self.views.side.scale, 2.6), RECESS)
            canvas.fill(shapely.box(*at(x, belt - 0.095), *at(x + 0.17, belt - 0.125)).buffer(1.0), HANDLE)
        if not car.box:
            flap = stretched_disc(at(car.axles[1] + 0.12, self.at(car.axles[1], self.lines.belt) - 0.13), 13)
            canvas.outline(flap, JOINT, 1.4)
        if car.rear_doors:  # rail of the sliding door
            z = self.at(last, self.lines.belt) - 0.06
            canvas.line([at(last, z), at(car.length - 0.35, z)], JOINT._replace(relief=-12), 3.0)

    def _bus_doors(self):
        """Glazed from top to bottom."""
        at = self.views.side.upright
        first, last = self.car.doors
        for start, end in ((first + 0.04, (first + last) / 2 - 0.02), ((first + last) / 2 + 0.02, last - 0.04)):
            self.canvas.framed(shapely.box(*at(start, 2.45), *at(end, 0.55)).buffer(-2), GLASS, SEAL, 3)

    def _bumper_joints(self):
        """Where the bumpers meet the wings."""
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        front, rear = car.axles[0] - car.wheel_radius - 0.06, car.axles[1] + car.wheel_radius + 0.07
        z = self.at(0.3, self.lines.belt)
        canvas.line([at(0.42, z - 0.12), at(front, z - 0.17), at(front, car.wheel_radius + 0.1)], JOINT, 1.4)
        if not car.box and not car.rear_doors:
            z = self.rear_light_height()
            points = (car.length - 0.36, z - 0.16), (rear, z - 0.24), (rear, car.wheel_radius + 0.1)
            canvas.line([at(*p) for p in points], JOINT, 1.4)

    def _side_lamps(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        z = self.at(0.3, self.lines.belt)
        if car.front == "lorry":
            canvas.fill(shapely.box(*at(0.0, 0.86), *at(0.16, 0.68)), LAMP_GLASS)
        elif car.front == "round":
            canvas.fill(shapely.box(*at(0.16, z - 0.07), *at(0.24, z - 0.12)), ORANGE)
        else:
            nose, bonnet = self.at(0.0, self.lines.roof), self.at(0.12, self.lines.roof)
            low = bonnet - 0.10 if car.front == "slim" else nose - 0.055  # the lamp goes on from the front view
            glass = (-0.02, low), (-0.02, bonnet + 0.02), (0.10, bonnet + 0.02), (0.52, z + 0.04), (0.38, z - 0.06)
            glass = rounded(polygon([at(*point) for point in (*glass, (0.14, low + 0.01))]), 1.5)
            canvas.framed(glass, LAMP_GLASS, JOINT, 1.2)
            canvas.line([at(0.02, bonnet - 0.045), at(0.12, bonnet - 0.025), at(0.42, z + 0.012)], HEADLIGHT, 2.6)
            canvas.fill(shapely.box(*at(0.62, z - 0.07), *at(0.69, z - 0.095)), ORANGE)
        self._side_rear_lights()

    def _side_rear_lights(self):
        car, canvas, at = self.car, self.canvas, self.views.side.upright
        end, z = car.length, self.rear_light_height()
        if car.box or car.rear == "small":
            return
        if car.rear == "tall":
            top, bottom = tall_lights(self)
            canvas.fill(shapely.box(*at(end - 0.10, top), *at(end, bottom)), RED_GLASS)
            canvas.fill(shapely.box(*at(end - 0.05, top - 0.03), *at(end, (top + bottom) / 2)), RED)
            return
        glass = ((0, 0.02), (0.12, -0.02), (0.42, 0.02), (0.30, 0.13), (0, 0.17))
        canvas.fill(rounded(polygon([at(end - s, z - down) for s, down in glass]), 1.5), RED_GLASS)
        canvas.line([at(end, z - 0.05), at(end - 0.34, z - 0.045)], RED, 4.5)

    # ---------------------------------------------------------------- top
    def _draw_top(self):
        """Half view: the other side is the same."""
        car, canvas, at = self.car, self.canvas, self.views.top.flat
        canvas.fill(shapely.box(0, self.views.top.y - 14, CELL, self.views.top.y + 60), PAINT)  # clear of the side view
        if car.box:
            start = min(s for s, _ in car.box.outline) - 0.05
            canvas.fill(shapely.box(*at(start, -0.1), *at(car.length + 0.05, car.widest + 0.05)), WHITE_PANEL)
        self._window_from_above(car.windscreen, 0.05)
        if car.rear_window:
            self._window_from_above(car.rear_window, 0.06)
        width, base = car.half_width, car.windscreen[0]
        if car.front != "lorry":
            edge = self.at(base, self.lines.roof_half_width) - 0.02
            canvas.fill(shapely.box(*at(base - 0.08, 0), *at(base + 0.01, edge)), HOLE._replace(relief=-10))
            for start in (0.02, 0.42):  # wipers
                canvas.line([at(base - 0.04, start), at(base + 0.02, start + 0.38)], BLACK._replace(relief=10), 3)
            bonnet = [at(0.16, 0), at(0.17, width * 0.60), at(0.30, width * 0.74), at(base - 0.02, width * 0.86)]
            canvas.line(bonnet, JOINT, 1.8)
            fold = [at(0.24, width * 0.40), at(base - 0.10, width * 0.52)]
            canvas.line(fold, HANDLE._replace(relief=5, colour=(255, 255, 255)), 9)
            if car.front != "round":
                self._lamps_from_above()
        if not car.box:
            self._roof()
        if car.camper:
            self._camper_roof()
        if car.cover:
            start, end = car.cover
            canvas.framed(shapely.box(*at(start, -0.1), *at(end, width * 0.86)), BLACK, JOINT, 3)
            for x in np.arange(start + 0.35, end - 0.1, 0.35):
                canvas.line([at(x, 0), at(x, width * 0.84)], BLACK._replace(relief=9), 5)

    def _lamps_from_above(self):
        """The top of the headlights, on the edge of the bonnet."""
        at, width, bonnet = self.views.top.flat, self.car.half_width, self.at(0.12, self.lines.roof)
        nose = self.lines.s < 0.5
        inner, outer = (
            float(np.interp(bonnet + up, self.lines.roof[nose], self.lines.s[nose])) for up in (-0.04, 0.03)
        )
        glass = (
            at(-0.05, width * 0.54),
            at(inner, width * 0.54),
            at(outer, width * 0.92),
            at(outer + 0.02, width * 1.05),
        )
        self.canvas.framed(polygon([*glass, at(-0.05, width * 1.05)]), LAMP_GLASS, JOINT, 1.5)

    def _roof(self):
        car, canvas, at = self.car, self.canvas, self.views.top.flat
        start, end, width = car.windscreen[1], car.rear_window[0], car.half_width
        if car.front == "round" or car.rear_doors:  # ribs
            for y in (0.12, 0.30, 0.48):
                canvas.line([at(start + 0.2, width * y), at(end - 0.2, width * y)], HANDLE._replace(relief=5), 7)
        elif self.name != "bus":
            canvas.line([at(start + 0.05, width * 0.62), at(end - 0.1, width * 0.62)], JOINT, 2.2)
        if self.name in ("compact", "suv", "saloon"):  # glass roof
            glass = shapely.box(*at(start + 0.12, -0.1), *at(start + 0.95, width * 0.52))
            canvas.framed(rounded(glass, 6), GLASS, SEAL, 2)
        if self.name == "bus":
            for x in (2.0, 4.6):
                canvas.framed(shapely.box(*at(x, -0.1), *at(x + 1.5, 0.7)), WHITE_PANEL._replace(relief=20), JOINT, 3)

    def _camper_roof(self):
        canvas, at = self.canvas, self.views.top.flat
        for start, end, surface in ((2.5, 3.2, GLASS), (4.7, 5.3, GLASS), (3.4, 4.5, SOLAR_PANEL)):
            canvas.fill(shapely.box(*at(start, 0), *at(end, 0.32)).buffer(2), GREY._replace(relief=14))
            canvas.fill(shapely.box(*at(start + 0.06, 0), *at(end - 0.06, 0.26)), surface._replace(relief=16))

    def _window_from_above(self, window, setback):
        at, lines = self.views.top.flat, self.lines
        start, end = window
        inside = (lines.s >= start) & (lines.s <= end)
        edge = lines.roof_half_width + (lines.half_width * 0.955 - lines.roof_half_width) * 0.15
        side = [at(x, y - setback) for x, y in zip(lines.s[inside], edge[inside], strict=True)]
        glass = polygon([at(start, -0.1), *side, at(end, -0.1)]).buffer(-1).buffer(1)
        self.canvas.framed(glass, GLASS, SEAL, 3)


def draw_sheets(wood):
    """The colour and the finish of all the models. wood: photo of planks."""
    sheets = Image.new("RGBA", SHEET_SIZE), Image.new("RGBA", SHEET_SIZE)
    cells = [CarDrawing(name).draw() for name in MODELS]
    cells.append(draw_wheels_and_wood(wood))
    for cell, images in enumerate(cells):
        for sheet, image in zip(sheets, images, strict=True):
            sheet.paste(image, (cell % COLUMNS * CELL, cell // COLUMNS * CELL))
    return sheets
