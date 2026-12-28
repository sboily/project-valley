"""Models of plants of Poly Haven in Blender: import, and cutting out of the leaves."""

import bpy
import numpy as np

from workshop.paths import FREE_ASSETS

FOLIAGE = ("twig", "leaves")  # words in the names of the materials that hold leaves
LUMINANCE = [0.2126, 0.7152, 0.0722]


def import_meshes(model):
    """Objects of the file that hold a mesh, by name; the scene keeps what it already had."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(FREE_ASSETS / "models" / model / f"{model}.gltf"))
    return [thing for thing in bpy.data.objects if thing not in before and thing.type == "MESH"]


def import_alone(model, name):
    """One object of the file; the other ones are thrown away."""
    meshes = import_meshes(model)
    for thing in meshes:
        if thing.name != name:
            bpy.data.objects.remove(thing)
    return bpy.data.objects[name]


def world_vertices(thing):
    vertices = np.empty(len(thing.data.vertices) * 3, "f4")
    thing.data.vertices.foreach_get("co", vertices)
    matrix = np.array(thing.matrix_world)
    return vertices.reshape(-1, 3) @ matrix[:3, :3].T + matrix[:3, 3]


def surface_node(material):
    """The node that holds the look of a material, if it has one."""
    nodes = material.node_tree.nodes if material.node_tree else ()
    return next((node for node in nodes if node.type == "BSDF_PRINCIPLED"), None)


def _photo_to_cut(material, surface):
    """The photo of leaves of this material, if it has to be cut out."""
    photos = (node.image for node in material.node_tree.nodes if node.type == "TEX_IMAGE" and node.image)
    photo = next((image for image in photos if "_diff" in image.filepath), None)
    leafy = surface.inputs["Alpha"].links or any(word in material.name for word in FOLIAGE)
    return photo if surface.inputs["Base Color"].links and leafy else None


def _luminance(photo):
    pixels = np.empty(len(photo.pixels), "f4")
    photo.pixels.foreach_get(pixels)
    colour = pixels.reshape(-1, 4)[:, :3]
    return np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4) @ LUMINANCE


def cut_out_leaves(strictness=0.33):
    """The photos of leaves and grass are JPEG files on a black background, without transparency: the background and its
    fringe are removed. `strictness`: share of the average lightness of the leaves below which a pixel is background."""
    for material in bpy.data.materials:
        surface = surface_node(material)
        photo = surface and not material.get("sharp") and _photo_to_cut(material, surface)
        if not photo:
            continue
        luminance = _luminance(photo)
        threshold = strictness * luminance[luminance > 0.008].mean()
        background = (luminance < 0.003).mean()
        print("cutout", material.name, f"background {background * 100:.0f} %, threshold {threshold:.3f}")
        material["sharp"] = 1
        if background < 0.05:
            continue
        nodes, links = material.node_tree.nodes, material.node_tree.links
        lightness = nodes.new("ShaderNodeRGBToBW")
        opaque = nodes.new("ShaderNodeMath")
        opaque.operation = "GREATER_THAN"
        opaque.inputs[1].default_value = threshold
        links.new(surface.inputs["Base Color"].links[0].from_socket, lightness.inputs[0])
        links.new(lightness.outputs[0], opaque.inputs[0])
        links.new(opaque.outputs[0], surface.inputs["Alpha"])
