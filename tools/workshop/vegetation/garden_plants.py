"""Plants of the gardens and of the roundabouts of the valley, drawn leaf by leaf: ornamental trees and clumps of
flowers. What grows wild comes from Poly Haven (workshop/blender/plants.py).

Each plant is a `Growth`: four-sided facets with their colours and what they are made of. Sizes in metres. Only needs
NumPy: used by workshop/blender/renders.py.
"""

from typing import NamedTuple

import numpy as np

from workshop.vegetation import bare_trees
from workshop.vegetation.twigs import SPRIG, TWIG, Pieces, unit

WOOD, SNOW, LEAF, PETAL = range(4)
# Rows of the sheet of the trees: first those that keep their leaves in winter, then the others.
TREES = ("blue_spruce", "thuja", "box_ball", "clipped_cone", "mountain_pine", "birch", "poplar", "maple")
FIRST_BROADLEAF = 5
FLOWERS = (
    *("red_mound", "pink_mound", "yellow_mound", "lavender", "lupins", "rudbeckia", "cosmos", "meadow"),
    *("willowherb", "yarrow"),
)


class Growth(NamedTuple):
    corners: np.ndarray  # (n, 4, 3)
    colours: np.ndarray  # (n, 3), linear
    kinds: np.ndarray  # WOOD, SNOW, LEAF or PETAL

    @classmethod
    def together(cls, *parts):
        return cls(*(np.concatenate(values) for values in zip(*parts, strict=True)))


def _shades(draws, colour, count, spread=0.25):
    """The same colour, more or less light, and a little more or less yellow."""
    light = draws.normal(1, spread, (count, 1)).clip(0.45, 1.7)
    return np.array(colour) * light * draws.normal(1, spread * 0.25, (count, 3)).clip(0.7, 1.3)


def _blades(draws, places, along, length, width, colours, kind=LEAF):
    """One flat leaf per place, pointed at both ends, turned at random around its own direction."""
    n = len(places)
    along = unit(along)
    side = unit(np.cross(along, draws.normal(size=(n, 3))))
    length, width = (np.broadcast_to(size, n)[:, None] for size in (length, width))
    middle = places + along * length * 0.5
    corners = np.stack([places, middle + side * width / 2, places + along * length, middle - side * width / 2], 1)
    return Growth(corners, colours, np.full(n, kind))


def _wood(pieces, trunk, twig, snow=0.0, bark=None):
    """Branches of workshop/vegetation/bare_trees.py; bark: function that gives the colour of the places of a trunk."""
    vertices, faces, thinness, ridges = bare_trees.tubes(pieces, snow)
    corners = vertices[faces]
    share = np.clip(thinness[faces].mean(1), 0, 1)[:, None]
    wood = np.array(trunk) if bark is None else bark(corners.mean(1))
    colours = wood * (1 - share) + np.array(twig) * share
    return Growth(corners, colours, np.where(ridges > 0, SNOW, WOOD))


def _thinned(pieces, share, thinnest):
    """The same branches, less thick."""
    radii = (np.maximum(radius * share, np.minimum(radius, thinnest)) for radius in pieces[2:4])
    return Pieces(*pieces[:2], *radii, pieces.color)


def _ends(pieces):
    """End and direction of the thinnest twigs."""
    thin = [p for p in pieces if np.ndim(p.color) == 0 and p.color in (TWIG, SPRIG)]
    start, end = (np.concatenate([getattr(p, name) for p in thin]) for name in ("start", "end"))
    return start, end


# ---------------------------------------------------------------- trees that lose their leaves
class Broadleaf(NamedTuple):
    height: float
    radius: float
    trunk: float  # share of the height without branches
    bark: tuple
    twig: tuple
    leaf: tuple
    leaf_size: tuple  # length, width
    leaves: int  # per twig
    points: int  # sown in the crown
    hanging: float = 0.0  # how much the leaves weigh on the twigs
    slender: float = 1.0  # thickness of the branches, compared with those of an oak


BROADLEAVES = {
    "birch": Broadleaf(
        11.5,
        2.9,
        0.20,
        (0.55, 0.53, 0.48),
        (0.12, 0.075, 0.055),
        (0.115, 0.165, 0.035),
        (0.10, 0.075),
        13,
        2000,
        0.6,
        0.5,
    ),
    "poplar": Broadleaf(
        17.0,
        2.1,
        0.05,
        (0.15, 0.13, 0.10),
        (0.16, 0.13, 0.09),
        (0.080, 0.125, 0.030),
        (0.16, 0.13),
        17,
        2600,
        0.0,
        0.45,
    ),
    "maple": Broadleaf(
        8.5, 3.3, 0.22, (0.12, 0.10, 0.08), (0.13, 0.09, 0.07), (0.075, 0.120, 0.028), (0.13, 0.12), 6, 2300, 0.0, 0.8
    ),
}


