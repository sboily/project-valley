"""Trees and bushes in winter, photographed from all sides.

- firs and pines: only the share of snow that each point can hold; the colours are those of the summer;
- broadleaves, larches and bushes: without leaves, drawn branch by branch (workshop/vegetation/bare_trees.py), as big as
  the summer ones that they replace.
"""

from dataclasses import dataclass

import bpy
import numpy as np

from workshop.blender import render_files
from workshop.blender.materials import principled
from workshop.blender.plant_models import cut_out_leaves, import_alone, surface_node
from workshop.blender.plants import BUSH_TURN, TREE_TURN, TREES, Bounds, photograph, snow_share, turn_around
from workshop.blender.studio import clear_objects
from workshop.vegetation import bare_trees

FULL_SNOW = 0.55  # a point whose sky is clear this far up holds all the snow it can (m)


# ---------------------------------------------------------------- snow
def _shine_with_snow(material):
    """The material emits light according to the share of the sky seen upwards and very close: snow settles on the top
    of the branches."""
    surface = surface_node(material)
    if not surface:
        return
    nodes, links = material.node_tree.nodes, material.node_tree.links
    sky = nodes.new("ShaderNodeAmbientOcclusion")
    sky.samples = 16
    sky.inputs["Distance"].default_value = FULL_SNOW
    share = nodes.new("ShaderNodeMath")
    share.operation = "MULTIPLY"
    share.inputs[1].default_value = 1
    links.new(sky.outputs["AO"], share.inputs[0])
    links.new(share.outputs[0], surface.inputs["Emission Strength"])
    surface.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    for link in list(surface.inputs["Normal"].links):
        links.remove(link)
    upwards = nodes.new("ShaderNodeCombineXYZ")
    upwards.inputs[2].default_value = 1
    links.new(upwards.outputs[0], sky.inputs["Normal"])
    if not any(word in material.name for word in ("twig", "leaves", "needle")):  # the bark: only what faces the sky
        geometry, parts = nodes.new("ShaderNodeNewGeometry"), nodes.new("ShaderNodeSeparateXYZ")
        links.new(geometry.outputs["Normal"], parts.inputs[0])
        links.new(parts.outputs[2], share.inputs[1])


def render_snow(k):
    clear_objects()
    tree = import_alone(*TREES[k])
    cut_out_leaves(0.2)
    for material in bpy.data.materials:
        _shine_with_snow(material)
    bounds, name = Bounds.of(tree), f"snowy_tree_{k}"
    snow = np.stack([snow_share(picture) for _, picture in turn_around(bounds, TREE_TURN, name, snow=True)])
    render_files.save_snow(name, snow, bounds.size)
    print("DONE", name, f"share {snow[snow > 8].mean() / 255:.2f}")


# ---------------------------------------------------------------- bare trees and bushes
@dataclass(frozen=True)
class BarePlant:
    """Colours: red, green, blue. The last three only concern the broadleaves and the bushes."""

    summer: str  # the plant that it replaces, already photographed
    seed: int
    trunk_colour: tuple
    twig_colour: tuple
    lichen: tuple
    trunk: float | None = None  # thickness; None: larch
    stems: int = 1
    twigs: int = 0


BARE_TREES = [
    BarePlant("tree_5", 21, (0.105, 0.088, 0.070), (0.150, 0.118, 0.092), (0.20, 0.20, 0.17), 0.20, 1, 1000),
    BarePlant("tree_6", 34, (0.125, 0.112, 0.098), (0.135, 0.105, 0.082), (0.22, 0.22, 0.18), 0.22, 1, 900),
    BarePlant("tree_7", 47, (0.115, 0.098, 0.080), (0.165, 0.118, 0.082), (0.19, 0.19, 0.15), 0.10, 4, 760),
    BarePlant("tree_0", 5, (0.125, 0.092, 0.072), (0.250, 0.185, 0.108), (0.17, 0.18, 0.13)),
    BarePlant("tree_0", 12, (0.115, 0.088, 0.070), (0.235, 0.165, 0.098), (0.17, 0.18, 0.13)),
]
BARE_BUSHES = [
    BarePlant("bush_0", 70, (0.115, 0.098, 0.080), (0.165, 0.118, 0.082), (0.19, 0.19, 0.15), 0.06, 7, 300),
    BarePlant("bush_1", 71, (0.125, 0.112, 0.098), (0.135, 0.105, 0.082), (0.22, 0.22, 0.18), 0.06, 6, 300),
    BarePlant("bush_2", 72, (0.105, 0.088, 0.070), (0.150, 0.118, 0.092), (0.20, 0.20, 0.17), 0.06, 8, 300),
    BarePlant("bush_3", 73, (0.115, 0.098, 0.080), (0.165, 0.118, 0.082), (0.19, 0.19, 0.15), 0.06, 9, 300),
]


