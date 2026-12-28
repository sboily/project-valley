"""Colours: computed in linear light, written in sRGB, 8 bits per channel."""

import numpy as np


def srgb(colour):
    """From linear light, between 0 and 1."""
    return np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - 0.055)


def linear(colour):
    """From sRGB, between 0 and 1."""
    return np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4)


def to_bytes(values):
    """From 0…1 to 0…255."""
    return (np.clip(values, 0, 1) * 255 + 0.5).astype("u1")


def grey(values):
    """The same values in the three channels."""
    return np.dstack([values] * 3)


def normal_map(height, steepness):
    """Picture of the slopes of a relief that repeats itself: right, up, out of the surface."""
    across = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * steepness
    down = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * steepness
    normals = np.dstack([-across, down, np.ones_like(height)])
    normals /= np.linalg.norm(normals, axis=2, keepdims=True)
    return to_bytes(normals * 0.5 + 0.5)
