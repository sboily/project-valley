"""The steering wheel and its column.

The wheel is drawn flat: x to the left, z up, y towards the driver, around its centre. Angles are measured from x to z.
"""

import math

import numpy as np

from workshop.cockpit.geometry import (
    Frame,
    circle,
    grid_faces,
    rounded_rectangle,
    smooth_curve,
    smoothstep,
    superellipse,
)
from workshop.cockpit.model import FIXED, STEERING, Stitch

TOWARDS_DRIVER = (0, 1, 0)
UP = (0, 0, 1)
BOTH_SIDES = (-1, 1)
HUB_DROP = -0.006  # the airbag sits a little below the centre (m)
STITCH = Stitch(step=0.0065, length=0.0046)


def direction(angle, y=0.0):
    return np.array([math.cos(angle), y, math.sin(angle)])


class Rim:
    """Line of the rim: distance to the centre and thickness at each angle."""

    COUNT = 144

    def __init__(self, wheel):
        self.angles = np.linspace(0, 2 * np.pi, self.COUNT, endpoint=False)
        self.degrees = np.degrees(self.angles)
        self.thickness = wheel.rim
        self.distances = np.full(self.COUNT, wheel.radius)
        for cut, side in ((wheel.flat_bottom, -1), (wheel.flat_top, 1)):
            if cut:
                flat = wheel.radius * (1 - cut) / np.maximum(np.sin(self.angles) * side, 1e-6)
                self.distances = np.minimum(self.distances, flat)
        if wheel.flat_bottom:  # corners of the flat part softened
            around = [np.roll(self.distances, -shift) for shift in range(-5, 6)]
            self.distances = np.mean(np.stack(around, 1), 1)
        bumps = [np.exp(-(((self.degrees - place + 180) % 360 - 180) ** 2) / 90.0) for place in (24, 156)]
        self.thumb_rests = sum(bumps) * wheel.thumb_rests

    def rank(self, degrees):
        return int(degrees / 360 * self.COUNT)


def steering_wheel(model, spec):
    wheel, trim = spec.steering_wheel, spec.trim
    rim = Rim(wheel)
    draw_rim(model, wheel, trim, rim)
    if trim.wheel_seam:
        rim_seams(model, wheel, trim, rim)
    for spoke in wheel.spokes:
        draw_spoke(model, wheel, rim, spoke)
    if wheel.cushion:
        airbag(model, wheel, trim)
    else:
        horn_button(model, wheel, trim)
    if wheel.controls:
        for side in BOTH_SIDES:
            controls(model, wheel, trim, side)
    if wheel.paddles:
        for side in BOTH_SIDES:
            paddle(model, wheel, side)


# ---------------------------------------------------------------- rim
def draw_rim(model, wheel, trim, rim):
    section = np.linspace(0, 2 * np.pi, 18, endpoint=False)
    vertices, materials = [], []
    for angle, distance, thumb in zip(rim.angles, rim.distances, rim.thumb_rests, strict=True):
        wide, deep = rim.thickness + thumb * 0.6, rim.thickness * 1.08 + thumb
        for t in section:
            place = direction(angle) * (distance + math.cos(t) * wide)
            vertices.append(place + np.array([0, math.sin(t) * deep, 0]))
    for degrees in rim.degrees:
        held = min(degrees, abs(degrees - 360), abs(degrees - 180)) < wheel.side
        material = trim.rim_side if held else trim.rim
        if wheel.mark and abs(degrees - 90) < 3.2:
            material = wheel.mark
        materials += [material] * len(section)
    faces = grid_faces(rim.COUNT + 1, len(section))
    faces = [tuple(k % len(vertices) for k in face) for face in faces]  # the last ring is the first one
    model.add("rim", vertices, faces, materials, node=STEERING, smooth=80)


