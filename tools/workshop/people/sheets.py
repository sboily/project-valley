"""The pictures of a figure, gathered on one sheet, with the cut-out of the hair."""

import cv2
import numpy as np
from PIL import Image

from workshop import godot_import
from workshop.paths import ASSETS
from workshop.people.cast import SOURCE
from workshop.people.figure import BODY, HAIR, HEAD, PLACES

FOLDER = ASSETS / "people"
WIDTH, HEIGHT = 1536, 1024
FILES = {BODY: "body_color", HEAD: "head_color", HAIR: "opacity_color"}


def write_sheet(figure, file=None):
    """figure: cast.Figure. file: in the folder of the passers-by, if not given."""
    folder = SOURCE / "Avatars" / figure.name / "Textures"
    colour = np.zeros((HEIGHT, WIDTH, 4), "u1")
    colour[..., 3] = 255
    for kind, what in FILES.items():
        picture = _read(folder, what)
        if picture is None:  # not everybody has loose hair
            continue
        x, y, width, height = _square(kind)
        small = cv2.resize(picture, (width, height), interpolation=cv2.INTER_AREA)
        colour[y : y + height, x : x + width, : small.shape[2]] = _spread(small)
    file = file or FOLDER / f"{figure.key.lower()}.png"
    Image.fromarray(colour).save(file)
    godot_import.compressed_texture(file)


def _read(folder, what):
    file = next(folder.glob(f"*_{what}.tga"), None)
    return None if file is None else np.array(Image.open(file))


def _square(kind):
    x, y, width, height = PLACES[kind]
    return round(x * WIDTH), round(y * HEIGHT), round(width * WIDTH), round(height * HEIGHT)


def _spread(picture):
    """The colour of the hair goes on where it is cut out, so that no fringe shows around it."""
    if picture.shape[2] < 4:
        return picture
    solid = (picture[..., 3:] > 100).astype("f4")
    colour = picture[..., :3].astype("f4")
    for size in (3, 9, 31, 101):
        weight = cv2.blur(solid, (size, size))
        around = cv2.blur(colour * solid, (size, size)) / np.maximum(weight, 1e-6)[..., None]
        empty = (solid[..., 0] == 0) & (weight > 1e-4)
        colour[empty] = around[empty]
        solid[empty] = 1
    return np.dstack([colour.astype("u1"), picture[..., 3]])
