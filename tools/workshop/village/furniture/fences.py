"""Fences, low walls and rails, drawn from post to post along points."""

import numpy as np

from workshop.village.drawing.colours import (
    BLACK,
    CONCRETE,
    OLD_WOOD,
    STAINLESS,
    STONE,
    WROUGHT_IRON,
    linear,
)
from workshop.village.drawing.outlines import hanging
from workshop.village.drawing.panel import Panel


class Section(Panel):
    """From one post to the next; slope: rise of the ground, per metre; rank: number of the section in the fence."""

    def __init__(self, mesh, ends, altitudes, rank):
        super().__init__(mesh, *ends, altitudes[0])
        self.slope = (altitudes[1] - altitudes[0]) / self.length
        self.rank = rank

    def rail(self, material, v, height, d, colour):
        """Bar that follows the ground, from one end to the other; d: (back, front)."""
        length, end, (back, front) = self.length, v + self.slope * self.length, d
        for corners in (
            [(0, v, front), (length, end, front), (length, end + height, front), (0, v + height, front)],
            [(length, end, back), (0, v, back), (0, v + height, back), (length, end + height, back)],
            [
                (0, v + height, front),
                (length, end + height, front),
                (length, end + height, back),
                (0, v + height, back),
            ],
        ):
            self.quad(material, corners, colour)


# ---------------------------------------------------------------- village
def _stone_base(section, height):
    section.rail("v_stone", -0.5, height + 0.5, (-0.2, 0.2), STONE)
    section.rail("v_plaster", height, 0.07, (-0.24, 0.24), STONE * 0.85)


def _pickets(section, low, height, rng):
    for v in (0.22, height - 0.28):
        section.rail("v_wood", low + v, 0.09, (-0.03, 0.02), OLD_WOOD * 0.85)
    post = (-0.06, 0.06), (low - 0.2, low + height + 0.12), (-0.08, 0.05)
    section.box("v_wood", *post, OLD_WOOD * 0.8, True, "flrkt")
    for u in np.arange(0.13, section.length - 0.03, 0.155):
        colour = OLD_WOOD * rng.uniform(0.8, 1.12)
        bottom = low + section.slope * u + 0.06
        top = bottom + (height - 0.08 + rng.uniform(-0.04, 0.05))
        a, b, d = u - 0.045, u + 0.045, 0.045
        section.box("v_wood", (a, b), (bottom, top), (0.02, d), colour, True, "fk")
        section.quad("v_wood", [(a, top, d), (b, top, d), (u, top + 0.06, d), (u, top + 0.06, d)], colour)


def _low_wall(section, rng):
    _stone_base(section, 0.7)


def _picket_fence(section, rng):
    _pickets(section, 0.0, 1.05, rng)


def _wood_wall(section, rng):
    _stone_base(section, 0.55)
    _pickets(section, 0.55, 0.85, rng)


def _railings(section, rng):
    low = 0.55
    _stone_base(section, low)
    for v in (0.1, 1.0):
        section.rail("light_pole", low + v, 0.03, (-0.015, 0.015), WROUGHT_IRON)
    for u in np.arange(0.06, section.length, 0.13):
        foot = low + section.slope * u
        bar = (u - 0.008, u + 0.008), (foot + 0.1, foot + 1.15), (-0.008, 0.008)
        section.box("light_pole", *bar, WROUGHT_IRON, True, "flrk")


def _log_rail(section, rng):
    wood = linear("8a7a62")
    section.rail("v_wood", 0.52, 0.15, (-0.075, 0.075), wood)
    section.box("v_wood", (-0.09, 0.09), (-0.9, 0.74), (-0.2, -0.04), wood * 0.85, True, "flrkt")


def _seat_wall(section, rng):
    wood = linear("9a6a3c")
    for v, shade in ((0.12, 0.9), (0.34, 1.0), (0.56, 1.05)):
        section.rail("v_wood", v, 0.19, (-0.1, 0.1), wood * shade)
    section.box("v_wood", (-0.12, 0.12), (0, 0.85), (-0.14, 0.14), wood * 0.8, True, "flrkt")


# ---------------------------------------------------------------- petrol stations, depots
def _wire_fence(colour, base=None, high=False):
    """base: None, "stone" or "concrete"."""

    def draw(section, rng):
        low, length = 0.0, section.length
        height = 1.75 if high else 1.05
        if base == "stone":
            low = 0.55
            section.rail("v_stone", -0.5, 1.05, (-0.2, 0.2), STONE)
            section.rail("v_plaster", low, 0.06, (-0.23, 0.23), STONE * 0.85)
        elif base == "concrete":
            low = 0.45
            section.rail("v_plaster", -0.5, 0.95, (-0.09, 0.09), CONCRETE)
        end = low + section.slope * length
        mesh = [(0, low + 0.04, 0), (length, end + 0.04, 0), (length, end + height, 0), (0, low + height, 0)]
        section.quad("v_fence", mesh, colour, [(0, 0), (length, 0), (length, height), (0, height)])
        post = (-0.03, 0.03), (low - 0.1, low + height + 0.06), (-0.03, 0.03)
        section.box("v_lacquer", *post, colour, sides="flrtk")

    return draw


