"""Photographs trees, grass and facades for the textures of the game, with Cycles. Runs inside Blender:

Blender -b --factory-startup --python tools/workshop/blender/renders.py -- KIND WHICH

    tree 0 to 7         summer tree, 16 angles
    bush 0 to 3         summer bush, 8 angles
    bare 0 to 4         winter tree: 0 to 2, broadleaves without leaves; 3 and 4, larches without needles
    bare_bush 0 to 3    bush without leaves
    snow 0 to 4         where snow settles on the firs and the pines
    garden_tree 0 to 7  tree of the gardens, 16 angles, in summer then in winter
    flower 0 to 9       clump of flowers, 8 angles
    grasses 0 to 7      band of grass: short, medium, tall, in ear, yellow flowers, mixed flowers, large leaves, dry
    facade STYLE        house, chalet, old or modern

Raw results in data/renders/ (see render_files.py), assembled by workshop/textures. The winter plants take the size of
the summer ones, which must be there first.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))  # Blender runs this file by itself
from workshop.blender.facades import render_facade
from workshop.blender.garden_plants import render_flower, render_garden_tree
from workshop.blender.grasses import render_grasses
from workshop.blender.plants import render_bush, render_tree
from workshop.blender.winter_plants import render_bare_bush, render_bare_tree, render_snow
from workshop.paths import RENDERS

KINDS = {
    "tree": render_tree,
    "bush": render_bush,
    "bare": render_bare_tree,
    "bare_bush": render_bare_bush,
    "snow": render_snow,
    "garden_tree": render_garden_tree,
    "flower": render_flower,
    "grasses": render_grasses,
}


def main():
    kind, which = sys.argv[sys.argv.index("--") + 1 :]
    RENDERS.mkdir(parents=True, exist_ok=True)
    if kind == "facade":
        render_facade(which)
    else:
        KINDS[kind](int(which))


if __name__ == "__main__":
    main()
