"""Front and rear views of the cars of the sheet. `drawing`: a CarDrawing of traffic_drawing.py."""

import numpy as np
import shapely

from workshop.cars.canvas import (
    ALUMINIUM,
    BLACK,
    CHROME,
    GLASS,
    GLASS_INSIDE,
    GREY,
    HEADLIGHT,
    HOLE,
    JOINT,
    LAMP_GLASS,
    ORANGE,
    PAINT,
    PLATE,
    PLATE_BAND,
    RED,
    RED_GLASS,
    REFLECTOR,
    REVERSING_LIGHT,
    SEAL,
    WHITE_PANEL,
    polygon,
    rounded,
    stretched_disc,
)

BOTH_SIDES = (1, -1)
EDGE = 1.08  # just past the edge of the car, in half widths


class End:
    """One end of a car: its view, and the usual shapes in metres from the axis and from the ground."""

    def __init__(self, drawing, view):
        self.drawing, self.car, self.canvas = drawing, drawing.car, drawing.canvas
        self.view, self.at, self.width = view, view.upright, drawing.car.half_width

    def strip(self, half_widths, heights):
        """Symmetrical area between two heights, each with its half width."""
        (first, second), (low, high) = half_widths, heights
        at = self.at
        return polygon([at(-first, low), at(first, low), at(second, high), at(-second, high)])

    def shape(self, side, points):
        """Area on one side of the axis; the distances to the axis are shares of the half width."""
        return polygon([self.at(side * self.width * y, z) for y, z in points])

    def disc(self, side, y, z, radius, wide=1.0):
        return stretched_disc(self.at(side * self.width * y, z), radius * self.view.scale, wide)

    def pane(self, window, margins, heights, radius):
        """Windscreen or rear window, given by its two ends along the car."""
        lines = self.drawing.lines
        half_widths = [
            self.drawing.at(s, lines.roof_half_width) - margin for s, margin in zip(window, margins, strict=True)
        ]
        glass = rounded(self.strip(half_widths, heights), radius)
        self.canvas.framed(glass, GLASS, SEAL, 3)
        for side in BOTH_SIDES:  # head restraints
            low = min(heights)
            head = self.disc(side, 0.40, low + 0.45 * abs(heights[1] - heights[0]), 0.10, 1.25)
            back = self.shape(side, ((0.27, low), (0.53, low), (0.50, low + 0.14), (0.30, low + 0.14)))
            self.canvas.fill(glass.intersection(head.union(back)), GLASS_INSIDE)
        return glass

    def plate(self, z):
        at = self.at
        high, low = z + 0.055, z - 0.055
        self.canvas.fill(shapely.box(*at(-0.275, high + 0.012), *at(0.275, low - 0.012)), BLACK)
        self.canvas.fill(shapely.box(*at(-0.26, high), *at(0.26, low)), PLATE)
        for edge in (-0.26, 0.225):
            self.canvas.fill(shapely.box(*at(edge, high), *at(edge + 0.035, low)), PLATE_BAND)
        self.canvas.text(at(0, z), self.car.plate, 0.085 * self.view.scale)


# ---------------------------------------------------------------- front
def draw_front(drawing):
    end, car = End(drawing, drawing.views.front), drawing.car
    if car.box:  # what rises behind the cab
        low, high = car.box.outline[0][1], car.tallest
        end.canvas.fill(end.strip((car.box.half_width + 0.02,) * 2, (low, high + 0.05)), WHITE_PANEL)
    bottom, top = (drawing.at(s, drawing.lines.roof) for s in car.windscreen)
    end.pane(car.windscreen, (0.04, 0.06), (bottom, top - 0.01), 4)
    {"grille": _grille_front, "slim": _slim_front, "round": _round_front, "lorry": _lorry_front}[car.front](end)


def plate_height(car, front):
    """Middle of a number plate; the game puts those that can be read at the same place."""
    if front:
        return car.underside + (0.24 if car.front == "lorry" else 0.30)
    if car.spare_wheel:  # on the bumper, under the wheel
        return car.underside + 0.165
    if car.rear_doors or car.box:
        return car.underside + 0.38
    return car.underside + (0.36 if car.rear == "small" else 0.53)


