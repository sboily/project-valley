"""The three mirrors and the wipers.

The glass faces the direction halfway between the eye of the driver and what it must show.
"""

import math

import numpy as np

from workshop.cockpit.geometry import (
    Frame,
    grid_faces,
    rounded_rectangle,
    smooth_curve,
    superellipse,
    unit,
)
from workshop.cockpit.model import FIXED, OUTSIDE, Glass

OUTSIDE_DOME = 0.35  # curvature of the outside glasses, which widens their view


def mirrors(model, spec):
    inside_mirror(model, spec)
    for side in (1, -1):
        outside_mirror(model, spec, side)


def aimed_frame(spec, place, view):
    """Frame of a glass where the eye of the driver sees in the direction of the view."""
    return Frame(place, unit(unit(np.array(spec.eye) - place) + unit(view)))


def inside_mirror(model, spec):
    drawing = spec.mirrors
    foot = np.array(drawing.foot)
    frame = aimed_frame(spec, np.array(drawing.center), (0, -0.015, -1))
    width, height = drawing.size
    outline = rounded_rectangle(width, height, height * 0.42, 9)
    profile = (0.55, -0.038), (0.85, -0.030), (0.98, -0.014), (1.0, -0.002), (0.985, 0.002), (0.955, 0.0015)
    vertices = np.vstack([frame.lay(outline * size, out) for size, out in profile])
    count = len(outline)
    faces = grid_faces(len(profile), count) + [tuple(range(count))]
    model.add("mirror_shell", vertices, faces, "plastic", smooth=70)
    glass(model, "mirror_glass", frame, outline * 0.955, 0.0014)
    stem = [frame.at((0, 0.0, -0.034)), frame.at((0, 0.02, -0.055)), foot]
    model.tube("mirror_stem", smooth_curve(stem, 10), 0.009, "plastic", count=12)
    ball = [(0.014, -0.01), (0.016, 0.0), (0.012, 0.01), (0.0001, 0.014)]
    model.lathe("ball_joint", Frame(frame.at((0, 0, -0.036)), -frame.front), ball, "plastic", count=24, smooth=60)
    base = Frame(foot, unit(foot - frame.at((0, 0, 0))))
    model.block("mirror_base", base, drawing.foot_size, "plastic", 0.008)


def outside_mirror(model, spec, side):
    """side: 1 on the left, -1 on the right."""
    drawing, trim = spec.mirrors, spec.trim
    place = np.array(drawing.outside) * np.array([side, 1, 1])
    width, height = drawing.outside_size
    frame = aimed_frame(spec, place, unit((side * 0.20, -0.04, -1)))
    outline = superellipse(1, 1, drawing.corner, 40)
    slant = 1 - 0.10 * (outline[:, 0] * -side + 0.5)  # lower towards the outside
    outline = np.c_[outline[:, 0] * width, outline[:, 1] * height * slant]
    depth = 0.085
    profile = (
        (0.30, depth),
        (0.62, depth * 0.93),
        (0.86, depth * 0.70),
        (0.98, depth * 0.35),
        (1.03, 0.012),
        (1.035, -0.004),
        (1.0, -0.009),
        (0.965, -0.006),
        (0.95, 0.002),
    )
    # the shell stretches along the car, not along the axis of the glass
    vertices = np.vstack([frame.lay(outline * size) + np.array([0, 0, forward]) for size, forward in profile])
    count = len(outline)
    faces = grid_faces(len(profile), count) + [tuple(range(count))]
    shell = [trim.mirror_shell if i < 5 else "plastic" for i in range(len(profile) - 1) for _ in range(count)]
    model.add("outside_shell", vertices, faces, shell + [trim.mirror_shell], smooth=60, node=OUTSIDE)
    glass(model, "mirror_glass_outside", frame, outline * 0.955, 0.001, OUTSIDE_DOME, OUTSIDE)
    mount = np.array(drawing.mount_point) * np.array([side, 1, 1])
    start = place + np.array([-side * width * 0.30, -height * 0.30, depth * 0.35])
    middle = place * 0.5 + mount * 0.5 + np.array([0, -height * 0.34, depth * 0.3])

    def section(progress):
        return superellipse(0.055 + 0.035 * progress, 0.020 + 0.006 * progress, 3, 18)

    model.sweep("mirror_arm", smooth_curve([start, middle, mount], 12), section, "plastic", smooth=60, node=OUTSIDE)


def glass(model, name, frame, outline, height, dome=0.0, node=FIXED):
    """Glass with enough vertices to carry the normals of a domed surface (see export.py)."""
    rings = [outline * size for size in (0.25, 0.5, 0.72, 0.88, 0.97, 1.0)]
    count = len(outline)
    vertices = frame.lay(np.vstack([[(0, 0)], *rings]), height)
    faces = [(0, 1 + j, 1 + (j + 1) % count) for j in range(count)]
    faces += [(1 + a, 1 + d, 1 + c, 1 + b) for a, b, c, d in grid_faces(len(rings), count)]
    part = model.add(name, vertices, faces, "mirror", node=node, toward=frame.at((0, 0, 1)))
    part.glass = Glass(frame, dome)


def wipers(model, spec, body):
    """Two wipers lying at the foot of the windscreen."""

    def at(x, forward, above):
        y, z = body.windscreen_foot(x)
        return np.array([x, y + above, z + forward])

    for foot, end in spec.wipers:
        length = end - foot
        way = np.sign(length)
        arm = [at(foot, 0.050, 0.000), at(foot + way * 0.10, 0.045, 0.022), at(foot + length * 0.55, 0.030, 0.034)]

        def section(progress):
            return superellipse(0.016 - 0.007 * progress, 0.008, 3, 10)

        model.sweep("wiper_arm", smooth_curve(arm, 14), section, "plastic", node=OUTSIDE, smooth=60)
        blade = [
            at(x, 0.028 + 0.01 * math.sin((x - foot) / length * np.pi), 0.026)
            for x in np.linspace(foot + way * 0.04, end, 18)
        ]
        model.sweep("wiper_blade", blade, superellipse(0.010, 0.018, 3, 10), "rubber", node=OUTSIDE, smooth=60)
