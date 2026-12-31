"""The sculptures of the roundabouts, and the red cabin that also hangs beside the road before Le Monêtier.

Each function draws one of them at a Stand and returns the boxes that stop the cars, see furniture/spot.py.
"""

from collections.abc import Callable
from dataclasses import dataclass

import numpy as np
import shapely

from workshop.roundabouts.solids import ball_of_flowers, boulder, limb, loft, ribbon, sheet, turned, write
from workshop.village.drawing.colours import GLASS, LEAF, STONE, linear
from workshop.village.drawing.mesh import MeshBuilder
from workshop.village.drawing.panel import axes
from workshop.village.furniture.spot import Box, Spot

PINK, RED, WHITE, YELLOW = linear("d8487a"), linear("c0202c"), linear("eeeae4"), linear("e8b52a")
CABIN_RED, CREAM, IRON = linear("c4231d"), linear("e9dfc0"), linear("1d1e20")
FADED = linear("b9b7ab")  # panes that the sun has bleached
BLADE = linear("e4e6e6")
BRONZE_GREEN = linear("3f6a55")
RIBBON = linear("e2591c")
CLAY = linear("8a5644")
LETTERS = 0.7  # on the horns (m)
CART = linear("a5331f")


@dataclass
class Stand:
    """Where a sculpture stands. ground: altitude of the lawn at (east, north), counted from the centre."""

    mesh: MeshBuilder
    centre: np.ndarray
    heading: float
    ground: Callable
    rng: np.random.Generator

    def place(self, east, north, height=0.0):
        """Height above the ground there."""
        return np.array([self.centre[0] + east, self.centre[1] + north, self.ground(east, north) + height])

    def level(self, points, base):
        """Points given as (east, north, height above the altitude `base`)."""
        return np.asarray(points, float) + [*self.centre, base]

    def spot(self, east=0.0, north=0.0, heading=None):
        place = self.place(east, north)
        return Spot(self.mesh, place[:2], self.heading if heading is None else heading, place[2])


