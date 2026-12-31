"""Plants of the gardens (workshop/vegetation/garden_plants.py) photographed from all sides, in summer and in winter."""

import bpy
import numpy as np

from workshop.blender.materials import principled
from workshop.blender.plants import Bounds, Turn, photograph
from workshop.blender.studio import clear_objects
from workshop.blender.winter_plants import shine_with_snow
from workshop.vegetation import garden_plants
from workshop.vegetation.garden_plants import FIRST_BROADLEAF, FLOWERS, SNOW, TREES

TREE_TURN = Turn(16, 256, 512)
FLOWER_TURN = Turn(8, 256, 512, shade=0.22)


def _mesh(growth):
    """Facets with their colours; the material 1, for the ridges of snow, emits light."""
    count = len(growth.corners)
    mesh = bpy.data.meshes.new("garden")
    mesh.vertices.add(count * 4)
    mesh.vertices.foreach_set("co", growth.corners.astype("f4").ravel())
    mesh.loops.add(count * 4)
    mesh.loops.foreach_set("vertex_index", np.arange(count * 4, dtype="i4"))
    mesh.polygons.add(count)
    mesh.polygons.foreach_set("loop_start", np.arange(0, count * 4, 4, dtype="i4"))
    mesh.polygons.foreach_set("material_index", (growth.kinds == SNOW).astype("i4"))
    mesh.update(calc_edges=True)
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    colours = np.c_[growth.colours, np.ones(count)].clip(0.003, 0.95)
    layer.data.foreach_set("color", np.repeat(colours, 4, 0).astype("f4").ravel())
    for snow in (0, 1):
        material = bpy.data.materials.new(f"leaves{snow}")
        surface = principled(material)
        colour = material.node_tree.nodes.new("ShaderNodeVertexColor")
        colour.layer_name = "Color"
        material.node_tree.links.new(colour.outputs["Color"], surface.inputs["Base Color"])
        surface.inputs["Emission Color"].default_value = (1, 1, 1, 1)
        surface.inputs["Emission Strength"].default_value = float(snow)
        mesh.materials.append(material)
    return mesh


def _show(growth):
    clear_objects()
    thing = bpy.data.objects.new("garden", _mesh(growth))
    bpy.context.scene.collection.objects.link(thing)
    bpy.context.view_layer.update()
    return thing


def _pixel(height, radius):
    return 2 * max(2 * radius, height / 2) * 1.03 / TREE_TURN.height


def render_garden_tree(k):
    name = TREES[k]
    leafy = garden_plants.broadleaf if name in garden_plants.BROADLEAVES else None
    height, radius = garden_plants.BROADLEAVES[name][:2] if leafy else (9.0, 2.3)
    thing = _show(garden_plants.tree(name, _pixel(height, radius)))
    bounds = Bounds.of(thing)
    bounds.foot = np.zeros(3)
    photograph(f"garden_tree_{k}", bounds, TREE_TURN)
    if k >= FIRST_BROADLEAF:  # without its leaves, in pictures of the same size
        _show(garden_plants.tree(name, _pixel(height, radius), winter=True))
    else:
        for material in bpy.data.materials:
            shine_with_snow(material)
    photograph(f"garden_tree_winter_{k}", bounds, TREE_TURN, snow=True)


def render_flower(k):
    bounds = Bounds.of(_show(garden_plants.flower(FLOWERS[k])))
    bounds.foot = np.zeros(3)
    photograph(f"flower_{k}", bounds, FLOWER_TURN)
