"""The five unbranded models of the parked cars and of the traffic: their shape, and where each face finds its image.

Frame of a model: s = distance to the front bumper, y = offset from the axis, z = height (m). The images are drawn by
traffic_drawing.py on one sheet, a cell of 1024 x 1024 pixels per model: side view at the top, half top view in the
middle, front and rear at the bottom. The last cell holds the wheel and the wood of the picnic tables.

Blender imports this module too: NumPy only.
"""

from dataclasses import dataclass

import numpy as np

CELL = 1024  # pixels
COLUMNS, ROWS = 3, 2  # of the sheet
WHEEL_CELL = 5


@dataclass(frozen=True)
class TrafficCar:
    """Pairs of numbers: start and end along the car, unless written otherwise."""

    plate: str
    length: float
    half_width: float
    underside: float  # height
    axles: tuple
    wheel_radius: float
    lean: float  # of the sides above the belt line: metres inwards per metre of height
    roof_line: tuple  # outline seen from the side: (s, z)
    belt_line: tuple  # bottom of the windows: (s, z)
    windscreen: tuple
    rear_window: tuple
    side_windows: tuple
    pillars: tuple  # between the side windows
    doors: tuple  # joints
    roof_bars: str | None = None  # "black" or "chrome"
    raised: bool = False  # taller plastic protections around the wheels and along the sills
    rear_doors: bool = False  # like a van: two doors at the back, tall upright lights
    camper: bool = False  # converted van: windows, stripes and flaps on the sides and on the roof


MODELS = {
    "city_car": TrafficCar(
        plate="AB-137-CD",
        length=4.05,
        half_width=0.875,
        underside=0.17,
        axles=(0.8, 3.35),
        wheel_radius=0.315,
        lean=0.3,
        roof_line=(
            (0, 0.5),
            (0.05, 0.64),
            (0.25, 0.76),
            (0.92, 0.92),
            (1.12, 0.97),
            (1.95, 1.4),
            (2.5, 1.455),
            (3.15, 1.43),
            (3.62, 1.33),
            (3.93, 0.97),
            (4.02, 0.8),
            (4.05, 0.58),
        ),
        belt_line=((0, 0.56), (0.9, 0.85), (1.3, 0.91), (3.1, 0.97), (3.75, 1.03), (4.05, 0.92)),
        windscreen=(1.14, 1.93),
        rear_window=(3.64, 3.9),
        side_windows=(1.28, 3.62),
        pillars=(2.22, 3.1),
        doors=(1.22, 2.24, 3.12),
    ),
    "compact": TrafficCar(
        plate="DK-482-FM",
        length=4.45,
        half_width=0.91,
        underside=0.16,
        axles=(0.88, 3.55),
        wheel_radius=0.325,
        lean=0.3,
        roof_line=(
            (0, 0.48),
            (0.05, 0.64),
            (0.3, 0.77),
            (1.1, 0.94),
            (1.28, 0.985),
            (2.15, 1.4),
            (2.8, 1.465),
            (3.6, 1.44),
            (4.05, 1.35),
            (4.33, 0.99),
            (4.42, 0.8),
            (4.45, 0.56),
        ),
        belt_line=((0, 0.55), (1.0, 0.86), (1.4, 0.92), (3.3, 0.98), (4.1, 1.03), (4.45, 0.92)),
        windscreen=(1.3, 2.13),
        rear_window=(4.07, 4.3),
        side_windows=(1.45, 4.08),
        pillars=(2.45, 3.38),
        doors=(1.38, 2.47, 3.42),
        roof_bars="black",
    ),
    "suv": TrafficCar(
        plate="EV-905-GT",
        length=4.55,
        half_width=0.94,
        underside=0.23,
        axles=(0.88, 3.58),
        wheel_radius=0.36,
        lean=0.27,
        roof_line=(
            (0, 0.6),
            (0.05, 0.8),
            (0.28, 0.95),
            (1.08, 1.08),
            (1.24, 1.12),
            (1.98, 1.58),
            (2.6, 1.665),
            (3.55, 1.64),
            (4.08, 1.53),
            (4.4, 1.13),
            (4.51, 0.92),
            (4.55, 0.62),
        ),
        belt_line=((0, 0.66), (1.0, 1.0), (1.4, 1.06), (3.3, 1.12), (4.1, 1.18), (4.55, 1.05)),
        windscreen=(1.26, 1.96),
        rear_window=(4.1, 4.37),
        side_windows=(1.42, 4.08),
        pillars=(2.42, 3.34),
        doors=(1.34, 2.44, 3.4),
        roof_bars="chrome",
        raised=True,
    ),
    "panel_van": TrafficCar(
        plate="FL-261-QS",
        length=4.45,
        half_width=0.93,
        underside=0.18,
        axles=(0.84, 3.55),
        wheel_radius=0.325,
        lean=0.12,
        roof_line=(
            (0, 0.56),
            (0.05, 0.76),
            (0.25, 0.92),
            (0.85, 1.08),
            (1.0, 1.13),
            (1.68, 1.7),
            (2.1, 1.81),
            (3.1, 1.84),
            (4.15, 1.8),
            (4.33, 1.7),
            (4.42, 1.02),
            (4.45, 0.58),
        ),
        belt_line=((0, 0.62), (0.8, 0.98), (1.2, 1.06), (2.6, 1.1), (4.45, 1.1)),
        windscreen=(1.02, 1.66),
        rear_window=(4.335, 4.41),
        side_windows=(1.18, 4.18),
        pillars=(2.18, 3.25),
        doors=(1.12, 2.2, 3.28),
        rear_doors=True,
    ),
    "van": TrafficCar(
        plate="GA-718-NB",
        length=5.95,
        half_width=1.02,
        underside=0.24,
        axles=(0.95, 4.95),
        wheel_radius=0.345,
        lean=0.07,
        roof_line=(
            (0, 0.6),
            (0.05, 0.88),
            (0.25, 1.08),
            (0.75, 1.27),
            (0.9, 1.35),
            (1.52, 2.17),
            (1.78, 2.41),
            (2.25, 2.52),
            (4.0, 2.56),
            (5.6, 2.54),
            (5.83, 2.47),
            (5.92, 1.5),
            (5.95, 0.62),
        ),
        belt_line=((0, 0.7), (0.8, 1.18), (1.1, 1.28), (5.95, 1.34)),
        windscreen=(0.92, 1.5),
        rear_window=(5.85, 5.915),
        side_windows=(1.02, 2.12),
        pillars=(),
        doors=(1.02, 2.14, 3.4),
        rear_doors=True,
        camper=True,
    ),
}
NAMES = list(MODELS)


