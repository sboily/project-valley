"""Mountains on the horizon, in squares of 8 km.

- data/far/<square>.npy: altitude every 40 m, which shapes them;
- data/far_fine/<square>.npz: altitude every 8 m, which only lights them and casts their shadows;
- godot/assets/textures/far/<square>.jpg: aerial photo, completed beyond the border (abroad.py).
"""

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

from workshop.download import client, ign
from workshop.download.abroad import painted_abroad
from workshop.download.corridor import LAUTARET, REGION, Area, axis, squares_in_sight
from workshop.download.files import whole_file
from workshop.download.near_tiles import PHOTO_QUALITY, width_of
from workshop.paths import DATA, TEXTURES_OF_ROUTE

SIDE = REGION.step  # of a square (m)
COARSE_WIDTH = 200  # pixels
FINE_WIDTH, FINE_MARGIN = 1024, 16  # pixels, without the margin; margin on each side
PHOTO_WIDTH = 2048  # pixels of one picture
CLOSE = 3000  # the squares less than this far from the climb to the Lautaret are photographed twice as sharp (m)


def _relief(corner):
    x, y = corner
    file = DATA / "far" / f"{x}_{y}.npy"
    if not file.exists():
        altitude = ign.ground(Area(x, y, x + SIDE, y + SIDE), COARSE_WIDTH, COARSE_WIDTH)
        with whole_file(file) as out:
            np.save(out, altitude)


def _photo(corner, pictures):
    """Photo made of `pictures` x `pictures` pictures: 4 m per pixel with one, 2 m with two."""
    x, y = corner
    file = TEXTURES_OF_ROUTE / "far" / f"{x}_{y}.jpg"
    if file.exists() and width_of(file) >= PHOTO_WIDTH * pictures:
        return
    whole = Image.new("RGB", (PHOTO_WIDTH * pictures, PHOTO_WIDTH * pictures))
    side = SIDE / pictures
    for a in range(pictures):
        for b in range(pictures):
            area = Area(x + a * side, y + b * side, x + (a + 1) * side, y + (b + 1) * side)
            place = (a * PHOTO_WIDTH, (pictures - 1 - b) * PHOTO_WIDTH)
            whole.paste(ign.photo(area, PHOTO_WIDTH, PHOTO_WIDTH), place)
    altitude = np.load(DATA / "far" / f"{x}_{y}.npy")
    with whole_file(file) as out:
        Image.fromarray(painted_abroad(np.asarray(whole), altitude, SIDE)).save(out, "JPEG", quality=PHOTO_QUALITY)


def download_distant():
    climb = cKDTree(axis()[LAUTARET:])

    def survey(corner):
        _relief(corner)
        centre = [corner[0] + SIDE / 2, corner[1] + SIDE / 2]
        close = climb.query(centre, p=np.inf)[0] < SIDE / 2 + CLOSE
        if corner in in_sight:
            _photo(corner, 2 if close else 1)

    squares, in_sight = REGION.squares(), squares_in_sight()
    client.in_parallel(survey, squares, client.MANY_THREADS)
    print("distant", len(squares), "tiles,", len(in_sight), "photos", flush=True)


def _fine_relief(corner):
    x, y = corner
    file = DATA / "far_fine" / f"{x}_{y}.npz"
    if file.exists():
        return
    width, margin = FINE_WIDTH + 2 * FINE_MARGIN, FINE_MARGIN * SIDE / FINE_WIDTH
    altitude = ign.ground(Area(x - margin, y - margin, x + SIDE + margin, y + SIDE + margin), width, width)
    with whole_file(file) as out:
        np.savez_compressed(out, z=np.clip(np.round(altitude * 10), 0, 65535).astype("u2"))


def download_fine_distant():
    squares = REGION.squares()
    client.in_parallel(_fine_relief, squares)
    print("fine_distant", len(squares), "tiles", flush=True)
