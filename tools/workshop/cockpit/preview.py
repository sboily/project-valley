"""Pictures of a cockpit rendered by Blender, to judge a drawing without starting the game."""

import math
from typing import NamedTuple

import bpy
from mathutils import Vector

from workshop.cockpit.daylight import light_with_sky


class Tint(NamedTuple):
    colour: tuple
    roughness: float
    metal: float = 0


# in the game, the materials come from godot/src/cockpit/cockpit.gd
TINTS = {
    "leather": Tint((0.022, 0.022, 0.024), 0.55),
    "leather_smooth": Tint((0.018, 0.018, 0.02), 0.42),
    "leather_tan": Tint((0.30, 0.13, 0.05), 0.5),
    "leather_red": Tint((0.28, 0.015, 0.015), 0.5),
    "alcantara": Tint((0.03, 0.03, 0.034), 0.95),
    "fabric_black": Tint((0.035, 0.035, 0.038), 0.95),
    "fabric_grey": Tint((0.13, 0.135, 0.145), 0.95),
    "fabric_light": Tint((0.42, 0.41, 0.38), 0.95),
    "plastic": Tint((0.02, 0.02, 0.021), 0.5),
    "plastic_2": Tint((0.035, 0.035, 0.037), 0.4),
    "gloss_black": Tint((0.004, 0.004, 0.005), 0.06),
    "carbon": Tint((0.02, 0.02, 0.022), 0.15),
    "aluminium": Tint((0.55, 0.56, 0.58), 0.3, 1),
    "chrome": Tint((0.8, 0.8, 0.8), 0.08, 1),
    "rubber": Tint((0.01, 0.01, 0.01), 0.8),
    "carpet": Tint((0.02, 0.02, 0.022), 1),
    "joint_black": Tint((0.003, 0.003, 0.003), 0.8),
    "grille": Tint((0.01, 0.01, 0.01), 0.6, 0.3),
    "seam": Tint((0.10, 0.28, 0.75), 0.7),
    "seam_grey": Tint((0.35, 0.36, 0.38), 0.7),
    "seam_light": Tint((0.60, 0.52, 0.40), 0.7),
    "accent": Tint((0.10, 0.28, 0.75), 0.6),
    "red": Tint((0.5, 0.01, 0.01), 0.4),
    "bright": Tint((0.8, 0.8, 0.8), 0.5),
    "white": Tint((0.8, 0.8, 0.8), 0.5),
    "lamp_glass": Tint((0.7, 0.7, 0.68), 0.3),
    "paint": Tint((0.02, 0.1, 0.42), 0.25),
    "mirror": Tint((0.8, 0.8, 0.8), 0.02, 1),
    "cluster_screen": Tint((0.005, 0.005, 0.006), 0.1),
    "center_screen": Tint((0.005, 0.005, 0.006), 0.1),
    "sheet_metal": Tint((0.17, 0.30, 0.20), 0.35),
    "ivory": Tint((0.62, 0.55, 0.40), 0.3),
    "ivory_black": Tint((0.02, 0.018, 0.016), 0.2),
}
FORGOTTEN = Tint((1, 0, 1), 0.5)  # a pink that does not go unnoticed
VARNISHED = ("carbon", "paint", "gloss_black")


class View(NamedTuple):
    """In the frame of the car, from the eye of the driver."""

    place: tuple
    target: tuple
    height: float  # field of view (degrees)
    size: tuple  # pixels


VIEWS = {
    "eye": View((0, 0, 0), (0, -0.07, 1), 62, (1440, 900)),
    "right": View((0, 0, 0), (-0.75, -0.42, 0.8), 62, (1200, 750)),
    "left": View((0, 0, 0), (0.9, -0.25, 0.55), 62, (1200, 750)),
    "rear": View((0, 0, 0.1), (-0.7, -0.2, -1), 70, (1200, 750)),
    "low": View((0, 0, 0), (-0.05, -0.55, 0.75), 50, (1200, 900)),
    "top": View((-0.37, 1.9, -0.5), (-0.37, -1, 0.2), 60, (1200, 1100)),
}
# parts removed to see inside from the top
COVERS = {"headliner", "cross_beam", "sun_visor", "upper_back", "dome_light", "lamp", "button", "rod"}


def render(spec, model, folder, views):
    """Writes <folder>/<car>_<view>.jpg."""
    _light()
    _tint_materials()
    camera = _camera()
    scene = bpy.context.scene
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.6
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 92
    covers = [part.object for part in model.parts if part.object.name.split(".")[0] in COVERS]
    for name in views:
        view = VIEWS[name]
        place, target = (_in_blender(Vector(spec.eye) + Vector(p)) for p in (view.place, view.target))
        camera.location = place
        camera.rotation_euler = (target - place).to_track_quat("-Z", "Y").to_euler()
        camera.data.angle_y = math.radians(view.height)
        scene.render.resolution_x, scene.render.resolution_y = view.size
        for cover in covers:
            cover.hide_render = name == "top"
        scene.render.filepath = f"{folder}/{spec.key}_{name}.jpg"
        bpy.ops.render.render(write_still=True)


def _in_blender(point):
    return Vector((point.x, -point.z, point.y))


def _light():
    """Blue sky and sun."""
    sky = light_with_sky(samples=48)
    sky.ramp.elements[0].color = (0.13, 0.14, 0.11, 1)
    sky.ramp.elements[1].color = (0.55, 0.70, 1.0, 1)
    sky.ramp.elements.new(0.9).color = (0.18, 0.34, 0.75, 1)
    sky.background.inputs[1].default_value = 1.1
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.angle = 0.01
    sun.rotation_euler = (math.radians(48), 0, math.radians(35))
    bpy.context.scene.collection.objects.link(sun)


def _tint_materials():
    for material in bpy.data.materials:
        material.use_nodes = True
        inputs = material.node_tree.nodes["Principled BSDF"].inputs
        tint = TINTS.get(material.name, FORGOTTEN)
        inputs["Base Color"].default_value = (*tint.colour, 1)
        inputs["Roughness"].default_value = tint.roughness
        inputs["Metallic"].default_value = tint.metal
        if material.name in VARNISHED:
            inputs["Coat Weight"].default_value = 1.0
        if material.name == "bright":
            inputs["Emission Color"].default_value = (1, 1, 1, 1)
            inputs["Emission Strength"].default_value = 1.0


def _camera():
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.sensor_fit = "VERTICAL"
    camera.data.clip_start = 0.02
    bpy.context.scene.collection.objects.link(camera)
    bpy.context.scene.camera = camera
    return camera