def rim_seams(model, wheel, trim, rim):
    """Seam along the inside of the rim; rings where the material changes."""
    thickness = rim.thickness
    line = [
        direction(angle) * (distance - (thickness + thumb * 0.6) * 0.92) + np.array([0, thickness * 0.42, 0])
        for angle, distance, thumb in zip(rim.angles, rim.distances, rim.thumb_rests, strict=True)
    ]
    normals = [direction(angle) * (-1, 1, -1) + np.array([0, 0.45, 0]) for angle in rim.angles]
    model.stitches(line + line[:1], normals + normals[:1], trim.wheel_seam, STITCH, node=STEERING)
    if trim.rim == trim.rim_side:
        return
    for degrees in (wheel.side, 180 - wheel.side, 180 + wheel.side, 360 - wheel.side):
        rank = rim.rank(degrees)
        out = direction(rim.angles[rank])
        ring = [
            out * (rim.distances[rank] + math.cos(t) * (thickness + 0.0004))
            + np.array([0, math.sin(t) * (thickness * 1.08 + 0.0004), 0])
            for t in np.linspace(0, 2 * np.pi, 25)
        ]
        up = out + np.array([0, 0.001, 0])
        model.sweep("ring", ring, circle(0.0011, 6), "joint_black", up=up, capped=False, node=STEERING)


def draw_spoke(model, wheel, rim, spoke):
    out = direction(math.radians(spoke.angle))
    end = rim.distances[int(round(spoke.angle / 360 * rim.COUNT)) % rim.COUNT] - rim.thickness * 0.4
    path = smooth_curve(
        [
            out * 0.035 + np.array([0, wheel.recess, 0]),
            out * (end * 0.62) + np.array([0, wheel.recess * 0.75, 0]),
            out * (end * 0.86) + np.array([0, wheel.recess * 0.22, 0]),
            out * end,
        ],
        14,
    )

    def section(progress):
        widening = (spoke.width_at_rim - spoke.width_at_hub) * smoothstep(0, 0.8, progress)
        return superellipse(spoke.width_at_hub + widening, 0.0115, 4, 20)

    model.sweep("spoke", path, section, spoke.material, up=TOWARDS_DRIVER, node=STEERING, smooth=60)


# ---------------------------------------------------------------- hub
def airbag(model, wheel, trim):
    """Cushion, and an unbranded badge: a ring around a V upside down."""
    width, height = wheel.cushion
    count = 56
    outline = superellipse(1, 1, wheel.corner, count)
    profile = (  # size, height above the bottom of the recess
        (0.96, -0.006),
        (1.0, 0.004),
        (0.99, 0.012),
        (0.93, 0.0185),
        (0.80, 0.0225),
        (0.60, 0.025),
        (0.35, 0.0262),
        (0.12, 0.0266),
    )
    rings = [
        np.c_[
            outline[:, 0] * width * size,
            np.full(count, wheel.recess + out),
            outline[:, 1] * height * size + HUB_DROP,
        ]
        for size, out in profile
    ]
    last = (len(rings) - 1) * count
    faces = grid_faces(len(rings), count) + [tuple(range(last, last + count))]
    model.add("hub", np.concatenate(rings), faces, trim.hub, node=STEERING, smooth=80)
    frame = Frame((0, wheel.recess + 0.0262, HUB_DROP + 0.008), TOWARDS_DRIVER, UP)
    ring = [(0.0205, 0), (0.0205, 0.002), (0.0185, 0.0032), (0.0170, 0.0022)]
    model.lathe("badge", frame, ring, trim.collar, node=STEERING, smooth=40)
    model.lathe("badge_back", frame, [(0.0172, 0.002), (0.0001, 0.0024)], "gloss_black", node=STEERING)
    for foot in (-0.012, 0.012):
        line = [(foot - 0.0022, -0.009), (foot + 0.0022, -0.009), (0.0024, 0.010), (-0.0024, 0.010)]
        vertices = frame.lay(line, 0.0028)
        model.add("badge_line", vertices, [(0, 1, 2, 3)], trim.collar, node=STEERING, toward=(0, 9, 0))


def horn_button(model, wheel, trim):
    """Hub of an old steering wheel, with the button of the horn in its middle."""
    profile = [
        (0.040, -0.03),
        (0.040, 0.004),
        (0.034, 0.012),
        (0.030, 0.013),
        (0.0265, 0.010),
        (0.025, 0.016),
        (0.018, 0.022),
        (0.0001, 0.0245),
    ]
    materials = [trim.hub] * 3 + ["chrome"] * 2 + ["ivory_black"] * 2
    frame = Frame((0, wheel.recess, 0), TOWARDS_DRIVER, UP)
    model.lathe("hub", frame, profile, materials, node=STEERING, smooth=50)


