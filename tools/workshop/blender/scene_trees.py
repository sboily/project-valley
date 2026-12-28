"""Trees of the complete scene: two simple models, scattered by geometry nodes over the places of the .trees files."""

import math

import bmesh
import bpy
import numpy as np

from workshop.blender.meshes import Part, build_object, new_object
from workshop.paths import ASSETS

BARK = (0.16, 0.11, 0.075)
NEEDLES_LOW, NEEDLES_HIGH = (0.028, 0.075, 0.034), (0.095, 0.19, 0.075)
FIRST_BROADLEAF = 5 / 8  # species, as stored in the .trees files
MODEL_WIDTH = 0.8  # width of the model for a width of 1 in the .trees files


class _Growth:
    """Vertices, faces and colours of a tree 1 m high."""

    def __init__(self, seed):
        self.random = np.random.default_rng(seed)
        self.vertices, self.faces, self.colours = [], [], []

    def cone(self, bottom, top, radii, sides, colours, teeth=0.0):
        """Trunk, or tier of branches if its top is a point. `teeth`: how much every other corner is drawn in and up."""
        first = len(self.vertices)
        angles = np.arange(sides) * 2 * math.pi / sides + self.random.uniform(0, 1)
        for i, angle in enumerate(angles):
            size = 1 - teeth * (i % 2)
            x, y = math.cos(angle) * radii[0] * size, math.sin(angle) * radii[0] * size
            self.vertices.append((x, y, bottom + teeth * 0.06 * (i % 2)))
            self.colours.append(colours[0])
        if radii[1] == 0:
            self.vertices.append((0, 0, top))
            self.colours.append(colours[1])
            self.faces += [(first + i, first + (i + 1) % sides, first + sides) for i in range(sides)]
            return
        for angle in angles:
            self.vertices.append((math.cos(angle) * radii[1], math.sin(angle) * radii[1], top))
            self.colours.append(colours[1])
        for i in range(sides):
            a, b = first + i, first + (i + 1) % sides
            self.faces += [(a, b, b + sides), (a, b + sides, a + sides)]

    def leaves(self, centre, width, height):
        """A dented ball, lighter at the top."""
        ball = bmesh.new()
        bmesh.ops.create_icosphere(ball, subdivisions=1, radius=1)
        first = len(self.vertices)
        for vertex in ball.verts:
            dent = self.random.uniform(0.85, 1.12)
            x, y, z = vertex.co
            self.vertices.append(
                (centre[0] + x * width * dent, centre[1] + y * width * dent, centre[2] + z * height * dent)
            )
            light = (z + 1) / 2
            self.colours.append((0.045 + 0.1 * light, 0.1 + 0.17 * light, 0.03 + 0.045 * light))
        self.faces += [tuple(first + vertex.index for vertex in face.verts) for face in ball.faces]
        ball.free()


def _conifer():
    tree = _Growth(3)
    tree.cone(0, 0.2, (0.022, 0.018), 5, (BARK, BARK))
    for bottom, top, radius in ((0.1, 0.52, 0.185), (0.3, 0.74, 0.145), (0.52, 1.0, 0.1)):
        tree.cone(bottom, top, (radius, 0), 10, (NEEDLES_LOW, NEEDLES_HIGH), 0.28)
    return tree


def _broadleaf():
    tree = _Growth(5)
    tree.cone(0, 0.4, (0.028, 0.016), 5, (BARK, BARK))
    tree.leaves((0, 0, 0.66), 0.24, 0.33)
    tree.leaves((0.13, 0.06, 0.5), 0.15, 0.17)
    tree.leaves((-0.12, 0.08, 0.54), 0.15, 0.18)
    tree.leaves((0.0, -0.14, 0.5), 0.15, 0.17)
    return tree


