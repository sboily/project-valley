"""Materials drawn by computation: two roofs of the villages and the ripples of the water. They repeat seamlessly."""

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from workshop.textures.colours import grey, normal_map, srgb, to_bytes
from workshop.textures.photos import MATERIALS, NEUTRAL_LIGHTNESS, SURFACES

SIDE = 2048  # pixels
QUALITY = 93  # of the JPEG files


def _blurred(picture, distance):
    return gaussian_filter(picture, distance, mode="wrap")


def _noise(grain, seed):
    """Average 0, standard deviation 1. `grain`: in pixels, or one number per direction."""
    noise = _blurred(np.random.default_rng(seed).normal(size=(SIDE, SIDE)), grain)
    return (noise - noise.mean()) / noise.std()


def _save_material(name, height, colour, roughness, steepness):
    """Grey material: its tint comes from the building."""
    colour = colour / colour.mean() * NEUTRAL_LIGHTNESS
    pictures = dict(
        c=to_bytes(srgb(grey(np.clip(colour, 0, 1)))),
        n=normal_map(height, steepness),
        r=to_bytes(grey(np.clip(roughness, 0, 1))),
    )
    for what, picture in pictures.items():
        Image.fromarray(picture).save(MATERIALS / f"{name}_{what}.jpg", quality=QUALITY)


def _save_steel_tiles(x, y, random):
    """Steel sheet that imitates tiles, 4 m x 4 m: rows of 40 cm, joints every 50 cm, shifted from one row to the next,
    dark snow guards."""
    rows, columns = 10, 8
    row = np.floor(y * rows)
    down = y * rows - row  # place in the tile, 0 to 1
    shifted = (x * columns + 0.5 * (row % 2)) % columns
    across = shifted - np.floor(shifted)
    number = np.floor(shifted) + row * 17
    tone = random.uniform(0.9, 1.08, 400)[number.astype(int) % 400]
    rib = np.exp(-(((np.minimum(across, 1 - across)) / 0.035) ** 2))
    guard = (np.abs(across - 0.5) < 0.3) & (down > 0.86) & (down < 0.97)
    height = _blurred(rib * 0.5 + (1 - down) * -0.35 + guard * 0.5, 1.2)
    edge = (down > 0.97) | (down < 0.02)
    colour = (
        tone
        * (1 + 0.035 * _noise(3, 1) + 0.05 * _noise(60, 2))
        * (1 - 0.55 * _blurred(edge.astype(float), 1.5))
        * (1 - 0.62 * _blurred(guard.astype(float), 2))
        * (1 + 0.12 * rib)
    )
    _save_material("v_ribbed", height, colour, 0.52 + 0.05 * _noise(20, 3), 9.0)


def _save_shingles(x, y, random):
    """Wooden shingles, 3.2 m x 3.2 m: rows of 20 cm, small boards of unequal widths."""
    rows, size = 16, 3.2
    row = np.floor(y * rows).astype(int)
    down = y * rows - row
    height, colour = np.zeros((SIDE, SIDE)), np.ones((SIDE, SIDE))
    for k in range(rows):
        joints = np.cumsum(random.uniform(0.07, 0.17, 60))
        joints = np.r_[0, joints[joints < 0.94], 1.0]
        here = row == k
        across = (x[here] + k * 0.37) % 1
        board = np.searchsorted(joints, across, side="right") - 1
        to_joint = np.minimum(across - joints[board], joints[board + 1] - across) * size  # m
        tone = random.uniform(0.68, 1.2, len(joints))
        slip = random.uniform(-0.12, 0.12, len(joints))
        height[here] = (down[here] + slip[board]) * 0.8 * (to_joint > 0.006)
        shadow = np.where(down[here] > 0.93 + slip[board] * 0.4, 0.45, 1)
        colour[here] = tone[board] * np.where(to_joint > 0.008, 1, 0.3) * shadow
    fibre = _blurred(np.random.default_rng(9).normal(size=(SIDE, SIDE)), (30, 1.1))
    fibre /= fibre.std()
    height = _blurred(height, 1) + 0.02 * fibre
    colour = _blurred(colour, 0.8) * (1 + 0.1 * fibre + 0.08 * _noise(50, 5))
    _save_material("v_shingle", height, colour, np.full_like(x, 0.9), 6.0)


def save_roofs():
    y, x = np.mgrid[0:SIDE, 0:SIDE] / SIDE
    random = np.random.default_rng(8)
    _save_steel_tiles(x, y, random)
    _save_shingles(x, y, random)


def save_ripples():
    """Relief of the water: sum of sixty waves that each make a whole number of turns in the picture."""
    random = np.random.default_rng(4)
    y, x = np.mgrid[0:512, 0:512] / 512 * 2 * np.pi
    waves = zip(random.integers(-14, 15, 60), random.integers(1, 15, 60), random.uniform(0, 7, 60), strict=True)
    height = sum(np.sin(x * a + y * b + phase) / np.hypot(a, b) ** 1.15 for a, b, phase in waves)
    Image.fromarray(normal_map(height, 6)).save(SURFACES / "waves.png")
