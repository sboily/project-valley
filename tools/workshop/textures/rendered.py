"""Textures made from the images that Blender computed (data/renders/): facades, trees, bushes, grass.

A sheet of plants has one row per species and one column per angle. In winter the blue of its relief carries the share
of snow: the game finds the third component of the normal from the other two.
"""

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

from workshop import godot_import
from workshop.blender import render_files
from workshop.blender.render_files import FRAME, GLASS, SHUTTER, GrassBand, PlantViews
from workshop.gardens.species import PINE, ROWS
from workshop.textures.colours import grey, srgb, to_bytes
from workshop.textures.photos import MATERIALS, SIDE, SURFACES, grid
from workshop.vegetation.garden_plants import FLOWERS, TREES

WALL_ROUGHNESS = 0.92
ROUGHNESS = {GLASS: 0.07, FRAME: 0.5, SHUTTER: 0.75}
FACADE_QUALITY = 93  # of the JPEG files
TINTS = {"tree_5": np.array([0.76, 0.74, 0.80])}  # broadleaves: summer green, less yellow
SUMMER_NORMALS = 256, 512  # pixels
BLADE_LIGHTNESS = 0.10  # average, linear: see grass.gdshader


def save_facade(style):
    facade = render_files.Facade.load(f"facade_{style}")
    kinds = np.rint(facade.kinds)
    roughness = np.select([kinds == kind for kind in ROUGHNESS], list(ROUGHNESS.values()), WALL_ROUGHNESS)
    roughness = gaussian_filter(roughness, 0.7)
    pictures = dict(c=srgb(facade.colour), n=facade.normals * 0.5 + 0.5, r=grey(roughness))
    for what, picture in pictures.items():
        picture = Image.fromarray(to_bytes(picture)).resize((SIDE, SIDE), Image.LANCZOS)
        picture.save(MATERIALS / f"facade_{style}_{what}.jpg", quality=FACADE_QUALITY)


# ---------------------------------------------------------------- plants
def _nearest(known):
    """Indices that give each pixel the value of the nearest known one. Without this, the colour of the transparent
    pixels would draw a dark fringe around the foliage."""
    return tuple(distance_transform_edt(~known, return_distances=False, return_indices=True))


def _nearest_leaf(opacity):
    return _nearest(opacity >= (0.5 if (opacity >= 0.5).any() else opacity.max()))


def _shrunk(picture, size):
    return np.asarray(Image.fromarray(to_bytes(picture)).resize(size, Image.BOX))


def _summer_row(name):
    """Row of the sheet of colours, row of the sheet of normals, half width of a picture / height of the plant."""
    views = PlantViews.load(name)
    colours, normals = [], []
    for picture, normal in zip(views.colour, views.normals, strict=True):
        colour, opacity = picture[..., :3], picture[..., 3]
        if name in TINTS:
            colour = colour * TINTS[name]
        nearest = _nearest_leaf(opacity)
        colours.append(np.dstack([to_bytes(srgb(colour)[nearest]), to_bytes(opacity)]))
        normals.append(_shrunk(normal[nearest] * 0.5 + 0.5, SUMMER_NORMALS))
    return np.hstack(colours), np.hstack(normals), float(views.size[0])


