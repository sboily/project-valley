"""Writes the file of a cockpit for the game: one node per group of parts, the light of the sky in the vertices."""

import bpy
import numpy as np

from workshop.cars import glb
from workshop.cockpit import daylight
from workshop.cockpit.model import FIXED, OUTSIDE, STEERING

GENERATOR = "13_cockpits.py"  # former name of this step, kept so that the files do not change


def write(model, path):
    glasses = [part for part in model.parts if part.glass]
    mirrors = [glass_primitive(part) for part in glasses]
    nodes = {node: join(model, node) for node in (FIXED, STEERING, OUTSIDE)}
    for part in glasses:
        part.object.hide_render = True
    daylight.bake(nodes.values())
    transforms = {STEERING: np.array(model.steering_frame, float)}
    written = [glb.Node(name, primitives(o), transforms.get(name, np.eye(4))) for name, o in nodes.items()]
    written.append(glb.Node("mirror_glasses", mirrors))
    glb.write(path, written, GENERATOR)
    parts = [primitive for node in written for primitive in node.primitives]
    triangles, vertices = sum(len(p.triangles) for p in parts), sum(len(p.positions) for p in parts)
    print(f"   {triangles} triangles, {vertices} vertices, {path.stat().st_size // 1024} kB")


def join(model, node):
    """Joins the parts of a node into a single object; the glass of the mirrors stays apart."""
    objects = [part.object for part in model.parts if part.node == node and not part.glass]
    bpy.ops.object.select_all(action="DESELECT")
    for item in objects:
        layers = item.data.uv_layers
        if "image" not in layers:
            layers.new(name="image").uv.foreach_set("vector", np.zeros(len(item.data.loops) * 2, "f4"))
        item.select_set(True)
    joined = objects[0]
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.join()
    joined.name = node
    return joined


# ---------------------------------------------------------------- from Blender to glTF
def _read(collection, name, width=1, kind="f4"):
    values = np.empty(len(collection) * width, kind)
    collection.foreach_get(name, values)
    return values.reshape(-1, width) if width > 1 else values


def primitives(joined):
    """One primitive per material; the corners that share everything become one vertex."""
    mesh = joined.data
    mesh.calc_loop_triangles()
    positions = _read(mesh.vertices, "co", 3)
    vertex = _read(mesh.loops, "vertex_index", kind="i4")
    normals = _read(mesh.corner_normals, "vector", 3)
    uv = _read(mesh.uv_layers["image"].uv, "vector", 2)
    light = _read(mesh.color_attributes[daylight.ATTRIBUTE].data, "color", 4)
    colours = _colours(light[:, :3].mean(1), vertex, normals)
    corners = _read(mesh.loop_triangles, "loops", 3, "i4")
    material = _read(mesh.loop_triangles, "material_index", kind="i4")
    pieces = {}
    for rank in np.unique(material):
        loops = corners[material == rank].ravel()
        keys = np.c_[
            vertex[loops], np.round(normals[loops] * 500), np.round(uv[loops] * 4000), colours[loops, 0]
        ].astype(int)
        _, first, triangles = np.unique(keys, axis=0, return_index=True, return_inverse=True)
        kept = loops[first]
        piece = positions[vertex[kept]], normals[kept], uv[kept], triangles.reshape(-1, 3), colours[kept]
        pieces.setdefault(mesh.materials[rank].name, []).append(piece)
    return [_merged(name, parts) for name, parts in pieces.items()]


def _colours(light, vertex, normals):
    """The light as a grey (bytes), averaged over the corners of a vertex that look in the same direction."""
    groups = np.c_[vertex, np.round(normals * 20)].astype(int)
    group = np.unique(groups, axis=0, return_inverse=True)[1].ravel()
    light = (np.bincount(group, light) / np.bincount(group))[group]
    grey = (np.sqrt(np.clip(light, 0, 1)) * 255).round().astype("u1")
    colours = np.repeat(grey[:, None], 4, 1)
    colours[:, 3] = 255
    return colours


def _merged(material, pieces):
    starts = np.cumsum([0] + [len(positions) for positions, *_ in pieces[:-1]])
    positions, normals, uv, triangles, colours = zip(*pieces, strict=True)
    return glb.Primitive(
        material,
        np.concatenate(positions),
        np.concatenate(normals),
        np.concatenate(uv),
        np.concatenate([t + start for t, start in zip(triangles, starts, strict=True)]),
        np.concatenate(colours),
    )


def glass_primitive(part):
    """Mirror: normals of a domed glass, and place in the glass (from 0 to 1) in the image coordinates."""
    mesh = part.object.data
    frame, dome = part.glass
    positions = np.array([v.co[:] for v in mesh.vertices])
    inside = (positions - frame.center) @ frame.axes.T
    side, up, front = frame.axes
    normals = front + (inside[:, :1] * side + inside[:, 1:2] * up) * dome * 2
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    mesh.calc_loop_triangles()
    triangles = np.array([[mesh.loops[k].vertex_index for k in t.loops] for t in mesh.loop_triangles])
    size = np.ptp(inside[:, :2], axis=0)
    white = np.full((len(positions), 4), 255, "u1")
    return glb.Primitive("mirror", positions, normals, inside[:, :2] / size + 0.5, triangles, white)
