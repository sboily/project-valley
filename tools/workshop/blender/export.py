"""Turns the meshes of the "geometry" step into glTF files for Godot. Runs inside Blender:

Blender -b --factory-startup --python tools/workshop/blender/export.py -- COMMAND

    tiles K N [i_j,i_j…]   share K of N of the tiles (or of the given ones), into assets/tiles/
    scenery                distant relief, simplified tiles, rocks and objects, into assets/scenery/
    objects                parked cars, picnic table and cars of the traffic only
    scene                  the complete scene, into blender/grenoble-monetier.blend
"""

import json
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))  # Blender runs this file by itself
from workshop.blender.materials import Materials
from workshop.blender.meshes import clear_scene, export_gltf
from workshop.blender.objects import build_objects
from workshop.blender.rocks import build_rocks
from workshop.blender.scene import build_scene
from workshop.blender.tiles import build_distance, build_tile
from workshop.paths import ASSETS, BRANCH, ROUTE


def export_tiles(share, shares, chosen=None):
    route = json.loads(ROUTE.read_text())
    tiles = [f"{i}_{j}" for i, j in route["tiles"] + route["off_corridor"]]
    if chosen:
        tiles = [tile for tile in tiles if tile in chosen.split(",")]
    tiles = tiles[int(share) :: int(shares)]
    for tile in tiles:
        clear_scene()
        build_tile(tile, bpy.context.scene.collection, Materials(bare=True))
        export_gltf(ASSETS / "tiles" / f"{tile}.gltf")
    print("DONE", len(tiles), "tiles")


def export_objects():
    clear_scene()
    build_objects(bpy.context.scene.collection, Materials())
    export_gltf(ASSETS / "scenery" / "objects.gltf")
    print("DONE objects")


def export_scenery():
    for name in ("far", "lod"):
        clear_scene()
        build_distance(f"{name}.npz", bpy.context.scene.collection, f"{name}_", Materials())
        export_gltf(ASSETS / "scenery" / f"{name}.gltf")
    if BRANCH:  # the rocks and the objects are those of the route
        return
    clear_scene()
    build_rocks(bpy.context.scene.collection, Materials())
    export_gltf(ASSETS / "scenery" / "rocks.gltf")
    export_objects()
    print("DONE scenery")


def export_scene():
    clear_scene()
    build_scene()
    print("DONE scene")


COMMANDS = {"tiles": export_tiles, "scenery": export_scenery, "objects": export_objects, "scene": export_scene}


def main():
    command, *options = sys.argv[sys.argv.index("--") + 1 :]
    COMMANDS[command](*options)


if __name__ == "__main__":
    main()
