"""Aerial photo of a tile, from which the plants and the rocks take their tint."""

import numpy as np
from PIL import Image, ImageFilter

from workshop.paths import TEXTURES

LARGE, REDUCED = 2000, 1024  # width of a photo that is reduced, and what it becomes: enough for a tint (pixels)


def read_photo(tile, reduced=False):
    """(rows, columns, 3) image from 0 to 1, slightly blurred; reduced: make the most detailed ones smaller first."""
    with Image.open(TEXTURES / "ground" / f"{tile[0]}_{tile[1]}.jpg") as file:
        image = file.convert("RGB")
    if reduced and image.width >= LARGE:
        image = image.resize((REDUCED, REDUCED), Image.BOX)
    return np.asarray(image.filter(ImageFilter.BoxBlur(2)), float) / 255


def leafy(colors, red=0.95, blue=0.99):
    """Greener than red and blue, by these ratios."""
    return (colors[:, 1] > colors[:, 0] * red) & (colors[:, 1] > colors[:, 2] * blue)


def greenish(colors):
    """Green, even if only a little."""
    return 2 * colors[:, 1] - colors[:, 0] - colors[:, 2] > 0.012


def tint(colors, lightness, saturation, darkest=0.05):
    """Tint given to a plant from the colour of the photo.

    lightness: (constant, share of that of the photo); darkest: lightness of the photo under which its colour means
    nothing.
    """
    light = colors.mean(1, keepdims=True)
    return lightness[0] + lightness[1] * light + (colors / np.maximum(light, darkest) - 1) * saturation
