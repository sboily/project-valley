"""Curves, outlines and frames of the cockpits. NumPy only.

Frame of the car: x to the left, y up, z forwards (m). An outline is a closed line in a plane, (n, 2).
"""

import math
from typing import NamedTuple

import numpy as np


def unit(vector):
    vector = np.asarray(vector, float)
    return vector / max(np.linalg.norm(vector), 1e-12)


def smoothstep(start, end, x):
    """0 before the start, 1 after the end, smooth in between."""
    t = np.clip((x - start) / (end - start), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- frames
class Frame:
    """Frame set at a point: z comes out towards the front, y upwards, x to the left of who stands in it."""

    def __init__(self, center, front, up=(0, 1, 0)):
        z = unit(front)
        x = unit(np.cross(up, z))
        self.center = np.array(center, float)
        self.axes = np.stack([x, np.cross(z, x), z])  # one per row

    @property
    def up(self):
        return self.axes[1]

    @property
    def front(self):
        return self.axes[2]

    def at(self, points):
        """Places in the car of points given in this frame."""
        return self.center + np.asarray(points, float) @ self.axes

    def lay(self, outline, height=0.0):
        """Places in the car of an outline drawn at some height above the frame: one height, or one per point."""
        return self.at(np.c_[outline, np.broadcast_to(height, len(outline))])

    def shifted(self, offset):
        return Frame(self.at(offset), self.front, self.up)


# ---------------------------------------------------------------- curves
def distances_along(points):
    return np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]


def smooth_curve(points, count, closed=False):
    """Smooth curve (centripetal Catmull-Rom) through the points, as evenly spaced points."""
    points = np.asarray(points, float)
    if len(points) < 3 and not closed:
        t = np.linspace(0, 1, count)[:, None]
        return points[0] * (1 - t) + points[-1] * t
    if closed:
        controls = np.vstack([points[-1], points, points[0], points[1]])
    else:
        controls = np.vstack([2 * points[0] - points[1], points, 2 * points[-1] - points[-2]])
    pieces = [_catmull_rom(*controls[i - 1 : i + 3]) for i in range(1, len(controls) - 2)]
    dense = np.vstack(pieces + [points[:1] if closed else points[-1:]])
    along = distances_along(dense)
    wanted = np.linspace(0, along[-1], count + 1)[:-1] if closed else np.linspace(0, along[-1], count)
    return np.stack([np.interp(wanted, along, dense[:, k]) for k in range(dense.shape[1])], 1)


def _catmull_rom(a, b, c, d):
    """The piece between b and c."""
    steps = [max(np.linalg.norm(q - p), 1e-9) ** 0.5 for p, q in ((a, b), (b, c), (c, d))]
    ta, tb, tc, td = np.cumsum([0] + steps)
    u = np.linspace(tb, tc, 24, endpoint=False)[:, None]

    def between(p, q, start, end):
        return p * (end - u) / (end - start) + q * (u - start) / (end - start)

    ab, bc, cd = between(a, b, ta, tb), between(b, c, tb, tc), between(c, d, tc, td)
    return between(between(ab, bc, ta, tc), between(bc, cd, tb, td), tb, tc)


class Filleted(NamedTuple):
    points: np.ndarray
    segments: list  # for each interval, the rank of the segment of the broken line it comes from
    divisions: list  # to be given to the next lines, for the same number of points


def fillet(points, radii, steps=6, longest=0.03, divisions=None):
    """Broken line (n, 2) with rounded corners, cut finely enough for the light stored in the vertices."""
    points = np.asarray(points, float)
    corners = []
    for i in range(1, len(points) - 1):
        before, after = points[i - 1] - points[i], points[i + 1] - points[i]
        reach = min(radii[i], 0.48 * np.linalg.norm(before), 0.48 * np.linalg.norm(after))
        start, end = points[i] + unit(before) * reach, points[i] + unit(after) * reach
        u = np.linspace(0, 1, steps)[:, None]
        corners.append((1 - u) ** 2 * start + 2 * u * (1 - u) * points[i] + u**2 * end)
    line, segments, used = [points[0]], [], []
    for i, corner in enumerate(corners + [points[-1:]]):
        origin = line[-1]
        count = divisions[i] if divisions else max(1, int(math.ceil(np.linalg.norm(corner[0] - origin) / longest)))
        used.append(count)
        for j in range(1, count + 1):
            line.append(origin + (corner[0] - origin) * j / count)
            segments.append(i)
        for j in range(1, len(corner)):
            line.append(corner[j])
            segments.append(i if j <= (len(corner) - 1) / 2 else i + 1)
    return Filleted(np.array(line), segments, used)


# ---------------------------------------------------------------- outlines
def circle(radius, count=12):
    angles = np.linspace(0, 2 * np.pi, count, endpoint=False)
    return np.c_[np.cos(angles) * radius, np.sin(angles) * radius]


def superellipse(width, height, power=4.0, count=24):
    """Between the ellipse (power 2) and the rectangle, which it approaches as the power grows."""
    angles = np.linspace(0, 2 * np.pi, count, endpoint=False)
    c, s = np.cos(angles), np.sin(angles)
    x = np.sign(c) * abs(c) ** (2 / power) * width / 2
    return np.c_[x, np.sign(s) * abs(s) ** (2 / power) * height / 2]


def rounded_rectangle(width, height, radius, per_corner=5):
    outline = []
    for side, top, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for angle in np.radians(np.linspace(start, start + 90, per_corner)):
            x = side * (width / 2 - radius) + math.cos(angle) * radius
            y = top * (height / 2 - radius) + math.sin(angle) * radius
            outline.append((x, y))
    return np.array(outline)


# ---------------------------------------------------------------- faces
def grid_faces(rows, columns, closed=True):
    """Quadrilaterals of a grid of points numbered row by row. closed: the last column joins the first."""
    return [
        (
            i * columns + j,
            i * columns + (j + 1) % columns,
            (i + 1) * columns + (j + 1) % columns,
            (i + 1) * columns + j,
        )
        for i in range(rows - 1)
        for j in range(columns if closed else columns - 1)
    ]


def end_faces(rows, columns):
    """Faces that close both ends of a grid closed on itself."""
    return [tuple(range(columns))[::-1], tuple(range((rows - 1) * columns, rows * columns))]
