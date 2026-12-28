"""Materials made from the photos of Poly Haven: ground, walls, roofs and rocks.

Each material of textures/materials/ has three pictures: <name>_c, colour; <name>_n, relief; <name>_r, roughness. Those
of the ground, in textures/surfaces/, have two: <name>_a, colour and height; <name>_n, relief (two channels) and
roughness.
"""

import shutil

import numpy as np
from PIL import Image

from workshop.paths import FREE_ASSETS, TEXTURES
from workshop.textures.colours import linear, srgb, to_bytes

MATERIALS, SURFACES = TEXTURES / "materials", TEXTURES / "surfaces"
SIDE = 2048  # pixels
QUALITY = 92  # of the JPEG files
# name in the game -> photo
GROUNDS = dict(
    grass="leafy_grass",
    meadow="sparse_grass",
    forest="forest_leaves_02",
    rock="aerial_rocks_02",
    gravel="gravel_floor_02",
    cobble="concrete_pavement",
    asphalt="clean_asphalt",
    worn_asphalt="asphalt_02",
    scree="gray_rocks",
    dirt="rocks_ground_02",
)
SIMPLE_MATERIALS = dict(
    roof_tile="clay_roof_tiles_02",
    roof_slate="roof_slates_02",
    concrete="concrete_wall_008",
    kerb="painted_plaster_wall",
    pavement="concrete_pavement",
    setts="cobblestone_pavement",
    asphalt="clean_asphalt",
    stone="castle_wall_slates",
    lawn="leafy_grass",
    tun_rock="marble_cliff_05",
    tun_stone="japanese_stone_wall",
    tun_sprayed="rough_concrete",
    tun_vault="concrete_slab_wall",
    tun_tiles="long_white_tiles",
)
# name in the game -> photo, share of its colours that is kept, contrast
NEUTRAL_MATERIALS = dict(
    v_plaster=("white_stucco_02", 0.3, 0.8),
    v_wood=("raw_plank_wall", 0.35, 0.55),
    v_stone=("rustic_stone_wall_02", 0.55, 0.9),
    v_metal=("corrugated_iron_02", 0.5, 0.9),
)
NEUTRAL_LIGHTNESS = 0.55  # linear
# in the order of the cells of the sheet: see workshop/blender/rocks.py
ROCKS = [
    "boulder_01",
    "namaqualand_boulder_03",
    "namaqualand_boulder_05",
    "namaqualand_boulder_06",
    "moon_rock_02",
    "rock_moss_set_02",
]
ROCK_CELL = 1024  # pixels
ROCK_LIGHTNESS = 0.22  # linear


def _open(file, side, mode="RGB", smoothing=None):
    with Image.open(file) as picture:
        return picture.convert(mode).resize((side, side), smoothing)


def _photo(name, what, mode="RGB"):
    return _open(FREE_ASSETS / "surfaces" / name / f"{what}.jpg", SIDE, mode, Image.LANCZOS)


def save_ground(name):
    photo = GROUNDS[name]
    height = np.asarray(_photo(photo, "disp", "L"), float)
    lowest, highest = np.percentile(height, (1, 99))
    height = (height - lowest) / max(highest - lowest, 1)
    colour_and_height = np.dstack([np.asarray(_photo(photo, "diff")), to_bytes(height)])
    Image.fromarray(colour_and_height).save(SURFACES / f"{name}_a.png", compress_level=4)
    relief, roughness = np.asarray(_photo(photo, "nor")), np.asarray(_photo(photo, "rough", "L"))
    Image.fromarray(np.dstack([relief[..., :2], roughness])).save(SURFACES / f"{name}_n.png", compress_level=4)


def _save_relief_and_roughness(name, photo):
    _photo(photo, "nor").save(MATERIALS / f"{name}_n.jpg", quality=QUALITY)
    _photo(photo, "rough").save(MATERIALS / f"{name}_r.jpg", quality=QUALITY)


def save_simple_material(name):
    photo = SIMPLE_MATERIALS[name]
    _photo(photo, "diff").save(MATERIALS / f"{name}_c.jpg", quality=QUALITY)
    _save_relief_and_roughness(name, photo)


def _neutral(photo, saturation, contrast=1.0):
    """Colour brought to a known average lightness and to a low saturation: the tint comes from the building."""
    colour = linear(np.asarray(photo, float) / 255)
    lightness = colour.mean(2, keepdims=True)
    colour = (lightness + (colour - lightness) * saturation) / lightness.mean()
    return Image.fromarray(to_bytes(srgb(np.clip((1 + (colour - 1) * contrast) * NEUTRAL_LIGHTNESS, 0, 1))))


def save_neutral_materials():
    """Render, wood, stone, metal and slate of the villages. The simple materials must be there first."""
    for name, (photo, saturation, contrast) in NEUTRAL_MATERIALS.items():
        _neutral(_photo(photo, "diff"), saturation, contrast).save(MATERIALS / f"{name}_c.jpg", quality=QUALITY)
        _save_relief_and_roughness(name, photo)
    with Image.open(MATERIALS / "roof_slate_c.jpg") as slate:
        _neutral(slate.convert("RGB"), 0.4).save(MATERIALS / "v_slate_c.jpg", quality=QUALITY)
    for what in "nr":
        shutil.copy(MATERIALS / f"roof_slate_{what}.jpg", MATERIALS / f"v_slate_{what}.jpg")


def _rock(model):
    """Colour brought to a common average lightness (the tint comes from the terrain, block by block), and relief."""
    folder = FREE_ASSETS / "models" / model / "textures"
    colour, relief = (_open(next(folder.glob(f"*_{what}_1k.jpg")), ROCK_CELL) for what in ("diff", "nor_gl"))
    colour = linear(np.asarray(colour, float) / 255)
    lightness = colour.mean(2, keepdims=True)
    grey = np.median(lightness[lightness > 0.01])  # without the black background
    colour = (lightness + (colour - lightness) * 0.35) * ROCK_LIGHTNESS / grey
    return to_bytes(srgb(colour)), np.asarray(relief)


def grid(pictures, columns):
    """One picture made of several, row after row."""
    rows = [np.hstack(pictures[k : k + columns]) for k in range(0, len(pictures), columns)]
    return Image.fromarray(np.vstack(rows))


def save_rocks():
    colours, reliefs = zip(*map(_rock, ROCKS), strict=True)
    grid(colours, 3).save(SURFACES / "rocks_a.png", compress_level=3)
    grid(reliefs, 3).save(SURFACES / "rocks_n.png", compress_level=3)
