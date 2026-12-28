"""Inside of the bodywork: pillars, roof, rear window. It gives its main lines to the other parts."""

import math

import numpy as np

from workshop.cockpit.geometry import (
    Frame,
    circle,
    distances_along,
    smooth_curve,
    superellipse,
    unit,
)

ROOF_CORNER = 2  # rank of the point of the hoop where the roof starts
BOTH_SIDES = (-1, 1)


class BodyLines:
    """Base of the windscreen, hoop (pillar, then edge of the roof) and top of the doors, on the left side."""

    def __init__(self, spec):
        self.spec = spec
        self.windscreen_base = smooth_curve(spec.windscreen_base, 41)
        self.hoop = smooth_curve(spec.hoop, 60)
        along = distances_along(self.hoop)
        self.progress = along / along[-1]  # share of the hoop behind each of its points
        self.corner = int(np.argmin(np.linalg.norm(self.hoop - np.array(spec.hoop[ROOF_CORNER]), axis=1)))
        belt = np.array(spec.belt, float)
        self._belt = belt[np.argsort(belt[:, 2])]
        self.heart = np.array([0, spec.eye[1] - 0.1, spec.eye[2]])  # what the inside surfaces face

    def belt_at(self, z):
        """x and y of the top of the door. In front of the pillar, the trim dives under the bonnet."""
        dive = max(0.0, z - (self.windscreen_base[-1, 2] + 0.02)) * 1.3
        x, y = (float(np.interp(z, self._belt[:, 2], self._belt[:, k])) for k in (0, 1))
        return x, y - dive

    def windscreen_foot(self, x):
        """y and z of the base of the windscreen."""
        return tuple(float(np.interp(abs(x), self.windscreen_base[:, 0], self.windscreen_base[:, k])) for k in (1, 2))

    def hoop_width(self, progress):
        return float(np.interp(progress, [0, self.progress[self.corner], 1], self.spec.pillar_widths))

    def inwards(self, progress):
        """From the hoop towards the heart of the car."""
        ranks = np.linspace(0, 1, len(self.hoop))
        return self.heart - np.array([np.interp(progress, ranks, self.hoop[:, k]) for k in range(3)])

    def nearest_on_hoop(self, z):
        return self.hoop[int(np.argmin(abs(self.hoop[:, 2] - z)))]


# ---------------------------------------------------------------- roof
def roof(model, spec, body):
    hoops(model, spec, body)
    headliner(model, spec, body)
    if spec.sun_visor:
        sun_visors(model, spec, body)
    if spec.dome_light:
        dome_light(model, spec, body)
    if spec.roof_handles:
        roof_handles(model, spec, body)


def hoops(model, spec, body):
    """The two hoops and their rubber seal, on the side of the windows."""

    def section(progress):
        return superellipse(body.hoop_width(progress), 0.034, 3.2, 16)

    model.sweep("hoop", body.hoop, section, spec.trim.pillar, up=body.inwards, mirror=True, smooth=60)
    directions = np.gradient(body.hoop, axis=0)
    towards_roof = np.array(
        [unit(np.cross(d, body.inwards(p))) for d, p in zip(directions, body.progress, strict=True)]
    )
    distances = np.array([body.hoop_width(p) * 0.5 + 0.004 for p in body.progress])
    seal = body.hoop - towards_roof * distances[:, None]
    model.sweep("joint", seal, circle(0.008, 8), "rubber", mirror=True, smooth=60)


def headliner(model, spec, body):
    """Beam above the windscreen, then domed headliner between the two hoops."""
    corner = body.hoop[body.corner]
    across = np.linspace(-1, 1, 41)
    beam = np.array(
        [[x * corner[0], corner[1] + spec.dome * (1 - x * x), corner[2] + spec.reach * (1 - x * x)] for x in across]
    )
    section = superellipse(spec.header, 0.032, 3.2, 16)
    model.sweep("cross_beam", beam, section, spec.trim.pillar, up=(0, -1, -0.25), smooth=60)
    last = len(body.hoop) - 1
    lining = [
        [
            [
                x * body.hoop[i, 0],
                body.hoop[i, 1] + 0.006 + spec.dome * (1 - x**4),
                body.hoop[i, 2] + (spec.reach * (1 - x * x)) * (1 - (i - body.corner) / (last - body.corner)),
            ]
            for x in across
        ]
        for i in range(body.corner, last + 1)
    ]
    model.sheet("headliner", lining, spec.trim.headliner, toward=body.heart, smooth=80)


def sun_visors(model, spec, body):
    x, setback = spec.sun_visor
    _, y, z = body.hoop[body.corner]
    for side in BOTH_SIDES:
        frame = Frame((side * x, y + spec.dome * 0.75 - 0.018, z - setback), unit((0, -1, -0.12)), (0, 0, 1))
        model.block("sun_visor", frame, (0.32, 0.125, 0.014), spec.trim.headliner, 0.006)
        rod = [frame.at((0.155 * side, 0.055, 0.002)), frame.at((0.19 * side, 0.075, -0.02))]
        model.tube("rod", rod, 0.004, "plastic")


