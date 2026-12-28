"""Complete scene at scale 1:1, to look at in Blender: blender/grenoble-monetier.blend.

One collection per kind of object; the trees are copies of two simple models. The game does not use this file.
"""

import json
import math

import bpy
import numpy as np
from mathutils import Vector

from workshop.blender.materials import Materials
from workshop.blender.meshes import new_object
from workshop.blender.scene_trees import plant_trees
from workshop.blender.tiles import build_distance, build_tile
from workshop.paths import ROOT, ROUTE

FILE = ROOT / "blender" / "grenoble-monetier.blend"
VIEWPOINT = 89.0  # where the camera stands on the route (km)
EYE = 2.2  # height of the camera above the road (m)
LOOK_AHEAD = 5  # points of the route


def _new_collection(name):
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    return collection


def _add_tiles(route, tile_place, materials):
    """One collection per group of meshes, filled tile after tile."""
    root = bpy.context.scene.collection
    collections = {}
    for i, j in route["tiles"] + route["off_corridor"]:
        objects = build_tile(f"{i}_{j}", root, materials, for_game=False, place=tile_place(i, j))
        for group, thing in objects.items():
            if group not in collections:
                collections[group] = _new_collection(group.capitalize())
            root.objects.unlink(thing)
            collections[group].objects.link(thing)


def _add_route(points):
    """The axis of the road, 1.4 m above it: a path for a camera."""
    curve = bpy.data.curves.new("Route", "CURVE")
    curve.dimensions = "3D"
    line = curve.splines.new("POLY")
    line.points.add(len(points) - 1)
    east, up, south = points.T
    line.points.foreach_set("co", np.c_[east, -south, up + 1.4, np.ones(len(points))].astype("f4").ravel())
    new_object("Route", curve, _new_collection("Route"))


def _add_daylight(scene):
    sun = bpy.data.lights.new("Soleil", "SUN")
    sun.energy = 2.3
    sun.angle = 0.01
    new_object("Soleil", sun, scene.collection).rotation_euler = (math.radians(48), 0, math.radians(35))
    scene.world = bpy.data.worlds.new("Ciel")
    if not scene.world.node_tree:
        scene.world.use_nodes = True
    sky = next(node for node in scene.world.node_tree.nodes if node.type == "BACKGROUND")
    sky.inputs[0].default_value = (0.4, 0.54, 0.74, 1)


def _add_camera(scene, points, step):
    """At the height of a driver's eyes, looking along the road."""
    lens = bpy.data.cameras.new("Camera")
    lens.clip_end = 60000
    lens.clip_start = 0.5
    lens.lens = 28
    camera = new_object("Camera", lens, scene.collection)
    scene.camera = camera
    here = min(range(len(points)), key=lambda k: abs(k * step / 1000 - VIEWPOINT))
    ahead = min(here + LOOK_AHEAD, len(points) - 1)
    road, target = (Vector((points[k][0], -points[k][2], points[k][1])) for k in (here, ahead))
    camera.location = road + Vector((0, 0, EYE))
    direction = target + Vector((0, 0, EYE * 0.8)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def _save():
    for window in bpy.data.window_managers[0].windows:
        for area in window.screen.areas:
            if area.type == "VIEW_3D":
                area.spaces[0].clip_end = 100000
    FILE.parent.mkdir(exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(FILE), compress=True)
    bpy.ops.file.make_paths_relative()  # possible only once the file has a place
    bpy.ops.wm.save_mainfile(compress=True)


def build_scene():
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    route = json.loads(ROUTE.read_text())
    (first_column, first_row), size = route["tile_origin"], route["tile"]

    def tile_place(i, j):
        return (i - first_column) * size, (j - first_row) * size, 0

    materials = Materials()
    _add_tiles(route, tile_place, materials)
    build_distance("far.npz", _new_collection("Distant"), "far_", materials)
    plant_trees(_new_collection, tile_place, materials)
    points = np.array(route["points"], "f4")
    _add_route(points)
    _add_daylight(scene)
    _add_camera(scene, points, route["step"])
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    _save()