# ---------------------------------------------------------------- controls
def controls(model, wheel, trim, side):
    """Rotary knob and its four symbols, on a spoke."""
    frame = Frame((side * (wheel.radius * 0.60), wheel.recess * 0.55, 0.002), (-side * 0.03, 1, 0), UP)
    plate = rounded_rectangle(0.040, 0.046, 0.011, 6)
    model.slab("controls", frame, plate, (-0.004, 0.0045), "gloss_black", node=STEERING, bevel=0.0014)
    knob = [(0.0085, 0), (0.0085, 0.003), (0.007, 0.004), (0.0001, 0.0043)]
    materials = [trim.collar, trim.collar, "plastic_2"]
    model.lathe("rotary", frame.shifted((0, 0, 0.0045)), knob, materials, count=28, node=STEERING, smooth=40)
    lying, upright = (0.0052, 0.0012, 0.0006), (0.0012, 0.0052, 0.0006)
    for x, y, size in ((0, 0.0155, lying), (0, -0.0155, lying), (0.0145, 0, upright), (-0.0145, 0, upright)):
        model.block("symbol", frame.shifted((x, y, 0.0048)), size, "bright", 0.0002, segments=1, node=STEERING)


def paddle(model, wheel, side):
    """Gear paddle behind the rim; larger when it is fixed to the column."""
    on_column = wheel.paddles == "column"
    outline = smooth_curve(
        [
            (0.055, -0.030),
            (0.125, -0.022),
            (0.150, 0.010),
            (0.150, 0.060),
            (0.135, 0.082),
            (0.112, 0.070),
            (0.100, 0.030),
            (0.060, 0.012),
        ],
        32,
        closed=True,
    ) * np.array([1.12, 1.15] if on_column else [0.98, 0.72])
    count = len(outline)
    vertices = [
        np.array([side * x, wheel.recess - 0.014 + (abs(x) - 0.06) * 0.06 - depth, z])
        for depth in (0, 0.003)
        for x, z in outline
    ]
    if on_column:
        vertices = [model.beside_steering_wheel(vertex) for vertex in vertices]
    faces = grid_faces(2, count) + [tuple(range(count)), tuple(range(count, 2 * count))[::-1]]
    node = FIXED if on_column else STEERING
    model.add("paddle", vertices, faces, "carbon", node=node, bevel=0.0009, segments=2)


# ---------------------------------------------------------------- column
def column(model, spec):
    wheel, trim = spec.steering_wheel, spec.trim
    at = model.beside_steering_wheel
    top = wheel.recess
    path = [
        at((0, top - 0.012, -0.004)),
        at((0, top - 0.05, -0.004)),
        at((0, top - 0.12, -0.008)),
        at((0, top - wheel.column_length, -0.01)),
    ]
    up = at((0, 0, 1)) - at((0, 0, 0))

    def shroud(progress):
        return superellipse(0.092 + 0.05 * progress, 0.078 + 0.03 * progress, 3.4, 28)

    model.sweep("shroud", smooth_curve(path, 14), shroud, trim.steering_column, up=up, smooth=60)
    if wheel.stalks:
        for side in BOTH_SIDES:
            stalk(model, wheel, trim, side)


def stalk(model, wheel, trim, side):
    """Lights and turn signals on one side, wipers on the other."""
    at, top = model.beside_steering_wheel, wheel.recess
    up = at((0, 0, 1)) - at((0, 0, 0))
    path = [
        at((side * 0.035, top - 0.040, 0.008)),
        at((side * 0.09, top - 0.036, 0.014)),
        at((side * 0.15, top - 0.026, 0.022)),
        at((side * 0.175, top - 0.022, 0.026)),
    ]

    def section(progress):
        swell = smoothstep(0.45, 0.8, progress)
        return superellipse(0.011 + 0.011 * swell, 0.010 + 0.004 * swell, 3, 14)

    model.sweep("stalk", smooth_curve(path, 18), section, "plastic", up=up, smooth=60)
    ring = [at((side * 0.148, top - 0.0265, 0.0215)), at((side * 0.153, top - 0.0258, 0.0222))]
    model.sweep("stalk_tip", ring, superellipse(0.0245, 0.0155, 3, 14), trim.collar, up=up)