def dome_light(model, spec, body):
    """Two lamps and three buttons."""
    _, y, z = body.hoop[body.corner]
    frame = Frame((0, y + spec.dome - 0.012, z - 0.10), (0, -1, -0.05), (0, 0, 1))
    model.block("dome_light", frame, (0.13, 0.10, 0.02), "plastic", 0.008)
    for side in BOTH_SIDES:
        lamp = Frame(frame.at((side * 0.035, 0.012, 0.010)), (0, -1, 0), (0, 0, 1))
        model.block("lamp", lamp, (0.045, 0.05, 0.006), "lamp_glass", 0.003)
    for k in range(3):
        button = Frame(frame.at(((k - 1) * 0.03, -0.034, 0.010)), (0, -1, 0), (0, 0, 1))
        model.block("button", button, (0.02, 0.014, 0.007), "plastic_2", 0.003)


def roof_handles(model, spec, body):
    """Handles above the doors, next to the driver."""
    for side in BOTH_SIDES:
        middle = body.nearest_on_hoop(spec.eye[2] - 0.05) * np.array([side, 1, 1])
        out = unit((-side * 0.75, -0.55, 0))
        points = [
            middle + np.array([0, 0, z]) + out * distance
            for z, distance in ((0.11, 0.01), (0.09, 0.035), (0, 0.042), (-0.09, 0.035), (-0.11, 0.01))
        ]
        section = superellipse(0.022, 0.013, 3, 12)
        model.sweep("handle", smooth_curve(points, 20), section, "plastic_2", up=out, smooth=70)


# ---------------------------------------------------------------- rear
def rear(model, spec, body):
    """Middle pillars, rear window, parcel shelf and rear panels: what one sees when looking back."""
    middle_pillars(model, spec, body)
    rear_window_frame(model, spec, body)
    parcel_shelf(model, spec, body)
    quarter_panels(model, spec, body)


def middle_pillars(model, spec, body):
    for z, width in spec.middle_pillars:
        top, foot = body.nearest_on_hoop(z), z - 0.03
        x, y = body.belt_at(foot)
        middle = (top + np.array([x, y, foot])) / 2 + np.array([0.012, 0, 0])
        path = smooth_curve([top, middle, [x - 0.02, y - 0.06, foot]], 16)
        section = superellipse(width, 0.045, 3.2, 16)
        model.sweep("pillar", path, section, spec.trim.pillar, up=(-1, 0.2, 0), mirror=True, smooth=60)


def rear_window_frame(model, spec, body):
    top, bottom = np.array(spec.rear_window.top), np.array(spec.rear_window.bottom)
    left = smooth_curve(
        [
            [0, top[1] + 0.01, top[2]],
            [top[0] * 0.7, top[1] + 0.005, top[2]],
            top,
            bottom,
            [bottom[0] * 0.7, bottom[1], bottom[2]],
            [0, bottom[1], bottom[2] - 0.01],
        ],
        40,
    )
    outline = np.vstack([left, (left * np.array([-1, 1, 1]))[::-1][1:-1]])
    forwards = unit(np.cross(top - bottom, [1, 0, 0]))
    forwards = forwards if forwards[2] > 0 else -forwards
    profile = (-0.02, -0.02), (0.012, -0.03), (0.02, 0.02), (0.0, 0.09)  # out of the glass, away from its centre
    rings = [outline + forwards * out + (outline - outline.mean(0)) * away for out, away in profile]
    grid = np.stack(rings, 1).transpose(1, 0, 2)
    model.sheet("rear_window_frame", grid, spec.trim.pillar, closed=True, toward=body.heart, smooth=60)


def parcel_shelf(model, spec, body):
    """From the roof to the rear window, then the shelf; behind two seats, a trimmed bulkhead."""
    window, start = spec.rear_window, spec.rear_window.parcel_shelf
    roof_end = body.hoop[-1]
    across = np.linspace(-1, 1, 25)
    lining = [
        [[x * roof_end[0], roof_end[1] + 0.006 + spec.dome * (1 - x**4), roof_end[2]] for x in across],
        [[x * (window.top[0] + 0.03), window.top[1] + 0.03, window.top[2] + 0.01] for x in across],
    ]
    model.sheet("upper_back", lining, spec.trim.headliner, toward=body.heart, smooth=80)
    half_width, y = body.belt_at(start)
    y = y - 0.03
    shelf = [[[x * half_width, y, z] for x in across] for z in np.linspace(start, window.bottom[2] - 0.02, 6)]
    model.sheet("parcel_shelf", shelf, "carpet", toward=(0, 3, 0))
    if spec.seats.rear:
        return
    bulkhead = [
        [
            [x * half_width, h, start + 0.012 * math.sin(math.pi * (h - spec.floor) / (y - spec.floor)) ** 0.5]
            for x in across
        ]
        for h in np.linspace(spec.floor, y, 14)
    ]
    model.sheet("bulkhead", bulkhead, "carpet", toward=spec.eye, smooth=60)


def quarter_panels(model, spec, body):
    """Between the last side window and the rear window."""
    top, bottom = np.array(spec.rear_window.top), spec.rear_window.bottom
    start = spec.rear_window.parcel_shelf
    x, y = body.belt_at(start)
    back = np.linspace(0, 1, 9)[:, None]
    low = np.array([x, y - 0.03, start]) * (1 - back)
    low = low + np.array([bottom[0] + 0.03, bottom[1] - 0.03, bottom[2] - 0.02]) * back
    high = body.hoop[-1] * (1 - back) + (top + np.array([0.03, 0.03, 0.01])) * back
    grid = [low * (1 - t) + high * t for t in np.linspace(0, 1, 6)]
    model.sheet("quarter_panel", grid, spec.trim.pillar, toward=body.heart, mirror=True, smooth=60)
