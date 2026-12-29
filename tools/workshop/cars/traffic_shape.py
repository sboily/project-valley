"""Shape of the models of traffic_cars.py, and where each of their faces finds its image on the sheet.

The cell of a model holds its side view at the top, half its top view in the middle, its front and its rear at the
bottom.

Blender imports this module too: NumPy only.
"""

from dataclasses import dataclass

import numpy as np

from workshop.cars.sheet import on_sheet, swatch
from workshop.cars.traffic_cars import MODELS, NAMES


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
    nose = np.clip(1 - s / car.nose[1], 0, 1)
    tail = np.clip(1 - to_rear / car.tail[1], 0, 1)
    half_width = car.half_width * (1 - car.nose[0] * nose**2.3 - car.tail[0] * tail**2.6)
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


def _wings(car, s, z):
    """How far the sides swell around the wheels (m)."""
    along = min(abs(s - axle) for axle in car.axles) / (car.wheel_radius * 1.75)
    up = np.interp(z, [0, 2 * car.wheel_radius + 0.02, 2 * car.wheel_radius + 0.24], [1, 1, 0])
    return car.flare * np.exp(-(along**4)) * up


def section(car, s):
    """Half section at the point s, from the underside to the middle of the roof: (n, 2) = y, z."""
    lines = main_lines(car, s)
    roof, belt, sill = float(lines.roof), float(lines.belt), float(lines.sill)
    w, w_roof = float(lines.half_width), float(lines.roof_half_width)
    body = belt - sill
    glass = roof - belt
    dome = 0.035 + 0.02 * min(1, glass / 0.4)
    side = [
        (w * 0.955, sill + 0.05),
        (w * 0.98, sill + 0.13),
        (w * 0.972, sill + 0.13 + 0.16 * body),
        (w * 0.985, sill + 0.48 * body),
        (w, sill + 0.70 * body),
        (w * 0.996, sill + 0.80 * body),
        (w * 0.978, belt - 0.035),
        (w * 0.955, belt),
    ]
    return np.array(
        [
            (0, sill),
            (w * 0.84, sill),
            *((y + _wings(car, s, z), z) for y, z in side),
            (w_roof + (w * 0.955 - w_roof) * 0.5 + 0.012, belt + glass * 0.5),
            (w_roof, roof - min(0.075, glass * 0.6)),
            (w_roof - 0.02, roof - min(0.040, glass * 0.4)),
            (w_roof - 0.06, roof - min(0.012, glass * 0.2)),
            (w_roof * 0.62, roof + dome * 0.55),
            (0, roof + dome),
        ]
    )


def stations(car):
    """Where the sections are taken: closer together at both ends, and on the edges of the windows."""
    end = car.body_end
    front = 0, 0.012, 0.035, 0.08, 0.15, 0.26
    before_end = (0,) if car.box else (0.28, 0.17, 0.09, 0.035, 0.010, 0)
    rear = end - np.array(before_end)
    middle = np.arange(0.40, end - 0.35, 0.16)
    edges = (*car.windscreen, *(car.rear_window or ()))
    return np.unique(np.round(np.r_[front, middle, rear, edges], 3))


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
    height = car.tallest + 0.08
    width = car.widest + car.flare
    across = min(504 / (2 * width + 0.04), 340 / height)
    return Views(
        side=View(4, 4, min(1016 / car.length, 440 / height), 440),
        top=View(4, 456, min(1016 / car.length, 200 / (width + 0.02)), 200),
        front=View(256, 664, across, 340),
        rear=View(768, 664, across, 340),
    )


def texture_coordinates(name, vertices, triangles, normals):
    """Texture coordinates of each corner: a face takes the view that looks at it best."""
    seen, cell = views(MODELS[name]), NAMES.index(name)
    corners = vertices[triangles]
    s, y, z = corners[..., 0], corners[..., 1], corners[..., 2]
    side = np.abs(normals[:, 1]) > 0.62
    front = ~side & (normals[:, 0] < -0.80)
    rear = ~side & (normals[:, 0] > 0.72)
    upright = ~side & ~front & ~rear & (np.abs(normals[:, 2]) < 0.6)  # the corners: seen from the nearest side
    along = np.abs(normals[:, 0]) > np.abs(normals[:, 1])
    side |= upright & ~along
    front |= upright & along & (normals[:, 0] < 0)
    rear |= upright & along & (normals[:, 0] > 0)
    top = ~side & ~front & ~rear
    pixels = np.empty(corners.shape[:2] + (2,))
    pixels[side] = np.stack(seen.side.upright(s, z), -1)[side]
    pixels[top] = np.stack(seen.top.flat(s, np.abs(y)), -1)[top]
    pixels[front] = np.stack(seen.front.upright(y, z), -1)[front]
    pixels[rear] = np.stack(seen.rear.upright(-y, z), -1)[rear]  # the left of the car is on the left
    uv = on_sheet(pixels, cell)
    behind_cab = rear & (s.max(1) < MODELS[name].length - 1)
    uv[(normals[:, 2] < -0.55) | behind_cab] = swatch("dark", cell)  # nobody looks at them, nor underneath
    return uv