def _hoarding(section, rng):
    """Horizontal and vertical slats, in alternate panels, on a low concrete wall."""
    wood = linear("6a5a4a")
    section.rail("v_plaster", -0.5, 0.95, (-0.08, 0.08), CONCRETE * 0.9)
    section.box("v_wood", (-0.07, 0.07), (-0.2, 2.35), (-0.09, 0.09), wood * 0.8, True, "flrtk")
    shades = np.random.default_rng(section.rank + 7)
    if section.rank % 3 == 1:
        for u in np.arange(0.14, section.length - 0.1, 0.17):
            v = 0.5 + section.slope * u
            slat = (u - 0.05, u + 0.05), (v, v + 1.75), (-0.02, 0.02)
            section.box("v_wood", *slat, wood * shades.uniform(0.85, 1.12), True, "fk")
    else:
        for k in range(10):
            section.rail("v_wood", 0.5 + k * 0.175, 0.115, (-0.02, 0.02), wood * shades.uniform(0.85, 1.12))
    section.rail("v_wood", 2.24, 0.06, (-0.06, 0.06), wood * 0.9)


def _privacy_screen(section, rng):
    """Solid panels, dark green."""
    section.rail("v_metal", -0.1, 1.75, (-0.025, 0.025), linear("2b3a34"))
    section.box("v_lacquer", (-0.04, 0.04), (-0.2, 1.75), (-0.05, 0.05), BLACK, sides="flrtk")
    section.rail("v_lacquer", 1.63, 0.05, (-0.04, 0.04), BLACK * 2)


def _wooden_guardrail(section, rng):
    section.rail("v_wood", 0.45, 0.2, (-0.1, 0.1), linear("8a7a62"))
    section.box("v_wood", (-0.08, 0.08), (-0.5, 0.6), (-0.24, -0.08), linear("6f6250"), True, "flrtk")


def _lane_divider(section, rng):
    """Low concrete walls in a row, at the foot of the cliff; their profile is wider at the bottom."""
    length, end = section.length, section.slope * section.length
    front = ((0, 0.3), (0.28, 0.16), (0.82, 0.09), (0.82, -0.09))
    faces = [
        [(0, v0, d0), (length, end + v0, d0), (length, end + v1, d1), (0, v1, d1)]
        for (v0, d0), (v1, d1) in zip(front[:-1], front[1:], strict=True)
    ]
    faces.append([(length, end - 0.1, -0.3), (0, -0.1, -0.3), (0, 0.82, -0.09), (length, end + 0.82, -0.09)])
    for face in faces:
        section.quad("v_plaster", face, CONCRETE * (0.95 if section.rank % 2 else 1.02))


def _chain(section, rng):
    section.box("v_wood", (-0.05, 0.05), (-0.2, 0.85), (-0.05, 0.05), linear("6a5a4a"), True, "flrtk")
    end = section.slope * section.length + 0.75
    links = hanging(section.point(0, 0.75, 0), section.point(section.length, end, 0), 0.16)
    section.mesh.rod(links, 0.014, linear("a89a7a"), 4)


KINDS = {
    "low_wall": _low_wall,
    "wood_wall": _wood_wall,
    "railings": _railings,
    "picket_fence": _picket_fence,
    "log_rail": _log_rail,
    "seat_wall": _seat_wall,
    "hoarding": _hoarding,
    "privacy_screen": _privacy_screen,
    "wooden_guardrail": _wooden_guardrail,
    "lane_divider": _lane_divider,
    "chain": _chain,
}
WIRES = {"green": linear("1f4a33"), "white": linear("dcdcd6"), "black": BLACK, "grey": STAINLESS}


def _drawing(kind):
    """kind: one of KINDS, or fence-colour[-stone|-concrete][-high] for a wire fence."""
    if kind in KINDS:
        return KINDS[kind]
    _, colour, *options = kind.split("-")
    base = next((option for option in options if option in ("stone", "concrete")), None)
    return _wire_fence(WIRES[colour], base, "high" in options)


def fence(mesh, points, altitudes, kind, rng):
    """points: (n, 2), one post each."""
    draw = _drawing(kind)
    for rank in range(len(points) - 1):
        draw(Section(mesh, points[rank : rank + 2], altitudes[rank : rank + 2], rank), rng)