def _nose(end):
    """Height of the bottom of the bumper, of the front edge, and of the start of the bonnet."""
    drawing, car = end.drawing, end.car
    return car.underside + 0.10, drawing.at(0.0, drawing.lines.roof), drawing.at(0.12, drawing.lines.roof)


def _bumper(end, bumper, surface=BLACK):
    end.canvas.fill(end.strip((end.width * 1.1,) * 2, (0, bumper + (0.10 if end.car.raised else 0.03))), surface)


def _grille_front(end):
    canvas, at, width = end.canvas, end.at, end.width
    bumper, nose, bonnet = _nose(end)
    _bumper(end, bumper)
    intake = rounded(end.strip((width * 0.50, width * 0.58), (bumper + 0.06, bumper + 0.13)), 2)
    canvas.framed(intake, HOLE, BLACK, 2)
    grille = rounded(end.strip((width * 0.40, width * 0.49), (nose - 0.09, bonnet - 0.03)), 4)
    canvas.framed(grille, HOLE, CHROME, 2.2)
    for z in np.arange(nose - 0.07, bonnet - 0.04, 0.034):
        canvas.line([at(-width * 0.43, z), at(width * 0.43, z)], GREY._replace(relief=-8), 2.4)
    canvas.fill(stretched_disc(at(0, (nose + bonnet) / 2 - 0.02), 0.045 * end.view.scale, 1.3), CHROME)
    for side in BOTH_SIDES:
        # past the edge, as high as the lamp of the side view: nothing white is left between the two
        glass = (
            (0.53, bonnet - 0.05),
            (0.88, bonnet + 0.03),
            (EDGE, bonnet + 0.03),
            (EDGE, nose - 0.055),
            (0.62, nose - 0.06),
        )
        canvas.framed(rounded(end.shape(side, glass), 1.5), LAMP_GLASS, JOINT, 1.5)
        for y, z in ((0.66, bonnet - 0.065), (0.82, bonnet - 0.045)):
            canvas.fill(end.disc(side, y, z, 0.042), REFLECTOR)
            canvas.fill(end.disc(side, y, z, 0.026), HEADLIGHT)
        line = (0.58, nose - 0.035), (0.80, nose - 0.020), (0.93, nose - 0.012)
        canvas.line([at(side * width * y, z) for y, z in line], HEADLIGHT, 2.4)
        pocket = ((0.64, bumper + 0.05), (0.84, bumper + 0.05), (0.82, bumper + 0.16), (0.69, bumper + 0.14))
        canvas.fill(rounded(end.shape(side, pocket), 2), HOLE._replace(relief=-12))
        canvas.fill(end.disc(side, 0.75, bumper + 0.095, 0.034), REFLECTOR)
    canvas.line([at(-width * 0.90, nose - 0.155), at(-width * 0.55, nose - 0.13)], JOINT, 1.4)
    canvas.line([at(width * 0.90, nose - 0.155), at(width * 0.55, nose - 0.13)], JOINT, 1.4)
    end.plate(plate_height(end.car, True))


def _slim_front(end):
    """Smooth, without a grille; a thin bright line joins the headlights."""
    canvas, at, width = end.canvas, end.at, end.width
    bumper, nose, bonnet = _nose(end)
    _bumper(end, bumper)
    intake = rounded(end.strip((width * 0.66, width * 0.55), (bumper + 0.03, bumper + 0.12)), 4)
    canvas.framed(intake, HOLE, BLACK, 3)
    for z in np.arange(bumper + 0.05, bumper + 0.12, 0.028):
        canvas.line([at(-width * 0.58, z), at(width * 0.58, z)], GREY._replace(relief=-10), 2)
    band = end.strip((width * 0.60, width * 0.62), (bonnet - 0.075, bonnet - 0.035))
    canvas.fill(band, LAMP_GLASS)
    canvas.fill(stretched_disc(at(0, bonnet - 0.055), 0.034 * end.view.scale, 1.5), CHROME)
    for side in BOTH_SIDES:
        glass = (
            (0.58, bonnet - 0.03),
            (0.90, bonnet + 0.03),
            (EDGE, bonnet + 0.03),
            (EDGE, bonnet - 0.10),
            (0.60, bonnet - 0.10),
        )
        canvas.framed(rounded(end.shape(side, glass), 1.5), LAMP_GLASS, JOINT, 1.5)
        for y in (0.68, 0.77, 0.86):
            canvas.fill(end.disc(side, y, bonnet - 0.055 + (y - 0.68) * 0.12, 0.022, 1.4), HEADLIGHT)
        canvas.line([at(side * width * 0.10, bonnet - 0.045), at(side * width * 0.60, bonnet - 0.040)], HEADLIGHT, 1.8)
        vent = ((0.75, bumper + 0.03), (0.83, bumper + 0.03), (0.85, bumper + 0.18), (0.79, bumper + 0.18))
        canvas.fill(rounded(end.shape(side, vent), 2), HOLE._replace(relief=-12))
    end.plate(plate_height(end.car, True))