def _birch_bark(places):
    """White, with dark marks across the trunk; the branches are brown."""
    x, y, z = places.T
    branch = np.clip((np.hypot(x, y) - 0.45) / 0.8, 0, 1)[:, None]
    marks = np.sin(z * 31 + np.sin(z * 7) * 3) * np.sin(np.arctan2(y, x) * 2 + z * 5) > 0.72
    low = np.clip(1 - z / 0.8, 0, 1)
    white = np.where(marks[:, None], (0.06, 0.055, 0.05), (0.44, 0.42, 0.39)) * (1 - 0.5 * low)[:, None]
    return white * (1 - branch) + np.array((0.085, 0.060, 0.047)) * branch


def broadleaf(name, pixel, winter=False):
    tree, seed = BROADLEAVES[name], 101 + TREES.index(name)
    draws = np.random.default_rng(seed)
    pieces = bare_trees.broadleaf(seed, tree.height, tree.radius, pixel, tree.trunk, 1, tree.points)
    pieces = [_thinned(piece, tree.slender, pixel * 0.44) for piece in pieces]
    bark = _birch_bark if name == "birch" else None
    wood = _wood(pieces, tree.bark, tree.twig, 0.9 if winter else 0.0, bark)
    if winter:
        return wood
    start, end = _ends(pieces)
    chosen = np.repeat(np.arange(len(start)), tree.leaves)
    n = len(chosen)
    places = start[chosen] + (end - start)[chosen] * draws.uniform(0.1, 1.0, (n, 1))
    away = unit((end - start)[chosen]) * 0.6 + draws.normal(0, 0.7, (n, 3)) - [0, 0, tree.hanging]
    size = draws.uniform(0.7, 1.25, n)
    length, width = tree.leaf_size
    return Growth.together(
        wood, _blades(draws, places, away, length * size, width * size, _shades(draws, tree.leaf, n))
    )


# ---------------------------------------------------------------- evergreens
def blue_spruce(pixel):
    """Tiers of branches down to the ground, covered with bluish needles."""
    draws, height, radius = np.random.default_rng(61), 9.0, 2.3
    pieces = bare_trees.larch(61, height, radius, pixel)
    start, end = _ends(pieces)
    low = start[:, 2] > 0.02 * height
    start, end = start[low], end[low]
    along = end - start
    count = np.maximum((np.linalg.norm(along, axis=1) / 0.022).astype(int), 2)
    chosen = np.repeat(np.arange(len(start)), count)
    n = len(chosen)
    places = start[chosen] + along[chosen] * draws.random((n, 1))
    away = unit(along[chosen]) * 0.5 + draws.normal(0, 0.8, (n, 3)) + [0, 0, 0.25]
    colours = _shades(draws, (0.075, 0.115, 0.105), n)
    needles = _blades(draws, places, away, draws.uniform(0.05, 0.09, n), pixel * 0.9, colours)
    return Growth.together(_wood(pieces, (0.10, 0.07, 0.05), (0.09, 0.075, 0.05)), needles)


class Clipped(NamedTuple):
    """A dense plant whose leaves are on its outline."""

    height: float
    outline: tuple  # (share of the height, radius)
    leaf: tuple
    leaf_size: tuple
    density: float  # leaves per square metre
    roughness: float  # of the outline (m)


CLIPPED = {
    "thuja": Clipped(
        5.0,
        ((0, 0.45), (0.1, 0.62), (0.35, 0.70), (0.65, 0.58), (0.85, 0.36), (0.96, 0.14), (1, 0.02)),
        (0.050, 0.095, 0.026),
        (0.10, 0.035),
        2600,
        0.07,
    ),
    "box_ball": Clipped(
        1.2,
        tuple((0.5 - 0.5 * np.cos(a), 0.62 * np.sin(a) + 0.01) for a in np.linspace(0.35, np.pi, 12)),
        (0.045, 0.090, 0.022),
        (0.028, 0.018),
        14000,
        0.02,
    ),
    "clipped_cone": Clipped(
        2.4,
        ((0, 0.62), (0.06, 0.70), (0.5, 0.40), (0.9, 0.10), (1, 0.01)),
        (0.042, 0.080, 0.024),
        (0.035, 0.02),
        9000,
        0.025,
    ),
    "mountain_pine": Clipped(
        1.6,
        ((0, 0.9), (0.15, 1.25), (0.45, 1.2), (0.75, 0.8), (0.92, 0.4), (1, 0.05)),
        (0.045, 0.080, 0.030),
        (0.11, 0.012),
        5200,
        0.22,
    ),
}