def _bark_colours(plant, vertices, thinness, bounds, seed):
    """From the colour of the trunk to that of the twigs, with patches of lichen on the big branches."""
    x, y, z = vertices.T
    thinness = np.clip(thinness, 0, 1)[:, None]
    patches = np.sin(x * 9 / bounds.radius + z * 23 / bounds.height) * np.sin(y * 11 / bounds.radius + 2)
    lichen = np.clip(patches * 0.9, 0, 1)[:, None] * (1 - thinness)
    colour = np.array(plant.trunk_colour) * (1 - thinness) + np.array(plant.twig_colour) * thinness
    colour = colour * (1 - 0.45 * lichen) + np.array(plant.lichen) * 0.45 * lichen
    count = len(vertices)
    return np.c_[colour * np.random.default_rng(seed).uniform(0.8, 1.2, (count, 1)), np.ones(count)]


def _bare_mesh(vertices, faces, materials, colours):
    """`materials`: 0, bark; 1, ridges of snow, which emit light."""
    mesh = bpy.data.meshes.new("bare")
    mesh.vertices.add(len(vertices))
    mesh.vertices.foreach_set("co", vertices.astype("f4").ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.astype("i4").ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(0, faces.size, 4, dtype="i4"))
    mesh.polygons.foreach_set("material_index", materials.astype("i4"))
    mesh.update(calc_edges=True)
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", colours.astype("f4").ravel())
    for snow in (0, 1):
        material = bpy.data.materials.new(f"bare{snow}")
        surface = principled(material)
        colour = material.node_tree.nodes.new("ShaderNodeVertexColor")
        colour.layer_name = "Color"
        material.node_tree.links.new(colour.outputs["Color"], surface.inputs["Base Color"])
        surface.inputs["Emission Color"].default_value = (1, 1, 1, 1)
        surface.inputs["Emission Strength"].default_value = float(snow)
        mesh.materials.append(material)
    return mesh


def _render_bare(name, k, plant, turn):
    clear_objects()
    height, radius = (float(v) for v in render_files.plant_size(plant.summer)[1:])
    bounds = Bounds(np.zeros(3), 0.0, height, radius)
    pixel = 2 * bounds.half_width / turn.height  # m
    if plant.trunk is None:
        branches, snow = bare_trees.larch(plant.seed, height, radius * 1.02, pixel), 0.75
    else:
        shape = plant.trunk, plant.stems, plant.twigs
        branches, snow = bare_trees.broadleaf(plant.seed, height, radius, pixel, *shape), 0.9
    vertices, faces, thinness, materials = bare_trees.tubes(branches, snow)
    colours = _bark_colours(plant, vertices, thinness, bounds, seed=k + 3)
    thing = bpy.data.objects.new("bare", _bare_mesh(vertices, faces, materials, colours))
    bpy.context.scene.collection.objects.link(thing)
    bpy.context.view_layer.update()
    photograph(name, bounds, turn, snow=True)


def render_bare_tree(k):
    _render_bare(f"bare_{k}", k, BARE_TREES[k], TREE_TURN)


def render_bare_bush(k):
    _render_bare(f"bare_bush_{k}", k, BARE_BUSHES[k], BUSH_TURN)