def _winter_row(names):
    """The same, with snow. `names`: the plant, and the file that holds its snow."""
    plant, snow_file = names
    views = PlantViews.load(plant)
    snows = views.snow if snow_file == plant else PlantViews.load(snow_file).snow
    colours, normals = [], []
    for picture, normal, snow in zip(views.colour, views.normals, snows, strict=True):
        colour, opacity = picture[..., :3], picture[..., 3]
        nearest = _nearest_leaf(opacity)
        colours.append(np.dstack([to_bytes(srgb(colour)[nearest]), to_bytes(opacity)]))
        height, width = opacity.shape
        relief = np.dstack([normal[..., :2] * 0.5 + 0.5, snow / 255.0])[nearest]
        normals.append(_shrunk(relief, (width // 2, height // 2)))
    return np.hstack(colours), np.hstack(normals), float(views.size[0])


def _save_sheet(name, rows):
    """Returns the files. The proportions are for the shaders and the game, which place the pictures."""
    colours, normals, proportions = zip(*rows, strict=True)
    print(f"{name}, proportions:", [round(proportion, 4) for proportion in proportions])
    files = SURFACES / f"{name}_a.png", SURFACES / f"{name}_n.png"
    for file, pictures in zip(files, (colours, normals), strict=True):
        Image.fromarray(np.vstack(pictures)).save(file, compress_level=3)
    return files


def save_summer_plants(pool):
    _save_sheet("trees", pool.map(_summer_row, [f"tree_{k}" for k in range(render_files.TREES)]))
    _save_sheet("bushes", pool.map(_summer_row, [f"bush_{k}" for k in range(render_files.BUSHES)]))
    save_flowers(pool)


def save_flowers(pool):
    _save_sheet("flowers", pool.map(_summer_row, [f"flower_{k}" for k in range(len(FLOWERS))]))


def save_garden_trees(pool):
    """Trees of workshop/vegetation/garden_plants.py, with a pine of Poly Haven among them: see gardens/species.py."""
    for season, end in (("garden", ""), ("garden_winter", "_winter")):
        names = [f"garden_tree{end}_{TREES.index(name)}" if name in TREES else name for name in ROWS]
        for file in _save_sheet(season, pool.map(_garden_row, names, [bool(end)] * len(names))):
            godot_import.compressed_texture(file, process__fix_alpha_border="false")


def _garden_row(name, winter):
    if name != PINE:
        return _winter_row((name, name)) if winter else _summer_row(name)
    # it was photographed twice as large as the others
    colours, normals, proportion = _winter_row((name, f"snowy_{name}")) if winter else _summer_row(name)
    return _halved(colours), _halved(normals) if winter else normals, proportion


def _halved(picture):
    height, width = picture.shape[:2]
    return np.asarray(Image.fromarray(picture).resize((width // 2, height // 2), Image.BOX))


def save_winter_plants(pool):
    """Trees: firs and pines of the other seasons, then bare broadleaves, then bare larches."""
    evergreens = [(f"tree_{k}", f"snowy_tree_{k}") for k in range(render_files.SNOWY_TREES)]
    bare_trees = [(f"bare_{k}", f"bare_{k}") for k in range(render_files.BARE_TREES)]
    bare_bushes = [(f"bare_bush_{k}", f"bare_bush_{k}") for k in range(render_files.BUSHES)]
    for name, plants in (("trees_winter", evergreens + bare_trees), ("bushes_winter", bare_bushes)):
        for file in _save_sheet(name, pool.map(_winter_row, plants)):
            godot_import.compressed_texture(file, process__fix_alpha_border="false")


# ---------------------------------------------------------------- grass
def _grass(name):
    """The dark pixels at the edge of the blades take the colour of their neighbour, and all the bands the same
    lightness; petals keep theirs."""
    band = GrassBand.load(name)
    colour, opacity = band.colour[..., :3], band.colour[..., 3]
    light = np.clip(band.light, 0, 1)
    lightness = colour.mean(2)
    cover = np.where(opacity > 0.5, 1.0, 0.0)
    around = gaussian_filter(lightness * cover, 6) / np.maximum(gaussian_filter(cover, 6), 1e-3)
    nearest = _nearest((opacity > 0.75) & (lightness > 0.5 * around))
    colour = colour[nearest] * (0.65 + 0.35 * light)[..., None]
    red, green, blue = np.moveaxis(colour, -1, 0)
    petal = np.maximum(np.maximum(red - green * 1.15, blue - green * 0.9), colour.min(2) - 0.3) > 0.03
    blade = (opacity > 0.5) & ~petal
    gain = BLADE_LIGHTNESS / np.median((colour @ [0.3, 0.6, 0.1])[blade])
    colour = np.where(petal[..., None], colour, colour * gain)
    return np.dstack([to_bytes(srgb(colour)), to_bytes(np.clip(opacity * 1.15, 0, 1))])


def save_grasses():
    grid([_grass(f"grasses_{k}") for k in range(render_files.GRASSES)], 2).save(SURFACES / "grasses.png")
