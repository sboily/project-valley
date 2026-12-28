"""Soft transitions between two altitudes or two surfaces."""

import numpy as np


def soft_step(t):
    """0 below 0, 1 above 1, without an angle in between."""
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)
