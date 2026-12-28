"""Fine relief: lighting images of the ground drawn from IGN's laser survey, rocks and bushes included.

The mesh of the terrain has a point every 4 to 32 m. Between these points, the relief image (1 m per pixel near the
road, 2 m further away, 8 m for the mountains) gives back the gullies, terraces, boulders and ledges as they were
measured. Red and green: normal (east, south); blue: hollow (dark) or bump (light).
"""

from typing import NamedTuple

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, uniform_filter

from workshop import godot_import
from workshop.frame import IMAGE_MARGIN
from workshop.paths import DATA, TEXTURES
from workshop.relief import survey


class Ground(NamedTuple):
    """Altitudes of a tile and its IMAGE_MARGIN, first row to the north."""

    altitudes: np.ndarray
    step: float  # between two points of the grid (m)

    def roughness(self):
        """Average difference between the ground and its local slope (m).

        Large in scree and boulder fields, zero in a meadow.
        """
        bumps = self.altitudes - gaussian_filter(self.altitudes, 3.5 / self.step)
        return np.sqrt(uniform_filter(bumps * bumps, max(3, int(round(7 / self.step)))))


def coarse_ground(altitudes):
    """Ground of a tile from its 2 m grid, see Relief.ground."""
    return Ground(np.pad(altitudes, (IMAGE_MARGIN - survey.MARGIN) // survey.CELL, mode="edge"), float(survey.CELL))


def surveyed_ground(tile, altitudes):
    """The 1 m survey of a tile where it exists, completed by its 2 m grid."""
    file = DATA / "fine_relief" / f"{tile[0]}_{tile[1]}.npz"
    coarse = coarse_ground(altitudes)
    if not file.exists():
        return coarse
    with np.load(file) as grid:
        measures = grid["z"].astype("f4")  # 0: no measure
        fine = float(grid["z0"]) + (measures - 1) / 50
    missing = measures == 0
    if missing.any():
        fine = np.where(missing, np.kron(coarse.altitudes, np.ones((2, 2))), fine)
    return Ground(fine, 1.0)


def shade(altitudes, step, margin=0):
    """Relief image of a grid of altitudes, first row to the north. step: in metres; margin: pixels to remove around
    it.
    """
    altitudes = gaussian_filter(altitudes, 0.6)
    to_south, to_east = np.gradient(altitudes, step)
    normals = np.dstack([-to_east, -to_south]) / np.sqrt(1 + to_east**2 + to_south**2)[..., None]
    small = np.tanh((altitudes - gaussian_filter(altitudes, 2.2 / max(step, 1) + 0.8)) / (0.10 * step**0.8))
    large = np.tanh((altitudes - gaussian_filter(altitudes, 9 / step**0.7)) / (0.9 * step**0.6))
    image = np.dstack([normals * 0.5 + 0.5, (0.55 * small + 0.45 * large) * 0.5 + 0.5])
    if margin:
        image = image[margin:-margin, margin:-margin]
    return (np.clip(image, 0, 1) * 255 + 0.5).astype("u1")


def write(file, image):
    file.parent.mkdir(exist_ok=True)
    Image.fromarray(image, "RGB").save(file, compress_level=4)
    godot_import.compressed_texture(file, process__fix_alpha_border="false")


def write_region():
    """Images of the whole region, for the mountains seen from afar."""
    wests, souths = survey.whole_region()
    for west in wests:
        for south in souths:
            image = shade(survey.fine_block(west, south), survey.FINE_CELL, survey.FINE_MARGIN)
            write(TEXTURES / "far_relief" / f"{west}_{south}.png", image)
