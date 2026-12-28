"""Light of the sky that comes in through the windows, computed by Cycles and stored in the vertices."""

import math
from typing import NamedTuple

import bpy

ATTRIBUTE = "daylight"
BOUNCES = 3


class Sky(NamedTuple):
    """Two colours, below and above the horizon, and what gives their strength."""

    ramp: bpy.types.ColorRamp
    background: bpy.types.Node


def light_with_sky(samples):
    """Sets Cycles up, on the graphics card when there is one, under a plain sky."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    try:
        preferences = bpy.context.preferences.addons["cycles"].preferences
        preferences.compute_device_type = "METAL"
        preferences.get_devices()
        for device in preferences.devices:
            device.use = True
        scene.cycles.device = "GPU"
    except (KeyError, TypeError, RuntimeError) as error:
        print("no graphics card:", error)
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    background = nodes["Background"]
    gradient = nodes.new("ShaderNodeTexGradient")
    ramp = nodes.new("ShaderNodeValToRGB")
    mapping = nodes.new("ShaderNodeMapping")
    place = nodes.new("ShaderNodeTexCoord")
    mapping.inputs["Rotation"].default_value = (0, math.pi / 2, 0)  # the gradient follows the height
    mapping.inputs["Location"].default_value = (0.5, 0, 0)
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 0.5)
    links.new(place.outputs["Generated"], mapping.inputs[0])
    links.new(mapping.outputs[0], gradient.inputs[0])
    links.new(gradient.outputs[0], ramp.inputs[0])
    links.new(ramp.outputs[0], background.inputs[0])
    horizon = ramp.color_ramp.elements
    horizon[0].position, horizon[1].position = 0.47, 0.53
    return Sky(ramp.color_ramp, background)


def bake(objects):
    """Share of the light of the sky that each corner receives: 1 in the open air, 0 in a recess."""
    sky = light_with_sky(samples=160)
    scene = bpy.context.scene
    scene.cycles.use_denoising = False
    sky.ramp.elements[0].color = (0.30, 0.30, 0.30, 1)
    sky.ramp.elements[1].color = (1, 1, 1, 1)
    scene.cycles.max_bounces = scene.cycles.diffuse_bounces = BOUNCES
    for material in bpy.data.materials:  # all of them grey and matte: only the shapes count
        material.use_nodes = True
        inputs = material.node_tree.nodes["Principled BSDF"].inputs
        inputs["Base Color"].default_value = (0.22, 0.22, 0.22, 1)
        inputs["Specular IOR Level"].default_value = 0
        inputs["Roughness"].default_value = 1
    settings = scene.render.bake
    settings.use_pass_direct = settings.use_pass_indirect = True
    settings.use_pass_color = False
    settings.target = "VERTEX_COLORS"
    for target in objects:
        attributes = target.data.color_attributes
        attributes.active_color = attributes.new(ATTRIBUTE, "FLOAT_COLOR", "CORNER")
        bpy.ops.object.select_all(action="DESELECT")
        target.select_set(True)
        bpy.context.view_layer.objects.active = target
        bpy.ops.object.bake(type="DIFFUSE", target="VERTEX_COLORS")
