"""Relief and aerial photos of the tiles along the road, from the laser survey and the photos of IGN.

- data/lidar/<tile>.npz: altitude of the ground and of what stands on it, 2 m per pixel;
- data/fine_relief/<tile>.npz: ground to within 1 m close to the road: stones, gullies, terraces;
- godot/assets/textures/ground/<tile>.jpg: photo.
"""

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

from workshop.download import client, ign
from workshop.download.corridor import LAUTARET, TILE, Area, axes, tiles
from workshop.download.files import whole_file
from workshop.paths import DATA, TEXTURES, photo_of

RELIEF_MARGIN = 16  # around the tile (m)
FINE_MARGIN = 32  # m
FINE_REACH = 450  # the fine relief stops at this distance from the road (m)
PHOTO_MARGIN = 32  # the triangles stick out of the tile a little (m)
PHOTO_QUALITY = 88  # of the JPEG files
TALLEST = 120  # nothing that stands on the ground is higher (m)
FINE_STEPS = 50  # per metre: the fine relief is stored to within 2 cm


def around(tile, margin):
    """The square of a tile, enlarged on all sides."""
    i, j = tile
    return Area(i * TILE - margin, j * TILE - margin, (i + 1) * TILE + margin, (j + 1) * TILE + margin)


def width_of(picture):
    with Image.open(picture) as opened:
        return opened.width


def save_photo(tile, width):
    with whole_file(TEXTURES / "ground" / f"{tile[0]}_{tile[1]}.jpg") as out:
        ign.photo(around(tile, PHOTO_MARGIN), width, width).convert("RGB").save(out, "JPEG", quality=PHOTO_QUALITY)


def _survey_relief(tile):
    file = DATA / "lidar" / f"{tile[0]}_{tile[1]}.npz"
    if file.exists():
        return
    area, width = around(tile, RELIEF_MARGIN), (TILE + 2 * RELIEF_MARGIN) // 2
    ground = ign.ground(area, width, width)
    heights = np.clip(ign.grid(ign.HEIGHTS, area, width, width), 0, TALLEST)
    with whole_file(file) as out:
        np.savez_compressed(out, ground=np.round(ground, 2), surface=np.round(ground + heights, 2))


def download_relief():
    wanted = tiles()
    client.in_parallel(_survey_relief, wanted)
    print("relief", len(wanted), "tiles", flush=True)


def _survey_fine_relief(tile):
    file = DATA / "fine_relief" / f"{tile[0]}_{tile[1]}.npz"
    if file.exists():
        return
    width = TILE + 2 * FINE_MARGIN
    altitude = ign.grid(ign.GROUND, around(tile, FINE_MARGIN), width, width)
    known = altitude > ign.LOWEST
    lowest = float(altitude[known].min()) if known.any() else 0.0
    steps = np.where(known, np.round((altitude - lowest) * FINE_STEPS) + 1, 0)  # 0: no measurement
    with whole_file(file) as out:
        np.savez_compressed(out, z=steps.astype("u2"), z0=lowest)


def download_fine_relief():
    wanted = [tile for tile, distance in tiles().items() if distance < FINE_REACH]
    client.in_parallel(_survey_fine_relief, wanted)
    print("fine relief", len(wanted), "tiles", flush=True)


def _photo_widths():
    """Pixels per side of the photo of each tile: 28 cm per pixel along the climb to the Lautaret and the branches,
    56 cm along the rest of the road, 1.1 m further away."""
    of_route, *of_branch = axes()
    climb = cKDTree(np.vstack([of_route[LAUTARET:], *of_branch]))
    widths = {}
    for (i, j), distance in tiles().items():
        if distance >= 60:
            widths[(i, j)] = 512
        else:
            on_the_climb = climb.query([(i + 0.5) * TILE, (j + 0.5) * TILE])[0] < 420
            widths[(i, j)] = 2048 if on_the_climb else 1024
    return widths


def _take_photo(tile_and_width):
    tile, width = tile_and_width
    file = photo_of(tile)
    # a photo may be sharper than here: the detailed mountains take their own
    if not file.exists() or (width == 2048 and width_of(file) != width):
        save_photo(tile, width)


def download_photos():
    widths = _photo_widths()
    client.in_parallel(_take_photo, widths.items())
    print("photos", len(widths), "tiles, of which", list(widths.values()).count(2048), "very sharp", flush=True)
