"""Step "textures": photos of materials, drawings and images computed by Blender become textures ready for Godot.

With the word "winter", only the plants in winter; with "gardens", only the trees of the gardens and the flowers.
"""

import sys
from concurrent.futures import ProcessPoolExecutor

from workshop import godot_import
from workshop.blender.render_files import FACADES
from workshop.paths import BRANCH, TEXTURES
from workshop.textures import cars, drawn, photos, rendered
from workshop.textures.photos import MATERIALS, SURFACES

PROCESSES = 8


def _note_imports():
    """Settings of images that hold several things: exact masks are not compressed; the others are, but the colour under
    their transparent pixels stays as it was drawn."""
    for file in (TEXTURES / "control").glob("*.png"):
        godot_import.raw_texture(file)
    for file in (
        MATERIALS / "signs.png",
        MATERIALS / "shop_signs_c.png",
        SURFACES / "cars_a.png",
        SURFACES / "cars_p.png",
    ):
        if file.exists():
            godot_import.compressed_texture(file, process__fix_alpha_border="false")


def _build_all(pool):
    jobs = [pool.submit(photos.save_ground, name) for name in photos.GROUNDS]
    jobs += [pool.submit(photos.save_simple_material, name) for name in photos.SIMPLE_MATERIALS]
    jobs += [pool.submit(rendered.save_facade, style) for style in FACADES]
    jobs += [pool.submit(job) for job in (rendered.save_grasses, photos.save_rocks, drawn.save_roofs)]
    jobs += [pool.submit(job) for job in (drawn.save_ripples, cars.save_cars)]
    rendered.save_summer_plants(pool)
    rendered.save_winter_plants(pool)
    rendered.save_garden_trees(pool)
    for job in jobs:
        job.result()  # an error stops the step
    photos.save_neutral_materials()
    _note_imports()


def main():
    if BRANCH:  # its materials are those of the route, but for the sheet of the signs
        _note_imports()
        return
    for folder in (SURFACES, MATERIALS):
        folder.mkdir(parents=True, exist_ok=True)
    with ProcessPoolExecutor(PROCESSES) as pool:
        if "winter" in sys.argv:
            rendered.save_winter_plants(pool)
        elif "gardens" in sys.argv:
            rendered.save_flowers(pool)
            rendered.save_garden_trees(pool)
        else:
            _build_all(pool)
    print("textures assembled")