def _on_outline(draws, plant, count):
    """Places on the surface of a plant, and the directions outwards."""
    up, radius = np.array(plant.outline).T
    steps = np.linspace(0, 1, 200)
    weight = np.interp(steps, up, radius) + 0.02
    v = np.interp(draws.random(count), np.cumsum(weight) / weight.sum(), steps)
    angle = draws.uniform(0, 2 * np.pi, count)
    r = np.interp(v, up, radius)
    bumps = np.sin(angle * 5 + v * 9) * np.sin(angle * 3 - v * 14) * plant.roughness
    r = np.maximum(r + bumps - np.abs(draws.normal(0, plant.roughness, count)), 0.0)
    slope = np.interp(v + 0.02, up, radius) - np.interp(v - 0.02, up, radius)
    outwards = np.c_[np.cos(angle), np.sin(angle), -slope / (0.04 * plant.height)]
    return np.c_[r * np.cos(angle), r * np.sin(angle), v * plant.height], unit(outwards)


def clipped(name):
    draws, plant = np.random.default_rng(71 + TREES.index(name)), CLIPPED[name]
    up, radius = np.array(plant.outline).T
    n = int(plant.density * 2 * np.pi * np.trapezoid(radius, up) * plant.height)
    places, outwards = _on_outline(draws, plant, n)
    away = outwards * 0.8 + draws.normal(0, 0.55, (n, 3)) + [0, 0, 0.5]
    size = draws.uniform(0.7, 1.3, n)
    leaves = _blades(
        draws,
        places,
        away,
        plant.leaf_size[0] * size,
        plant.leaf_size[1] * size,
        _shades(draws, plant.leaf, n),
    )
    return Growth.together(leaves, _heart(plant))


def _heart(plant, sides=16):
    """Dark inside, which hides what is behind the leaves."""
    up, radius = np.array(plant.outline).T
    angle = np.arange(sides + 1) * 2 * np.pi / sides
    inner = np.maximum(radius - 2.2 * plant.roughness, 0.0) * 0.93
    around = np.stack([np.cos(angle), np.sin(angle)], 1)
    rings = np.stack([np.c_[around * r, np.full(sides + 1, z * plant.height)] for r, z in zip(inner, up, strict=True)])
    low, high = rings[:-1], rings[1:]
    corners = np.stack([low[:, :-1], low[:, 1:], high[:, 1:], high[:, :-1]], 2).reshape(-1, 4, 3)
    n = len(corners)
    return Growth(corners, np.tile(np.array(plant.leaf) * 0.45, (n, 1)), np.full(n, LEAF))


def tree(name, pixel, winter=False):
    if name in BROADLEAVES:
        return broadleaf(name, pixel, winter)
    return blue_spruce(pixel) if name == "blue_spruce" else clipped(name)


# ---------------------------------------------------------------- flowers
def _discs(draws, places, facing, radius, colours, petals=6):
    """Flowers seen from the front: a few petals around a centre."""
    n = len(places)
    facing = unit(facing)
    across = unit(np.cross(facing, draws.normal(size=(n, 3))))
    other = np.cross(facing, across)
    radius = np.broadcast_to(radius, n)[:, None]
    parts = []
    for k in range(petals):
        a, b = 2 * np.pi * k / petals, np.pi / petals * 0.95
        out = across * np.cos(a) + other * np.sin(a)
        left, right = (across * np.cos(a + s * b) + other * np.sin(a + s * b) for s in (1, -1))
        tip = places + (out + facing * 0.12) * radius
        corners = np.stack([places, places + right * radius * 0.72, tip, places + left * radius * 0.72], 1)
        parts.append(Growth(corners, colours * draws.uniform(0.85, 1.1, (n, 1)), np.full(n, PETAL)))
    return Growth.together(*parts)


def _pick(draws, colours, count):
    return np.array(colours)[draws.integers(0, len(colours), count)] * draws.uniform(0.75, 1.2, (count, 1))