def _round_front(end):
    """Round headlights and a metal bumper, as fifty years ago."""
    canvas, at, width = end.canvas, end.at, end.width
    bumper, nose, bonnet = _nose(end)
    canvas.fill(end.strip((width * 1.1,) * 2, (0, bumper - 0.02)), BLACK)
    middle, half = (nose + bonnet) / 2 - 0.02, 0.085
    panel = rounded(end.strip((width * 0.86,) * 2, (middle - half - 0.03, middle + half + 0.02)), 6)
    canvas.framed(panel, BLACK, JOINT, 2)
    for y in np.arange(-0.44, 0.45, 0.055):
        canvas.line([at(width * y, middle - half + 0.01), at(width * y, middle + half - 0.01)], GREY, 4)
    for side in BOTH_SIDES:
        canvas.fill(end.disc(side, 0.66, middle, 0.095), CHROME)
        canvas.fill(end.disc(side, 0.66, middle, 0.082), REFLECTOR)
        canvas.fill(end.disc(side, 0.66, middle, 0.036), HEADLIGHT)
        canvas.fill(end.disc(side, 0.66, middle - half - 0.09, 0.034, 1.7), ORANGE)
    bar = CHROME if not end.car.raised else ALUMINIUM
    canvas.fill(end.strip((width * 1.05,) * 2, (bumper - 0.02, bumper + 0.09)), bar._replace(relief=20))
    end.plate(plate_height(end.car, True) + 0.02)


def _lorry_front(end):
    """Lorries and buses: a large windscreen, a dark panel, the headlights in the bumper."""
    canvas, at, width, car = end.canvas, end.at, end.width, end.car
    screen = end.drawing.at(car.windscreen[0], end.drawing.lines.roof)
    bumper = car.underside + 0.06
    canvas.fill(end.strip((width * 1.1,) * 2, (0, bumper)), BLACK)
    canvas.fill(rounded(end.strip((width * 0.90, width * 0.95), (screen - 0.22, screen - 0.01)), 4), BLACK)
    for z in (screen - 0.16, screen - 0.10):
        canvas.line([at(-width * 0.55, z), at(width * 0.55, z)], GREY, 3)
    canvas.fill(stretched_disc(at(0, screen - 0.13), 0.05 * end.view.scale, 1.2), CHROME)
    canvas.line([at(-width, screen - 0.26), at(width, screen - 0.26)], JOINT, 1.6)
    for side in BOTH_SIDES:
        glass = ((0.62, bumper + 0.28), (0.97, bumper + 0.36), (0.97, bumper + 0.14), (0.64, bumper + 0.12))
        canvas.framed(rounded(end.shape(side, glass), 2), LAMP_GLASS, JOINT, 1.5)
        for y in (0.71, 0.84):
            canvas.fill(end.disc(side, y, bumper + 0.21, 0.052), REFLECTOR)
            canvas.fill(end.disc(side, y, bumper + 0.21, 0.034), HEADLIGHT)
        canvas.fill(end.disc(side, 0.935, bumper + 0.25, 0.022, 1.0), ORANGE)
        canvas.line([at(side * 0.08, screen + 0.04), at(side * width * 0.72, screen + 0.16)], BLACK, 3)  # wipers
    canvas.fill(rounded(end.strip((width * 0.50, width * 0.52), (bumper + 0.02, bumper + 0.06)), 1), HOLE)
    if not car.box:  # destination of the bus
        top = end.drawing.at(car.windscreen[1], end.drawing.lines.roof)
        canvas.framed(end.strip((width * 0.62,) * 2, (top + 0.04, top + 0.22)), SEAL, BLACK, 2)
    end.plate(plate_height(car, True))


