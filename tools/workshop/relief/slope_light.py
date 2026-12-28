"""Light that reaches the ground of the mountains: share of the sky hidden by the relief, and shadow cast by the
slopes.
"""

from concurrent.futures import ThreadPoolExecutor

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

from workshop.frame import TILE
from workshop.relief import survey

SUN = np.array([-0.3775, -0.5547, 0.7415])  # towards the sun (east, north, up), as in the game
DIRECTIONS = 16  # in which the horizon is looked for
FARTHEST = 3500  # distance up to which a mountain hides the sky (m)
THREADS = 6
AROUND = 4000  # relief read around the tiles, for their horizon (m)


class SlopeLight:
    """Computed once for all the tiles given, on the 8 m relief."""

    def __init__(self, tiles):
        tiles = np.array(tiles)
        west, south = np.maximum(tiles.min(0) * TILE - AROUND, (survey.FAR_WEST, survey.FAR_SOUTH))
        east, north = np.minimum((tiles.max(0) + 1) * TILE + AROUND, (survey.FAR_EAST, survey.FAR_NORTH))
        wests, souths = survey.whole_region()
        wests = [x for x in wests if x + survey.FAR_BLOCK > west and x < east]
        souths = [y for y in souths if y + survey.FAR_BLOCK > south and y < north]
        self.west, self.north = wests[0], souths[0] + survey.FAR_BLOCK
        altitudes = survey.fine_altitudes(wests, souths)
        angles = np.arange(DIRECTIONS) * np.pi / (DIRECTIONS / 2)
        with ThreadPoolExecutor(THREADS) as pool:
            sky = np.mean(list(pool.map(lambda t: 1 / (1 + _horizon(altitudes, np.cos(t), np.sin(t)) ** 2), angles)), 0)
        self.sky = gaussian_filter(sky, 0.7)
        height = SUN[2] / np.hypot(*SUN[:2])
        towards_sun = _horizon(altitudes, *(SUN[:2] / np.hypot(*SUN[:2])))
        self.shadow = gaussian_filter(np.clip((towards_sun - height) / (0.12 * height) + 0.5, 0, 1), 0.7)

    def at(self, x, y):
        """Hidden sky and cast shadow at some places, from 0 to 1."""
        cells = [(self.north - y) / survey.FINE_CELL - 0.5, (x - self.west) / survey.FINE_CELL - 0.5]
        sky = map_coordinates(self.sky, cells, order=1, mode="nearest")
        return np.clip(1 - sky, 0, 1), map_coordinates(self.shadow, cells, order=1, mode="nearest")


def _horizon(altitudes, east, north):
    """Slope of the line of sight that touches the horizon in one direction, seen from each point of the grid."""
    height = np.zeros_like(altitudes)
    rows, columns = altitudes.shape
    away = 14.0
    while away < FARTHEST:
        i, j = int(round(-north * away / survey.FINE_CELL)), int(round(east * away / survey.FINE_CELL))
        distance = np.hypot(i, j) * survey.FINE_CELL
        if distance > 0:
            padded = np.pad(altitudes, ((abs(i),) * 2, (abs(j),) * 2), mode="edge")
            seen = padded[abs(i) + i : abs(i) + i + rows, abs(j) + j : abs(j) + j + columns]
            height = np.maximum(height, (seen - altitudes) / distance)
        away *= 1.3
    return height
