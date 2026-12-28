"""Colours of the mountains beyond the Italian border, where the relief of IGN goes on but not its aerial photos.

They are only seen from afar: the usual colour of the French side at the same altitude, some light from the south-east,
as on the photos, and patches of all sizes.
"""

import numpy as np
from scipy.ndimage import binary_opening, gaussian_filter, zoom

BLANK = 250  # a pixel without a photo is at least this light in the three colours
SMALLEST = 25  # width of what is not a snow patch (pixels)
FEWEST = 0.002  # share of a photo below which nothing is missing
FEATHER = 6  # width of the blend with the real photo (pixels)
ALTITUDES = (1400, 1800, 2200, 2600, 3000)  # m
COLOURS = ((83, 89, 88), (93, 97, 90), (126, 125, 112), (158, 152, 144), (172, 167, 160))
LIGHT = np.array([0.45, -0.45, 0.77])  # towards the sun: east, north, up
PATCHES = ((90, 0.10), (22, 0.09), (5, 0.08), (1.2, 0.07))  # size (pixels), strength


def painted_abroad(photo, altitude, side):
    """The photo with its blank parts painted. altitude: grid of the same square; side: width of that square (m)."""
    blank = binary_opening(photo.min(2) >= BLANK, np.ones((SMALLEST, SMALLEST)))
    if blank.mean() < FEWEST:
        return photo
    blank = gaussian_filter(blank.astype("f4"), FEATHER) * 2  # 1 from the edge on, so that no white shows
    weight = np.clip(blank, 0, 1)[..., None]
    return np.uint8(np.clip(photo * (1 - weight) + _paint(altitude, len(photo), side) * weight, 0, 255))


def _paint(altitude, width, side):
    ground = zoom(altitude, width / len(altitude), order=1)[:width, :width]
    rng = np.random.default_rng(5)
    colour = np.dstack([np.interp(ground, ALTITUDES, band) for band in zip(*COLOURS, strict=True)])
    south, east = np.gradient(gaussian_filter(ground, 2), side / width)
    normal = np.dstack([-east, south, np.ones_like(ground)])
    light = (normal @ LIGHT) / np.linalg.norm(normal, axis=2)
    light = 0.45 + 0.72 * np.clip(light, 0, 1)
    for size, strength in PATCHES:
        noise = gaussian_filter(rng.standard_normal(ground.shape).astype("f4"), size)
        light += noise / noise.std() * strength
    return colour * light[..., None]