# ---------------------------------------------------------------- rear
def draw_rear(drawing):
    end, car = End(drawing, drawing.views.rear), drawing.car
    if car.box:
        _box_rear(end)
        return
    if car.rear_doors:
        _rear_doors(end)
    else:
        _tailgate(end)
    _rear_lights(end)
    canvas, width, bumper = end.canvas, end.width, car.underside + 0.13
    canvas.fill(end.strip((width * 1.1,) * 2, (0, bumper + (0.13 if car.raised else 0.06))), BLACK)
    if car.rear == "small":
        bar = CHROME if not car.raised else ALUMINIUM
        canvas.fill(end.strip((width * 1.05,) * 2, (bumper - 0.02, bumper + 0.09)), bar._replace(relief=20))
    else:
        for side in BOTH_SIDES:
            reflector = (0.64, bumper + 0.10), (0.88, bumper + 0.10), (0.88, bumper + 0.07), (0.64, bumper + 0.07)
            canvas.fill(end.shape(side, reflector), RED._replace(lamp=False))
    end.plate(plate_height(car, False))


def _rear_doors(end):
    """The two doors of a van: a window each, hinges and a handle."""
    canvas, at, car = end.canvas, end.at, end.car
    top = end.drawing.at(car.rear_window[0], end.drawing.lines.roof) - 0.10
    bottom = top - (0.65 if car.camper else 0.45)
    end.pane(car.rear_window, (0.09, 0.08), (top, bottom), 5)
    between = shapely.box(*at(-0.035, top + 0.03), *at(0.035, bottom - 0.03))
    canvas.fill(between, PAINT)
    canvas.line([at(0, top + 0.08), at(0, 0.55)], JOINT, 2.2)
    canvas.fill(shapely.box(*at(0.03, bottom - 0.14), *at(0.14, bottom - 0.18)), BLACK)
    for z in (top - 0.1, bottom - 0.35):
        for side in BOTH_SIDES:
            canvas.fill(end.shape(side, ((0.93, z), (0.99, z), (0.99, z - 0.08), (0.93, z - 0.08))), JOINT)


def _tailgate(end):
    canvas, at, width, car = end.canvas, end.at, end.width, end.car
    top, bottom = (end.drawing.at(s, end.drawing.lines.roof) for s in car.rear_window)
    end.pane(car.rear_window, (0.09, 0.08), (top - 0.02, bottom + 0.02), 5)
    if not car.cover:  # wiper
        canvas.line([at(0, bottom + 0.02), at(0.34, bottom + 0.09)], BLACK, 2.4)
    seam = end.drawing.rear_light_height() - 0.30
    canvas.line([at(-width, seam), at(width, seam)], JOINT, 2.0)
    if car.rear != "small":  # hollow of the number plate
        z = plate_height(car, False)
        canvas.fill(rounded(end.strip((0.36, 0.33), (z - 0.085, z + 0.095)), 4), JOINT._replace(paint=255, relief=-10))


def tall_lights(drawing):
    """Top and bottom of upright rear lights."""
    belt = drawing.rear_light_height()
    return belt + (0.10 if drawing.car.rear_doors or drawing.car.box else -0.02), belt - 0.42


def _rear_lights(end):
    canvas, at, width, car = end.canvas, end.at, end.width, end.car
    z = end.drawing.rear_light_height()
    for side in BOTH_SIDES:
        if car.rear == "tall":
            _tall_light(end, side)
        elif car.rear == "small":
            box = (0.78, z - 0.10), (0.95, z - 0.10), (0.95, z - 0.27), (0.78, z - 0.27)
            canvas.framed(end.shape(side, box), RED_GLASS, CHROME, 1.5)
            canvas.fill(end.disc(side, 0.865, z - 0.145, 0.040), RED)
            canvas.fill(end.disc(side, 0.865, z - 0.225, 0.034), ORANGE)
        else:
            _corner_light(end, side, z)
    if car.rear == "bar":
        canvas.framed(end.strip((width * 0.52,) * 2, (z - 0.095, z - 0.055)), RED_GLASS, JOINT, 1.0)
        canvas.line([at(-width * 0.56, z - 0.072), at(width * 0.56, z - 0.072)], RED, 3.4)


