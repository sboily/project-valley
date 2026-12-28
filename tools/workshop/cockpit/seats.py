"""The seats: base, backrest, headrest, seams."""

from dataclasses import dataclass

import numpy as np

from workshop.cockpit.geometry import smooth_curve, smoothstep, superellipse, unit
from workshop.cockpit.model import Stitch

ACROSS = np.linspace(-1, 1, 25)  # points of the upper side of a cushion
SOFT_PART = 0.52  # share of the width covered by the material of the middle
STITCH = Stitch(step=0.012, length=0.008, radius=0.0009)
LEANING_BACK = (0, 0.2, 1)


@dataclass
class Place:
    """Where a seat goes: z is the front of the backrest, at the height of the hips."""

    x: float
    z: float
    half_width: float = 0.255
    rear: bool = False


def seats(model, spec):
    layout = spec.seats
    if layout.bench:
        seat(model, spec, Place(0, layout.z, layout.bench))
        return
    for x, z in layout.passengers:
        seat(model, spec, Place(x, z, 0.25))
    for x in layout.x:
        seat(model, spec, Place(x, layout.z))
    if layout.rear:
        for x in (-0.33, 0.33):
            seat(model, spec, Place(x, layout.rear, 0.30, rear=True))


def cushion_section(thickness, bolster, half_width):
    """Section of a cushion: hollow in the middle, bolsters on the sides."""
    side = abs(ACROSS)
    edge = 1 + thickness / 2 / max(bolster, 0.02) * 0.7
    swell = bolster * (smoothstep(0.50, 0.80, side) - smoothstep(0.86, 1.0, side) * edge)
    swell = swell + 0.006 * np.cos(ACROSS * np.pi * 2.0) * (side < 0.5)
    above = np.c_[ACROSS * half_width, swell + thickness / 2]
    below = np.c_[ACROSS[::-1] * half_width * 0.93, -thickness / 2 + 0.02 * side[::-1] ** 4]
    return np.vstack([above, below])


def seat(model, spec, place):
    layout, trim = spec.seats, spec.trim
    bolster = 0.0 if place.rear else layout.bolster
    middle = [trim.seat if abs(x) < SOFT_PART else trim.seat_side for x in ACROSS[:-1]]
    materials = middle + [trim.seat_side] * (len(ACROSS) + 1)
    seat_base(model, layout.y, place, bolster, materials)
    spine = backrest(model, layout, place, bolster, materials)
    if not layout.bench:
        headrest(model, spine[-1], trim.seat_side)
    if trim.seam:
        backrest_seams(model, spine, place.half_width, trim.seam)


def seat_base(model, y, place, bolster, materials):
    x, z = place.x, place.z
    path = smooth_curve(
        [
            [x, y - 0.06, z - 0.02],
            [x, y - 0.055, z + 0.12],
            [x, y - 0.035, z + 0.34],
            [x, y - 0.035, z + 0.46],
            [x, y - 0.075, z + 0.505],
        ],
        22,
    )

    def section(progress):
        return cushion_section(
            0.115 - 0.03 * smoothstep(0.8, 1, progress),
            bolster * 0.8 * (1 - smoothstep(0.75, 1, progress)),
            place.half_width * (1 - 0.03 * progress),
        )

    model.sweep("seat_base", path, section, materials, smooth=70)


def backrest(model, layout, place, bolster, materials):
    """Returns the line of its middle, from the hips to the shoulders."""
    x, y, z = place.x, layout.y, place.z
    height = layout.backrest * (0.86 if place.rear else 1)
    spine = smooth_curve(
        [
            [x, y - 0.05, z - 0.03],
            [x, y + 0.12, z - 0.055],
            [x, y + height * 0.55, z - 0.115],
            [x, y + height * 0.86, z - 0.185],
            [x, y + height, z - 0.225],
        ],
        28,
    )

    def section(progress):
        return cushion_section(
            0.11 - 0.045 * smoothstep(0.75, 1, progress),
            bolster * (1 - 0.5 * smoothstep(0.7, 1, progress)) * smoothstep(-0.05, 0.12, progress),
            place.half_width * shoulders(progress),
        )

    model.sweep("backrest", spine, section, materials, up=LEANING_BACK, smooth=70)
    return spine


def shoulders(progress):
    """The backrest narrows towards its top."""
    return 1.0 - 0.16 * smoothstep(0.55, 1, progress)


def headrest(model, top, material):
    path = [top + np.array(p) for p in ((0, 0.015, -0.005), (0, 0.05, 0.005), (0, 0.13, -0.012), (0, 0.175, -0.03))]

    def section(progress):
        end = abs(progress * 2 - 1)
        return superellipse(0.25 * (1 - 0.18 * end**3), 0.075 * (1 - 0.45 * end**4), 3, 26)

    model.sweep("headrest", smooth_curve(path, 14), section, material, up=LEANING_BACK, smooth=75)
    for x in (-0.05, 0.05):
        rod = [top + np.array([x, -0.05, 0.0]), top + np.array([x, 0.05, 0.0])]
        model.tube("headrest_rod", rod, 0.006, "chrome", count=8)


def backrest_seams(model, spine, half_width, material):
    """On each side of the soft part."""
    for side in (-1, 1):
        line = []
        for rank, point in enumerate(spine):
            progress = rank / 27
            across = side * SOFT_PART * half_width * shoulders(progress)
            above = 0.11 / 2 - 0.045 / 2 * smoothstep(0.75, 1, progress) + 0.004
            line.append(point + np.array([across, 0, 0]) + unit(LEANING_BACK) * above)
        model.stitches(line[3:-2], LEANING_BACK, material, STITCH)