def _mound(seed, colours, leaf=(0.045, 0.095, 0.022)):
    """A cushion of leaves about 80 cm wide, covered with flowers."""
    draws = np.random.default_rng(seed)

    def dome(count, height, radius):
        up = draws.uniform(0.02, 1, count) ** 0.6
        angle = draws.uniform(0, 2 * np.pi, count)
        bump = 1 + 0.16 * np.sin(angle * 4 + seed) * np.sin(up * 6 + seed)
        r = np.sqrt(1 - (up * 0.98) ** 2) * radius * bump
        return np.c_[r * np.cos(angle), r * np.sin(angle), up * height * bump], angle, up

    places, angle, up = dome(5200, 0.34, 0.38)
    away = np.c_[np.cos(angle) * (1 - up), np.sin(angle) * (1 - up), up + 0.2] + draws.normal(0, 0.5, (5200, 3))
    size = draws.uniform(0.6, 1.3, 5200)
    leaves = _blades(draws, places * draws.uniform(0.7, 1, (5200, 1)), away, 0.05 * size, 0.032 * size,
                     _shades(draws, leaf, 5200))  # fmt: skip
    places, angle, up = dome(420, 0.38, 0.42)
    facing = np.c_[np.cos(angle) * (1.2 - up), np.sin(angle) * (1.2 - up), up + 0.3] + draws.normal(0, 0.25, (420, 3))
    return Growth.together(leaves, _discs(draws, places, facing, draws.uniform(0.020, 0.032, 420),
                                          _pick(draws, colours, 420)))  # fmt: skip


def _stems(draws, count, spread, height, lean, colour, width=0.007):
    """Upright stalks; returns them, their tips and their directions."""
    angle, r = draws.uniform(0, 2 * np.pi, count), spread * np.sqrt(draws.random(count))
    foot = np.c_[r * np.cos(angle), r * np.sin(angle), np.zeros(count)]
    out = np.c_[np.cos(angle), np.sin(angle), np.zeros(count)] * (r / spread * lean)[:, None]
    direction = unit(out + draws.normal(0, 0.05, (count, 3)) + [0, 0, 1])
    length = height * draws.uniform(0.75, 1.08, count)
    tips = foot + direction * length[:, None]
    parts = []
    for side in (np.array([1.0, 0, 0]), np.array([0, 1.0, 0])):
        half = side * width / 2
        parts.append(np.stack([foot - half, foot + half, tips + half * 0.6, tips - half * 0.6], 1))
    corners = np.concatenate(parts)
    return Growth(corners, _shades(draws, colour, len(corners)), np.full(len(corners), LEAF)), tips, direction


def _undergrowth(draws, count, spread, height, colour, size):
    """Long leaves that rise from the foot of a clump."""
    angle, r = draws.uniform(0, 2 * np.pi, count), spread * np.sqrt(draws.random(count))
    foot = np.c_[r * np.cos(angle), r * np.sin(angle), draws.uniform(0, 0.55, count) * height]
    away = np.c_[np.cos(angle), np.sin(angle), draws.uniform(0.4, 2.2, count)] + draws.normal(0, 0.3, (count, 3))
    scale = draws.uniform(0.6, 1.2, count)
    return _blades(draws, foot, away, size[0] * scale, size[1] * scale, _shades(draws, colour, count))


def _spikes(seed, stems, height, share, flower, colours, leaves, spread=0.32):
    """Stalks whose top, this share of their height, is covered with small flowers of one colour per stalk.

    flower: size of each one; leaves: number, colour, size.
    """
    draws = np.random.default_rng(seed)
    stalks, tips, direction = _stems(draws, stems, spread, height, 0.25, (0.05, 0.09, 0.03))
    per_stem = int(share * height / flower * 7)
    k = np.repeat(np.arange(stems), per_stem)
    down = draws.random(len(k))
    places = tips[k] - direction[k] * (down * share * height)[:, None]
    away = unit(draws.normal(size=(len(k), 3)) * [1, 1, 0.4])
    thickness = flower * (0.35 + 0.9 * down)
    tint = _pick(draws, colours, stems)[k] * draws.uniform(0.75, 1.15, (len(k), 1))
    petals = _blades(draws, places + away * thickness[:, None] * 0.4, away + [0, 0, 0.3], thickness, flower * 0.7, tint,
                     PETAL)  # fmt: skip
    count, colour, size = leaves
    return Growth.together(stalks, petals, _undergrowth(draws, count, spread * 1.1, height * (1 - share), colour, size))


def _daisies(seed, stems, height, radius, colours, heart, leaves, spread=0.34):
    """Large flowers at the top of stalks; heart: colour of their middle."""
    draws = np.random.default_rng(seed)
    stalks, tips, direction = _stems(draws, stems, spread, height, 0.35, (0.05, 0.10, 0.028))
    facing = direction + draws.normal(0, 0.45, (stems, 3))
    size = radius * draws.uniform(0.7, 1.15, stems)
    flowers = _discs(draws, tips, facing, size, _pick(draws, colours, stems), 9)
    hearts = _discs(draws, tips + unit(facing) * 0.006, facing, size * 0.36, np.tile(heart, (stems, 1)), 5)
    count, colour, leaf = leaves
    return Growth.together(stalks, flowers, hearts, _undergrowth(draws, count, spread, height * 0.8, colour, leaf))


