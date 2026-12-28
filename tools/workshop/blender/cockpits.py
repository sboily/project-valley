"""Step "cockpits": the inside of the cars, seen from the driver's seat. Everything is drawn here: see workshop/cockpit.

    Blender -b --factory-startup -P tools/workshop/blender/cockpits.py -- [car ...]
    Blender -b --factory-startup -P tools/workshop/blender/cockpits.py -- [car ...] --preview FOLDER eye,right,top

Writes assets/cockpit/<car>.glb: nodes fixed, steering (Godot cuts "_wheel" off the names), outside and mirror_glasses;
front towards +Z, left towards +X, ground at y = 0. Then the grain of the materials, as images. The second form only
renders pictures of the drawings.
"""

import argparse
import sys
import time
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))  # Blender runs this file by itself

from workshop.cockpit import assembly, export, grains, preview
from workshop.cockpit.drawings import SPECS
from workshop.paths import ASSETS

DESTINATION = ASSETS / "cockpit"


def main():
    parser = argparse.ArgumentParser(prog="cockpits.py --")
    parser.add_argument("cars", nargs="*", metavar="car", help=", ".join(SPECS))
    parser.add_argument("--preview", nargs=2, metavar=("FOLDER", "VIEWS"), help=", ".join(preview.VIEWS))
    options = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])
    DESTINATION.mkdir(exist_ok=True)
    for key in options.cars or SPECS:
        start = time.time()
        bpy.ops.wm.read_factory_settings(use_empty=True)
        model = assembly.build(SPECS[key])
        assembly.apply_modifiers(model)
        faces = sum(len(part.object.data.polygons) for part in model.parts)
        print(f"{key} {faces} faces, {len(model.parts)} parts, {time.time() - start:.1f} s", flush=True)
        if options.preview:
            folder, views = options.preview
            preview.render(SPECS[key], model, folder, views.split(","))
        else:
            export.write(model, DESTINATION / f"{key}.glb")
            print(f"   {time.time() - start:.1f} s", flush=True)
    if not options.preview:
        grains.write_grains(DESTINATION)


if __name__ == "__main__":
    main()