def _model(name, tree, collection, materials):
    vertices = np.array(tree.vertices, "f4")
    part = Part(
        materials.get("tree", tinted=True, roughness=1.0),
        vertices,
        np.array(tree.faces, "i4"),
        np.zeros((len(vertices), 2), "f4"),
        colours=np.array(tree.colours, "f4"),
    )
    model = build_object(name, [part], collection, (0, 0, -500))  # out of sight: only its copies are seen
    model.hide_render = True
    return model


def _places(tile_place):
    """Conifers, then broadleaves: x, y, z, width, height, angle. `tile_place`: from a tile to its corner."""
    conifers, broadleaves = [], []
    for file in (ASSETS / "trees").glob("*.trees"):
        # each tree: a 3 x 4 matrix, one row after the other, then its tint and its species
        trees = np.frombuffer(file.read_bytes(), "<f4").reshape(-1, 16)
        corner = np.array(tile_place(*map(int, file.stem.split("_"))))
        places = np.c_[
            np.c_[trees[:, 3], -trees[:, 11], trees[:, 7]] + corner,
            np.hypot(trees[:, 0], trees[:, 2]) * MODEL_WIDTH,
            trees[:, 5],
            np.arctan2(trees[:, 2], trees[:, 0]),
        ]
        is_broadleaf = trees[:, 15] >= FIRST_BROADLEAF
        conifers.append(places[~is_broadleaf])
        broadleaves.append(places[is_broadleaf])
    return np.vstack(conifers), np.vstack(broadleaves)


def _scatter_nodes(name, model):
    """Geometry nodes that put a copy of the model on each point, with its scale and its rotation."""
    group = bpy.data.node_groups.new("Scatter " + name, "GeometryNodeTree")
    group.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    group.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    nodes, links = group.nodes, group.links
    points = nodes.new("NodeGroupInput")
    result = nodes.new("NodeGroupOutput")
    copies = nodes.new("GeometryNodeInstanceOnPoints")
    source = nodes.new("GeometryNodeObjectInfo")
    source.inputs["Object"].default_value = model
    source.inputs["As Instance"].default_value = True
    read = {}
    for attribute in ("scale", "rotation"):
        node = nodes.new("GeometryNodeInputNamedAttribute")
        node.data_type = "FLOAT_VECTOR"
        node.inputs["Name"].default_value = attribute
        read[attribute] = next(out for out in node.outputs if out.enabled and out.name == "Attribute")
    links.new(points.outputs[0], copies.inputs["Points"])
    links.new(source.outputs["Geometry"], copies.inputs["Instance"])
    links.new(read["rotation"], copies.inputs["Rotation"])
    links.new(read["scale"], copies.inputs["Scale"])
    links.new(copies.outputs[0], result.inputs[0])
    points.location, source.location = (-400, 0), (-400, -200)
    copies.location, result.location = (0, 0), (300, 0)
    return group


def _scatter(name, model, places, collection):
    x, y, z, width, height, angle = places.T
    cloud = bpy.data.meshes.new(name)
    cloud.vertices.add(len(places))
    cloud.vertices.foreach_set("co", np.c_[x, y, z].astype("f4").ravel())
    for attribute, values in (("scale", (width, width, height)), ("rotation", (angle * 0, angle * 0, angle))):
        layer = cloud.attributes.new(attribute, "FLOAT_VECTOR", "POINT")
        layer.data.foreach_set("vector", np.stack(values, -1).astype("f4").ravel())
    trees = new_object(name, cloud, collection)
    trees.modifiers.new("Scatter", "NODES").node_group = _scatter_nodes(name, model)


def plant_trees(new_collection, tile_place, materials):
    models = new_collection("Tree models")
    conifer = _model("conifer", _conifer(), models, materials)
    broadleaf = _model("broadleaf", _broadleaf(), models, materials)
    trees = new_collection("Trees")
    conifers, broadleaves = _places(tile_place)
    _scatter("Conifers", conifer, conifers, trees)
    _scatter("Broadleaves", broadleaf, broadleaves, trees)