def _tall_light(end, side):
    canvas = end.canvas
    high, low = tall_lights(end.drawing)
    # the edge of a van is rounded, and shows the side view: the lamp has to reach further in to be seen from behind
    inner, middle = 1 - (0.13 if end.car.cover else 0.24) / end.width, low + (high - low) * 0.42
    glass = (inner, high), (1.02, high), (1.02, low), (inner, low)
    canvas.framed(end.shape(side, glass), RED_GLASS, JOINT, 1.5)
    lit = (inner + 0.03, high - 0.03), (1.0, high - 0.03), (1.0, middle), (inner + 0.03, middle)
    canvas.fill(end.shape(side, lit), RED)
    for z, surface in ((middle - 0.055, ORANGE), (low + 0.05, REVERSING_LIGHT)):
        canvas.fill(end.disc(side, inner + 0.065, z, 0.035), surface)


def _corner_light(end, side, z):
    canvas = end.canvas
    glass = (0.50, z - 0.05), (1.02, z), (1.02, z - 0.17), (0.56, z - 0.14)
    canvas.framed(rounded(end.shape(side, glass), 1.5), RED_GLASS, JOINT, 1.5)
    line = (0.99, z - 0.145), (0.99, z - 0.03), (0.58, z - 0.07)
    canvas.line([end.at(side * end.width * y, up) for y, up in line], RED, 5)
    reversing = (0.60, z - 0.10), (0.74, z - 0.09), (0.74, z - 0.12), (0.61, z - 0.125)
    canvas.fill(end.shape(side, reversing), REVERSING_LIGHT)
    signal = (0.77, z - 0.09), (0.93, z - 0.08), (0.93, z - 0.12), (0.77, z - 0.12)
    canvas.fill(end.shape(side, signal), ORANGE._replace(colour=(150, 60, 8)))


def _box_rear(end):
    """Back of a lorry or of a motorhome."""
    canvas, at, car = end.canvas, end.at, end.car
    width, low, high = car.box.half_width, car.box.outline[-1][1], car.tallest
    canvas.fill(end.strip((width + 0.03,) * 2, (low - 0.05, high + 0.05)), WHITE_PANEL)
    if car.camper:
        window = rounded(end.strip((0.62, 0.62), (1.65, 2.2)), 6)
        canvas.framed(window, GLASS, BLACK, 3)
        canvas.fill(end.strip((width + 0.03,) * 2, (low - 0.05, low + 0.36)), GREY._replace(relief=4))
        lamp_low, lamp_high = low + 0.12, low + 0.30
    else:
        canvas.line([at(0, low), at(0, high)], JOINT._replace(paint=0), 3)
        for y in (-0.55, -0.18, 0.18, 0.55):  # locking bars
            canvas.line([at(y, low + 0.02), at(y, high - 0.05)], ALUMINIUM, 4)
            canvas.fill(shapely.box(*at(y - 0.08, 1.62), *at(y + 0.08, 1.56)), ALUMINIUM)
        for y in (-width, width):
            canvas.line([at(y, low), at(y, high)], ALUMINIUM, 9)
        canvas.line([at(-width, high - 0.04), at(width, high - 0.04)], ALUMINIUM, 9)
        canvas.fill(end.strip((width + 0.03,) * 2, (0, low - 0.03)), BLACK)
        lamp_low, lamp_high = low - 0.30, low - 0.14
    for side in BOTH_SIDES:
        inner, outer = (width - 0.42) / end.width, (width - 0.06) / end.width
        third = (outer - inner) / 3
        for rank, surface in enumerate((REVERSING_LIGHT, ORANGE, RED)):
            y0, y1 = inner + third * rank, inner + third * (rank + 0.94)
            lamp = ((y0, lamp_high), (y1, lamp_high), (y1, lamp_low), (y0, lamp_low))
            canvas.fill(end.shape(side, lamp), surface)
    end.plate(plate_height(car, False))