# ---------------------------------------------------------------- shape
@dataclass
class Lines:
    """Main lines of a car, at the points s."""

    s: np.ndarray
    roof: np.ndarray  # height
    belt: np.ndarray  # height of the bottom of the windows
    sill: np.ndarray  # height
    half_width: np.ndarray  # at the belt line
    roof_half_width: np.ndarray


def softened(line, s, softness=0.035):
    """Height at the points s of a broken line whose corners are rounded."""
    line = np.array(line, float)
    x = np.arange(line[0, 0] - 0.3, line[-1, 0] + 0.3, 0.005)
    y = np.interp(x, *line.T)
    kernel = np.exp(-((np.arange(-40, 41) * 0.005 / softness) ** 2) / 2)
    y = np.convolve(np.pad(y, 40, mode="edge"), kernel / kernel.sum(), "valid")
    return np.interp(s, x, y)


def main_lines(car, s):
    s = np.asarray(s, float)
    to_rear = car.length - s
    roof = softened(car.roof_line, s)
    nose = np.clip(1 - s / 0.75, 0, 1)
    tail = np.clip(1 - to_rear / 0.55, 0, 1)
    half_width = car.half_width * (1 - 0.20 * nose**2.3 - 0.12 * tail**2.6)
    rise = 0.10 * np.clip(1 - s / 0.5, 0, 1) ** 2, 0.13 * np.clip(1 - to_rear / 0.5, 0, 1) ** 2
    belt = np.minimum(softened(car.belt_line, s), roof - 0.025)
    return Lines(
        s=s,
        roof=roof,
        belt=belt,
        sill=car.underside + rise[0] + rise[1],
        half_width=half_width,
        roof_half_width=half_width * 0.97 - (roof - belt) * car.lean,
    )