# ---------------------------------------------------------------- the horns and the cabin, Saint-Chaffrey
def _blade(stand, path, widths, thickness, text_on):
    """Curved blade in a plane that runs north-south; path: (north, height). text_on: 1, its eastern face; -1, the
    western one."""
    path = np.asarray(path, float)
    share = np.r_[0, np.cumsum(np.hypot(*np.diff(path, axis=0).T))]
    length = share[-1]
    t = np.linspace(0, 1, 28)
    line = np.stack([np.interp(t * length, share, path[:, k]) for k in (0, 1)], 1)
    for _ in range(3):  # rounds the corners off
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
    tangent = np.gradient(line, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
    across = np.c_[-tangent[:, 1], tangent[:, 0]]
    half = np.interp(t, *np.transpose(widths))[:, None] / 2
    depth = np.interp(t, (0, 1), thickness) / 2
    base = stand.place(-2.0, path[0, 0])[2] - 0.3
    corners = ((1, -1), (-1, -1), (-1, 1), (1, 1))  # east or west, south or north for a blade that goes straight up
    rings = [stand.level(np.c_[-2.0 + depth * east, line + across * half * edge], base) for east, edge in corners]
    loft(stand.mesh, "v_lacquer", np.stack(rings, 1), BLADE)

    def on_blade(points):
        """Letters that climb along the blade."""
        s = (points[:, 0] + 0.42 * length) / length
        middle = np.stack([np.interp(s, t, line[:, k]) for k in (0, 1)], 1)
        side = np.stack([np.interp(s, t, across[:, k]) for k in (0, 1)], 1)
        up = points[:, 1:] - LETTERS * 0.45
        # seen from the east the north is on the right: the top of the letters is towards the south
        flat = middle + side * up * np.sign(across[0, 0]) * -text_on
        east = -2.0 + (np.interp(s, t, depth) + 0.02) * text_on
        return stand.level(np.c_[east, flat], base)

    write(stand.mesh, "v_lacquer", "Serre Chevalier", LETTERS, on_blade, CABIN_RED)
    return line + [0, base - stand.place(0, 0)[2]]


def horns(stand):
    """Two white horns that lean on each other, the cable that comes down from the tip of the taller one, and its
    cabin."""
    tall = ((-7.5, 0), (-7.6, 3), (-8.0, 5.4), (-9.6, 8.4), (-11.6, 10.8), (-14.0, 12.6), (-16.6, 14.0))
    short = ((-14.2, 0), (-13.8, 2.4), (-12.9, 4.6), (-11.6, 6.6), (-10.1, 8.3))
    tip = _blade(stand, tall, ((0, 1.75), (0.5, 1.25), (1, 0.12)), (0.55, 0.16), -1)[-1]
    _blade(stand, short, ((0, 1.35), (0.6, 0.95), (1, 0.3)), (0.45, 0.2), 1)
    top = stand.place(0, 0, tip[1]) * [1, 0, 1] + [-2.0, stand.centre[1] + tip[0], 0]
    trolley = stand.place(-1.4, -3.4, 5.5)
    anchor = stand.place(-0.7, 12.8, 0.5)
    stand.mesh.rod([anchor, trolley, top], 0.028, IRON)
    stand.mesh.block("v_plaster", anchor[:2], np.array([1.0, 0]), (0.5, 0.4), (anchor[2] - 0.9, anchor[2] + 0.1), STONE)
    slope = (top - anchor) / np.linalg.norm(top - anchor)
    for side in (-0.14, 0.14):  # the trolley: two cheeks and their pulleys
        shift = np.array([side, 0, 0])
        limb(
            stand.mesh,
            "v_lacquer",
            [trolley + shift + slope * d + [0, 0, 0.06 * (1 - abs(d))] for d in (-1.7, -0.9, 0, 0.9, 1.7)],
            [(0.04, 0.08), (0.05, 0.17), (0.05, 0.24), (0.05, 0.17), (0.04, 0.08)],
            IRON,
            8,
        )
    for d in (-1.5, -1.0, -0.5, 0.5, 1.0, 1.5):
        middle = trolley + slope * d
        stand.mesh.tube("v_lacquer", middle - [0.12, 0, 0], middle + [0.12, 0, 0], 0.13, IRON, 10)
    roof = trolley - [0, 0, 1.75]
    for d in (-0.45, 0.45):
        stand.mesh.rod([trolley - [0, 0, 0.1], roof + [0, d, 0]], 0.045, IRON)
    stand.mesh.rod([roof + [0, -0.5, 0.02], roof + [0, 0.5, 0.02]], 0.05, IRON)
    cabin(stand.mesh, roof - [0, 0, 2.15], 90, CabinLook())
    for d in np.linspace(-0.95, 0.95, 5):
        middle = roof + [0, d, -2.35]
        ball_of_flowers(stand.mesh, middle, (0.34, 0.2), ([WHITE, WHITE, PINK], LEAF), stand.rng, 60)
    stand.mesh.obstacles += stand.spot(-2.0, -7.6, 0).obstacles([Box(0.35, 0.95, 3.0)])
    stand.mesh.obstacles += stand.spot(-2.0, -14.1, 0).obstacles([Box(0.3, 0.75, 3.0)])


@dataclass(frozen=True)
class CabinLook:
    length: float = 2.35
    width: float = 1.75
    height: float = 2.1
    corner: float = 0.28  # cut off (m)
    roof: np.ndarray = None
    lines: tuple = ()  # written in the middle of its long sides
    panes: tuple = (0.42, 0.84)  # bottom and top of the windows, as shares of its height


def _turn(a, b):
    """Positive when b is on the left of a, seen from above."""
    return a[0] * b[1] - a[1] * b[0]


def cabin(mesh, foot, heading, look):
    """Old red cabin of a cable car, with cream windows; foot: middle of its floor."""
    along, outward = axes(heading)
    length, width, cut = look.length / 2, look.width / 2, look.corner
    corners = np.array(
        [
            (length - cut, width),
            (-length + cut, width),
            (-length, width - cut),
            (-length, -width + cut),
            (-length + cut, -width),
            (length - cut, -width),
            (length, -width + cut),
            (length, width - cut),
        ]
    )
    # seen from above, `along` is on the left of `outward`: the corners are listed clockwise and read backwards
    plan = foot[:2] + corners[:, :1] * along + corners[:, 1:] * outward
    if _turn(plan[1] - plan[0], plan[2] - plan[1]) < 0:
        plan, corners = plan[::-1], corners[::-1]
    bottom, top = foot[2], foot[2] + look.height
    roof = CABIN_RED * 0.9 if look.roof is None else look.roof
    levels = ((0.94, bottom, CABIN_RED), (1.0, bottom + 0.12, CABIN_RED), (1.0, top - 0.12, roof), (0.9, top, roof))
    for (low, a, colour), (high, b, _) in zip(levels[:-1], levels[1:], strict=True):
        for k in range(8):
            i, j = plan[k] - foot[:2], plan[(k + 1) % 8] - foot[:2]
            side = np.hypot(*(j - i))
            quad = [
                [*(foot[:2] + i * low), a],
                [*(foot[:2] + j * low), a],
                [*(foot[:2] + j * high), b],
                [*(foot[:2] + i * high), b],
            ]
            mesh.quad("v_lacquer", quad, [(0, 0), (side, 0), (side, b - a), (0, b - a)], colour)
    for level, colour, reverse in ((top, roof, False), (bottom, CABIN_RED * 0.5, True)):
        inner = foot[:2] + (plan - foot[:2]) * (0.94 if reverse else 0.9)
        fan = shapely.Polygon(inner)
        mesh.slab("v_lacquer", fan, (level - 0.01, level + 0.01), colour)
    for side in (1, -1):
        _cabin_side(mesh, foot, along * side, outward * side, look, look.length - 2 * cut, width)
        _cabin_window(mesh, foot, outward * side, along * side, (0.0, look.width - 2 * cut - 0.2), length, look)
    return plan


def _cabin_window(mesh, foot, along, outward, place, distance, look):
    """Pane in its cream frame; place: middle and width, along the side. The panes of a cabin that no longer runs are
    faded: nothing lights them at night."""
    middle, width = place
    low, high = (foot[2] + share * look.height for share in look.panes)
    pane = ("v_lacquer", FADED) if look.lines else ("v_glass", GLASS)
    for grow, depth, material, colour in ((0.07, 0.015, "v_lacquer", CREAM), (0.0, 0.03, *pane)):
        a = foot[:2] + outward * (distance + depth) + along * (middle - width / 2 - grow)
        b = foot[:2] + outward * (distance + depth) + along * (middle + width / 2 + grow)
        corners = [[*a, low - grow], [*b, low - grow], [*b, high + grow], [*a, high + grow]]
        if _turn(b - a, outward) > 0:  # seen from outside, the corners turn the other way
            corners = [corners[k] for k in (1, 0, 3, 2)]
        mesh.quad(material, corners, [(0, 0), (width, 0), (width, 1), (0, 1)], colour)


def _cabin_side(mesh, foot, along, outward, look, flat, distance):
    """Long side: a window at each end, seams of the door, and the text between them when there is one."""
    third = flat / 3
    door, windows, width = third / 2, (-third, 0, third), third - 0.22
    if look.lines:
        door, windows, width = flat * 0.25, (-flat * 0.385, flat * 0.385), flat * 0.17
    for middle in windows:
        _cabin_window(mesh, foot, along, outward, (middle, width), distance, look)
    for u in (-door, door):
        start = foot + [*(outward * (distance + 0.008) + along * u), 0.1]
        mesh.rod([start, start + [0, 0, look.height - 0.3]], 0.014, IRON, 4)
    right = np.array([outward[1], -outward[0]]) * -1  # towards the right of the person who looks at this side
    for k, line in enumerate(look.lines):
        level = foot[2] + look.height * 0.7 - k * 0.18

        def on_side(points, level=level):
            flat_place = foot[:2] + outward * (distance + 0.02) + points[:, :1] * right
            return np.c_[flat_place, level + points[:, 1]]

        write(mesh, "v_lacquer", line, 0.12, on_side, WHITE)


# ---------------------------------------------------------------- the giant bouquet, Chantemerle
STEMS = (  # bearing (degrees), distance of the flower (m), its height (m)
    (285, 2.6, 7.3),
    (330, 2.0, 6.2),
    (25, 1.4, 7.8),
    (75, 2.8, 6.9),
    (140, 2.4, 7.4),
    (190, 1.7, 6.0),
    (235, 2.5, 5.3),
)


def bouquet(stand):
    """Green stems tied together that open under baskets of real flowers, with large metal leaves."""
    base = stand.place(0, 0)[2]
    for k, (bearing, reach, height) in enumerate(STEMS):
        a = np.radians(bearing)
        out = np.array([np.sin(a), np.cos(a)])
        path = [
            (0.24, -0.3),
            (0.24, 1.4),
            (0.26, 2.6),
            (reach * 0.42, 3.9),
            (reach * 0.82, height - 0.9),
            (reach, height),
        ]
        line = np.array([[*(out * r), h] for r, h in path])
        fine = np.linspace(0, len(line) - 1, 16)
        line = np.stack([np.interp(fine, np.arange(len(line)), line[:, i]) for i in range(3)], 1)
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
        limb(stand.mesh, "v_lacquer", stand.level(line, base), np.linspace(0.085, 0.05, 16), BRONZE_GREEN, 7)
        head = stand.level([[*(out * reach), height]], base)[0]
        turned(
            stand.mesh,
            "v_lacquer",
            head,
            [(0.08, head[2] - 0.25), (0.42, head[2] - 0.05), (0.62, head[2] + 0.22)],
            BRONZE_GREEN * 1.2,
            10,
        )
        colours = [PINK, PINK, RED, YELLOW] if k % 2 else [PINK, RED, RED, linear("e07a95")]
        ball_of_flowers(stand.mesh, head + [0, 0, 0.32], (0.78, 0.5), (colours, LEAF), stand.rng, 190)
        _leaf(stand, base, a + 0.7, 0.34 + 0.18 * (k % 3), 3.1 + 0.45 * k)
    stand.mesh.obstacles += stand.spot().obstacles([Box(0.4, 0.4, 3.0)])


def _leaf(stand, base, bearing, reach, height):
    """Metal leaf folded along its middle."""
    out = np.array([np.sin(bearing), np.cos(bearing)])
    side = np.array([-out[1], out[0]])
    share = np.linspace(0, 1, 7)
    middle = np.c_[out * (reach + 1.25 * share[:, None]), height + 0.75 * np.sin(share * 2.2)]
    half = 0.44 * np.sin(np.pi * share**0.8)
    for s in (1, -1):
        edge = middle + np.c_[side * (half * s)[:, None], half * 0.45]
        ribbon(stand.mesh, "v_lacquer", stand.level(middle, base), stand.level(edge, base), BRONZE_GREEN * 0.85)


def ribbons(stand):
    """Six orange metal strips that wave around the bouquet, like the arms of a star."""
    for bearing in np.arange(10, 370, 60):
        a = np.radians(bearing)
        out = np.array([np.sin(a), np.cos(a)])
        side = np.array([-out[1], out[0]])
        t = np.linspace(0, 1, 12)
        reach = 2.2 + 3.4 * t
        wave = 0.35 * np.sin(t * 5.2)
        foot = out * reach[:, None] + side * wave[:, None]
        lean = 0.5 * np.sin(t * 4.0 + 0.6)
        low = 0.35 + 0.75 * np.sin(t * np.pi * 0.8)
        width = 0.75 * (0.45 + 0.55 * np.sin(np.pi * np.clip(t * 0.9 + 0.08, 0, 1)))
        ground = np.array([stand.place(*p)[2] for p in foot]) - stand.place(0, 0)[2]
        bottom = np.c_[foot, ground + low]
        top = np.c_[foot + side * (width * np.sin(lean))[:, None], ground + low + width * np.cos(lean)]
        base = stand.place(0, 0)[2]
        ribbon(stand.mesh, "v_lacquer", stand.level(bottom, base), stand.level(top, base), RIBBON)
        for k in (3, 8):
            foot_of_post = stand.place(*foot[k])
            stand.mesh.rod([foot_of_post - [0, 0, 0.3], foot_of_post + [0, 0, low[k] + 0.2]], 0.035, IRON)


# ---------------------------------------------------------------- the statue of Les Escartons, Briançon
def statue(stand):
    """A man in a long coat who points at the mountains, on a round pedestal."""
    foot = stand.place(0, 0)
    turned(
        stand.mesh,
        "v_stone",
        foot,
        [(1.2, foot[2] - 0.3), (1.2, foot[2] + 0.82), (1.28, foot[2] + 0.84), (1.28, foot[2] + 0.98)],
        STONE * 1.25,
        20,
    )
    z = foot[2] + 0.98
    along, outward = axes(stand.heading)
    right = along  # of the person who looks at him

    def at(aside, forward, height):
        return np.array([*(foot[:2] + right * aside + outward * forward), z + height])

    clay = CLAY
    turned(stand.mesh, "v_plaster", at(0, 0, 0), [(0.5, z), (0.44, z + 0.12)], clay, 9)
    for s in (-1, 1):
        limb(
            stand.mesh,
            "v_plaster",
            [at(0.17 * s, 0.02, 0.1), at(0.17 * s, 0.0, 0.5), at(0.15 * s, 0, 1.05)],
            [0.10, 0.12, 0.15],
            clay,
        )
        limb(
            stand.mesh,
            "v_plaster",
            [at(0.17 * s, -0.08, 0.14), at(0.2 * s, 0.26, 0.13)],
            [(0.09, 0.07)] * 2,
            clay * 0.9,
        )
    coat = [
        (0.46, 0.62),
        (0.40, 0.95),
        (0.33, 1.32),
        (0.30, 1.40),
        (0.34, 1.62),
        (0.36, 1.86),
        (0.22, 2.02),
        (0.11, 2.1),
    ]
    turned(stand.mesh, "v_plaster", foot, [(r, z + h) for r, h in coat], clay, 14, 0.72, stand.heading)
    turned(stand.mesh, "v_plaster", foot, [(0.32, z + 1.30), (0.34, z + 1.38)], clay * 0.7, 14, 0.74, stand.heading)
    turned(
        stand.mesh,
        "v_plaster",
        at(0, 0.03, 0),
        [(0.09, z + 2.06), (0.15, z + 2.18), (0.17, z + 2.30), (0.15, z + 2.42), (0.06, z + 2.5)],
        clay,
        12,
    )
    turned(
        stand.mesh,
        "v_plaster",
        at(0, -0.02, 0),
        [(0.17, z + 2.26), (0.21, z + 2.38), (0.17, z + 2.52), (0.04, z + 2.58)],
        clay * 0.75,
        9,
    )
    limb(
        stand.mesh,
        "v_plaster",
        [at(0.28, 0, 1.86), at(0.62, 0.16, 1.98), at(1.0, 0.34, 2.22), at(1.12, 0.4, 2.3)],
        [0.13, 0.11, 0.08, 0.05],
        clay,
    )
    limb(
        stand.mesh,
        "v_plaster",
        [at(-0.3, 0, 1.82), at(-0.46, 0.05, 1.5), at(-0.42, 0.2, 1.24)],
        [0.13, 0.11, 0.08],
        clay,
    )
    stand.mesh.block(
        "v_plaster", at(-0.5, 0.14, 0)[:2], outward, (0.3, 0.11), (z + 0.78, z + 1.28), clay * 0.8, underside=True
    )
    stand.mesh.obstacles += stand.spot().obstacles([Box(1.1, 1.1, 1.0)])


# ---------------------------------------------------------------- the rest
def flower_cart(stand):
    """Red wooden cart full of white flowers."""
    spot = stand.spot()
    along, outward = axes(stand.heading)
    z, block = spot.base, stand.mesh.block
    block("v_wood", spot.centre, along, (1.15, 0.55), (z + 0.62, z + 0.72), CART, underside=True)
    for side in (1, -1):
        block(
            "v_wood",
            spot.centre + outward * 0.55 * side,
            along,
            (1.2, 0.035),
            (z + 0.6, z + 1.05),
            CART,
            underside=True,
        )
        block(
            "v_wood",
            spot.centre + along * 1.15 * side,
            outward,
            (0.55, 0.035),
            (z + 0.6, z + 1.0),
            CART,
            underside=True,
        )
        for end in (0.75, -0.75):
            hub = np.r_[spot.centre + along * end + outward * 0.7 * side, z + 0.5]
            _wheel(stand.mesh, hub, along, 0.5)
        for end in (1.1, -1.1):  # posts of the frame above the flowers
            foot = np.r_[spot.centre + along * end + outward * 0.52 * side, z + 0.6]
            stand.mesh.rod([foot, foot + [0, 0, 1.35]], 0.045, CART)
        shaft = np.r_[spot.centre + along * 1.1 + outward * 0.32 * side, z + 0.68]
        stand.mesh.rod([shaft, shaft + [*(along * 1.5), -0.5]], 0.04, CART)
    for side in (1, -1):
        a = np.r_[spot.centre - along * 1.25 + outward * 0.6 * side, z + 1.95]
        b = np.r_[spot.centre + along * 1.25 + outward * 0.6 * side, z + 1.95]
        ridge = np.array([0, 0, 0.45]) - [*(outward * 0.6 * side), 0]
        sheet(stand.mesh, "v_wood", [a, b, b + ridge, a + ridge], CART * 0.9)
    for end in np.linspace(-0.8, 0.8, 4):
        middle = np.r_[spot.centre + along * end, z + 1.0]
        ball_of_flowers(stand.mesh, middle, (0.42, 0.34), ([WHITE, WHITE, linear("e6d6de")], LEAF), stand.rng, 90)
    stand.mesh.obstacles += spot.obstacles([Box(1.3, 0.8, 1.4)])


def _wheel(mesh, hub, along, radius):
    angle = np.linspace(0, 2 * np.pi, 17)
    rim = hub + np.c_[np.cos(angle)[:, None] * along * radius, np.sin(angle) * radius]
    mesh.rod(rim, 0.04, CART * 0.8, 5)
    for k in range(0, 16, 2):
        mesh.rod([hub, rim[k]], 0.022, CART * 0.8, 4)


def rocks(stand):
    """Three rough stones from the mountain."""
    grey = linear("a09a90")
    turn = np.radians(stand.heading)
    for away, bearing, size in (
        (0, 0, (1.0, 0.75, 1.0)),
        (1.45, 0.4, (0.7, 0.55, 0.62)),
        (1.2, 2.4, (0.55, 0.5, 0.42)),
    ):
        east, north = away * np.sin(turn + bearing), away * np.cos(turn + bearing)
        boulder(stand.mesh, stand.place(east, north), size, grey * stand.rng.uniform(0.85, 1.1), stand.rng)
    stand.mesh.obstacles += stand.spot().obstacles([Box(0.8, 0.7, 0.9)])


def planter(stand):
    """Large round tub with its flowers."""
    foot = stand.place(0, 0)
    profile = [(0.42, foot[2] - 0.05), (0.55, foot[2] + 0.5), (0.6, foot[2] + 0.52), (0.6, foot[2] + 0.6)]
    turned(stand.mesh, "v_plaster", foot, profile, linear("8f8a80"), 14)
    middle = foot + [0, 0, 0.66]
    ball_of_flowers(stand.mesh, middle, (0.55, 0.36), ([RED, PINK, WHITE], LEAF), stand.rng, 150)
    stand.mesh.obstacles += stand.spot().obstacles([Box(0.5, 0.5, 0.7)])


def posts(stand):
    """Wooden posts around a small paved island, with a tub in the middle."""
    for bearing in range(20, 380, 60):
        a = np.radians(bearing)
        foot = stand.place(2.6 * np.sin(a), 2.6 * np.cos(a))
        along = np.array([1.0, 0])
        stand.mesh.block("v_wood", foot[:2], along, (0.08, 0.08), (foot[2] - 0.2, foot[2] + 0.85), linear("8a6a45"))
        stand.mesh.block("v_plaster", foot[:2], along, (0.085, 0.085), (foot[2] + 0.62, foot[2] + 0.74), WHITE)
    planter(stand)


def _lamp(mesh, head, outward, colour, bell):
    """Lit face of 0.48 x 0.18 m: road/street_lamps.py finds the lamps by it."""
    if bell:
        turned(mesh, "v_lacquer", head, [(0.3, head[2]), (0.24, head[2] + 0.14), (0.09, head[2] + 0.34)], colour, 10)
    else:
        mesh.block("v_lacquer", head[:2], outward, (0.38, 0.16), (head[2], head[2] + 0.14), colour, 0.85)
    face = head[2] - 0.03, head[2]
    mesh.block("lamp_neutral", head[:2], outward, (0.24, 0.09), face, colour, underside=True)


def _mast(stand, height, bearings, reach, colour, bell):
    foot = stand.place(0, 0)
    stand.mesh.tube("v_lacquer", foot - [0, 0, 0.3], foot + [0, 0, height], 0.13, colour, 10, 0.07)
    for bearing in bearings:
        a = np.radians(bearing + stand.heading)
        out = np.array([np.sin(a), np.cos(a), 0])
        top = foot + [0, 0, height - 0.25]
        curve = [(0, 0), (0.35, 0.42), (0.75, 0.5), (1, 0.12)] if bell else [(0, 0), (0.5, 0.5), (1, 0.72)]
        arm = [top + out * reach * r + [0, 0, 0.9 * h] for r, h in curve]
        stand.mesh.rod(arm, 0.045, colour)
        head = arm[-1] - [0, 0, 0.36] if bell else arm[-1] + out * 0.3
        _lamp(stand.mesh, head, out[:2], colour, bell)
    stand.mesh.obstacles += stand.spot().obstacles([Box(0.16, 0.16, 3.0)])


def mast_of_floodlights(stand):
    _mast(stand, 9.5, (10, 100, 190, 280), 1.7, linear("6d7274"), bell=False)


def mast_of_lanterns(stand):
    _mast(stand, 8.0, (30, 120, 210, 300), 1.5, linear("26282b"), bell=True)


SCULPTURES = {
    function.__name__: function
    for function in (
        horns,
        bouquet,
        ribbons,
        statue,
        flower_cart,
        rocks,
        planter,
        posts,
        mast_of_floodlights,
        mast_of_lanterns,
    )
}