def flower(name):
    """A clump about 80 cm wide."""
    white, red, pink = (0.72, 0.70, 0.66), (0.50, 0.012, 0.018), (0.62, 0.10, 0.24)
    violet, blue, yellow = (0.20, 0.09, 0.42), (0.09, 0.12, 0.50), (0.72, 0.44, 0.02)
    green = (0.055, 0.105, 0.028)
    if name == "red_mound":
        return _mound(1, [red, red, (0.60, 0.03, 0.03), (0.55, 0.02, 0.10)])
    if name == "pink_mound":
        return _mound(2, [pink, pink, white, (0.45, 0.06, 0.38)])
    if name == "yellow_mound":
        return _mound(3, [yellow, (0.75, 0.24, 0.01), (0.70, 0.13, 0.01)], (0.05, 0.10, 0.02))
    if name == "lavender":
        return _spikes(
            4, 120, 0.58, 0.30, 0.018, [violet, violet, (0.26, 0.16, 0.46)], (700, (0.11, 0.14, 0.09), (0.16, 0.008))
        )
    if name == "lupins":
        colours = [blue, violet, (0.50, 0.12, 0.36), (0.60, 0.42, 0.44)]
        return _spikes(5, 26, 1.05, 0.40, 0.045, colours, (520, green, (0.17, 0.045)))
    if name == "rudbeckia":
        return _daisies(
            6, 60, 0.95, 0.062, [yellow, yellow, (0.74, 0.36, 0.01)], (0.035, 0.018, 0.010), (620, green, (0.16, 0.05))
        )
    if name == "cosmos":
        return _daisies(7, 60, 0.90, 0.045, [pink, white, (0.42, 0.03, 0.14)], yellow, (900, green, (0.13, 0.010)))
    if name == "willowherb":
        magenta = [(0.36, 0.075, 0.25), (0.42, 0.12, 0.31), (0.29, 0.05, 0.20)]
        return _spikes(9, 34, 1.25, 0.42, 0.05, magenta, (640, (0.060, 0.10, 0.030), (0.13, 0.02)))
    if name == "yarrow":
        return _umbels(10, 40, 0.62, (white, (0.74, 0.70, 0.62)), (0.125, 0.155, 0.055))
    return _meadow(8, green, (white, blue, yellow, pink, violet))


def _umbels(seed, stems, height, colours, green):
    """Flat white clusters at the top of stalks."""
    draws = np.random.default_rng(seed)
    stalks, tips, direction = _stems(draws, stems, 0.36, height, 0.4, green, 0.006)
    per_stem = 34
    k = np.repeat(np.arange(stems), per_stem)
    angle, away = draws.uniform(0, 2 * np.pi, len(k)), 0.055 * np.sqrt(draws.random(len(k)))
    places = tips[k] + np.c_[np.cos(angle) * away, np.sin(angle) * away, draws.normal(0, 0.006, len(k))]
    facing = direction[k] + draws.normal(0, 0.35, (len(k), 3))
    flowers = _discs(draws, places, facing, 0.013, _pick(draws, colours, len(k)), 4)
    return Growth.together(stalks, flowers, _undergrowth(draws, 700, 0.38, height * 0.7, green, (0.12, 0.014)))


def _meadow(seed, green, colours):
    """Grass in flower, as beside the paths of the valley in June."""
    white, blue, yellow, pink, violet = colours
    draws = np.random.default_rng(seed)
    grass = _undergrowth(draws, 900, 0.42, 0.18, (0.165, 0.185, 0.065), (0.36, 0.009))
    parts = [grass]
    for count, height, radius, colour, heart in (
        (34, 0.42, 0.024, white, yellow),
        (34, 0.36, 0.014, yellow, yellow),
        (22, 0.40, 0.018, blue, violet),
        (20, 0.34, 0.017, pink, pink),
    ):
        stalks, tips, direction = _stems(draws, count, 0.42, height, 0.3, green, 0.005)
        facing = direction + draws.normal(0, 0.3, (count, 3))
        parts += [stalks, _discs(draws, tips, facing, radius, _pick(draws, [colour], count), 7)]
        parts.append(_discs(draws, tips + [0, 0, 0.004], facing, radius * 0.4, np.tile(heart, (count, 1)), 4))
    return Growth.together(*parts)
