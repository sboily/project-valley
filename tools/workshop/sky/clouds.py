"""Clouds cut out of a photo of the sky (Poly Haven): clouds.png holds their lightness without the effect of the sun of
the photo (green) and their opacity (red), so that the game lights them at any hour.

The photo covers the whole sphere: its left and right edges touch each other.
"""

import cv2
import numpy as np
from scipy.ndimage import gaussian_filter, grey_closing, percentile_filter

from workshop import godot_import
from workshop.paths import FREE_ASSETS

CLOUD_RATIO = 0.86  # red / blue of a thick cloud
MARGIN = 0.04  # above the red / blue ratio of the clear sky, before a cloud starts
CLEAR_BELOW = 1.2  # degrees above the horizon


def _smooth_step(x, start, end):
    t = np.clip((x - start) / (end - start), 0, 1)
    return t * t * (3 - 2 * t)


def _reduced(picture, factor):
    height, width = picture.shape
    return cv2.resize(picture, (width // factor, height // factor), interpolation=cv2.INTER_AREA)


def _enlarged(picture, width, height):
    return cv2.resize(picture, (width, height), interpolation=cv2.INTER_LINEAR)


def _opacity(red, blue):
    """From the red / blue ratio: the lowest of the neighbourhood is that of the clear sky; a cloud is almost grey."""
    height, width = red.shape
    ratio = red / np.maximum(blue, 1e-4)
    small = _reduced(ratio, 8)
    around = np.concatenate([small[:, -80:], small, small[:, :80]], 1)
    clear = gaussian_filter(percentile_filter(around, 12, size=(24, 70)), (6, 14))[:, 80:-80]
    clear = _enlarged(clear, width, height)
    opacity = np.clip((ratio - clear - MARGIN) / np.maximum(CLOUD_RATIO - clear - MARGIN, 0.12) * 1.55, 0, 1)
    return opacity * opacity * (3 - 2 * opacity) * 0.35 + opacity * 0.65


def _filled_near_sun(opacity, brightness):
    """Near the sun of the photo, the heart of the thick clouds turns blue: it is filled in."""
    height, width = opacity.shape
    row, column = np.unravel_index(gaussian_filter(brightness, 12).argmax(), brightness.shape)
    rows, columns = np.arange(height)[:, None], np.arange(width)[None]
    near = np.exp(-(((rows - row) / 420) ** 2) - ((columns - column - 200) / 620) ** 2)
    closed = gaussian_filter(grey_closing(_reduced(opacity, 4), (34, 34)), 1.5)
    closed = _enlarged(closed, width, height)
    cloudy = _smooth_step(gaussian_filter(opacity, 14), 0.25, 0.55)
    return np.maximum(opacity, np.minimum(near * 1.6, 1) * closed * cloudy)


def _lightness(brightness, opacity):
    """Of each point compared with the cloud around it."""
    height, width = brightness.shape
    brightness = np.log(np.maximum(brightness, 1e-3))
    weight = np.clip(opacity * 1.5 - 0.5, 0, 1) + 1e-3

    def blurred(picture):
        around = np.concatenate([picture[:, -400:], picture, picture[:, :400]], 1)
        return gaussian_filter(around[::4, ::4], (24, 24 * 1.5))

    average = blurred(brightness * weight) / blurred(weight)
    average = _enlarged(average, width + 800, height)[:, 400:-400]
    return np.clip(0.5 + np.tanh((brightness - average) * 1.1) * 0.5, 0, 1)


def save_clouds(folder):
    photo = cv2.imread(str(next((FREE_ASSETS / "sky").glob("*.hdr"))), cv2.IMREAD_UNCHANGED).astype("f4")
    whole_height = len(photo)
    height = whole_height // 2  # above the horizon
    blue, green, red = np.moveaxis(photo[:height], -1, 0)
    brightness = 0.3 * red + 0.5 * green + 0.2 * blue
    opacity = _filled_near_sun(_opacity(red, blue), brightness)
    lightness = _lightness(brightness, opacity)
    elevation = (0.5 - (np.arange(height) + 0.5) / whole_height) * np.pi
    opacity *= np.clip(elevation / np.radians(CLEAR_BELOW), 0, 1)[:, None]
    file = folder / "clouds.png"
    cv2.imwrite(str(file), np.dstack([np.zeros_like(opacity), lightness, opacity]) * 255)  # blue, green, red
    godot_import.compressed_texture(file, process__fix_alpha_border="false")