def section(car, s):
    """Half section at the point s, from the underside to the middle of the roof: (n, 2) = y, z."""
    lines = main_lines(car, s)
    roof, belt, sill = float(lines.roof), float(lines.belt), float(lines.sill)
    w, w_roof = float(lines.half_width), float(lines.roof_half_width)
    body = belt - sill
    glass = roof - belt
    dome = 0.035 + 0.02 * min(1, glass / 0.4)
    return np.array(
        [
            (0, sill),
            (w * 0.84, sill),
            (w * 0.955, sill + 0.05),
            (w * 0.985, sill + 0.16),
            (w, sill + 0.40 * body),
            (w * 0.992, sill + 0.72 * body),
            (w * 0.985, belt - 0.035),
            (w * 0.955, belt),
            (w_roof + (w * 0.955 - w_roof) * 0.5, belt + glass * 0.5),
            (w_roof, roof - min(0.075, glass * 0.6)),
            (w_roof - 0.05, roof - min(0.022, glass * 0.3)),
            (w_roof * 0.62, roof + dome * 0.55),
            (0, roof + dome),
        ]
    )


def stations(car):
    """Where the sections are taken: closer together at both ends, and on the edges of the windows."""
    end = car.length
    front = 0, 0.015, 0.05, 0.12, 0.24
    rear = end - 0.28, end - 0.16, end - 0.08, end - 0.03, end - 0.008, end
    middle = np.arange(0.42, end - 0.35, 0.21)
    return np.unique(np.round(np.r_[front, middle, rear, car.windscreen, car.rear_window], 3))


# ---------------------------------------------------------------- place on the sheet
@dataclass(frozen=True)
class View:
    """Framing of a view in the cell of its model, in pixels, y downwards."""

    x: float
    y: float
    scale: float  # pixels per metre
    height: float

    def upright(self, across, z):
        """A point of the car seen from the side, the front or the rear."""
        return self.x + across * self.scale, self.y + self.height - z * self.scale

    def flat(self, s, y):
        """A point of the car seen from above; the axis is the top edge of the view."""
        return self.x + s * self.scale, self.y + y * self.scale


@dataclass(frozen=True)
class Views:
    side: View
    top: View
    front: View
    rear: View


def views(car):
    height = max(z for _, z in car.roof_line) + 0.08
    across = min(504 / (2 * car.half_width + 0.04), 356 / height)
    return Views(
        side=View(4, 4, min(1016 / car.length, 440 / height), 440),
        top=View(4, 456, min(1016 / car.length, 200 / (car.half_width + 0.02)), 200),
        front=View(256, 664, across, 356),
        rear=View(768, 664, across, 356),
    )


def texture_coordinates(name, vertices, triangles, normals):
    """Texture coordinates of each corner: a face takes the view that looks at it best."""
    seen = views(MODELS[name])
    corners = vertices[triangles]
    s, y, z = corners[..., 0], corners[..., 1], corners[..., 2]
    side = np.abs(normals[:, 1]) > 0.62
    front = ~side & (normals[:, 0] < -0.80)
    rear = ~side & (normals[:, 0] > 0.72)
    top = ~side & ~front & ~rear
    pixels = np.empty(corners.shape[:2] + (2,))
    pixels[side] = np.stack(seen.side.upright(s, z), -1)[side]
    pixels[top] = np.stack(seen.top.flat(s, np.abs(y)), -1)[top]
    pixels[front] = np.stack(seen.front.upright(y, z), -1)[front]
    pixels[rear] = np.stack(seen.rear.upright(-y, z), -1)[rear]  # the left of the car is on the left
    pixels[normals[:, 2] < -0.55] = (CELL - 6, CELL - 6)  # underneath: the dark corner
    return on_sheet(pixels, NAMES.index(name))


def on_sheet(pixels, cell):
    """Texture coordinates of pixels of a cell."""
    column, row = cell % COLUMNS, cell // COLUMNS
    u = (pixels[..., 0] + column * CELL) / (COLUMNS * CELL)
    return np.stack([u, 1 - (pixels[..., 1] + row * CELL) / (ROWS * CELL)], -1)
