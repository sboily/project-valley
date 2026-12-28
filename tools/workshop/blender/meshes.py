"""From NumPy arrays to objects of Blender, and from Blender to glTF files."""

from dataclasses import dataclass

import bpy
import numpy as np

from workshop import godot_import
from workshop.blender.materials import is_tinted


@dataclass
class Part:
    """Triangles of one material. Normals and colours (red, green, blue), if any, are those of the vertices."""

    material: bpy.types.Material
    vertices: np.ndarray
    triangles: np.ndarray
    uv: np.ndarray  # one pair per vertex
    normals: np.ndarray | None = None
    colours: np.ndarray | None = None


def clear_scene():
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    for kind in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for thing in list(kind):
            kind.remove(thing)


def new_object(name, mesh, collection, place=(0, 0, 0)):
    thing = bpy.data.objects.new(name, mesh)
    thing.location = place
    collection.objects.link(thing)
    return thing


def mesh_of(name, vertices, faces):
    """A mesh of faces with any number of corners, without material."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in vertices], [], [tuple(int(i) for i in face) for face in faces])
    mesh.validate()
    mesh.update()
    return mesh


def _fill(mesh, vertices, triangles, materials):
    """`materials`: rank of the material of each triangle."""
    mesh.vertices.add(len(vertices))
    mesh.vertices.foreach_set("co", vertices.astype("f4").ravel())
    mesh.loops.add(triangles.size)
    mesh.loops.foreach_set("vertex_index", triangles.astype("i4").ravel())
    mesh.polygons.add(len(triangles))
    mesh.polygons.foreach_set("loop_start", np.arange(0, triangles.size, 3, dtype="i4"))
    mesh.polygons.foreach_set("material_index", materials)


def _colour_vertices(mesh, parts):
    """White where a part has no colour."""
    colours = [np.ones((len(p.vertices), 3), "f4") if p.colours is None else p.colours for p in parts]
    colours = np.vstack(colours)
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", np.c_[colours, np.ones(len(colours))].astype("f4").ravel())


def build_object(name, parts, collection, place=(0, 0, 0)):
    """One object made of all the parts. Smooth if they all have normals, faceted otherwise."""
    first = np.cumsum([0] + [len(p.vertices) for p in parts])
    triangles = np.vstack([p.triangles + start for p, start in zip(parts, first[:-1], strict=True)])
    ranks = np.concatenate([np.full(len(p.triangles), rank, "i4") for rank, p in enumerate(parts)])
    mesh = bpy.data.meshes.new(name)
    _fill(mesh, np.vstack([p.vertices for p in parts]), triangles, ranks)
    uv = np.vstack([p.uv for p in parts])[triangles.ravel()]
    mesh.uv_layers.new(name="UV").data.foreach_set("uv", uv.astype("f4").ravel())
    if any(p.colours is not None or is_tinted(p.material.name) for p in parts):
        _colour_vertices(mesh, parts)
    for part in parts:
        mesh.materials.append(part.material)
    mesh.update(calc_edges=True)
    mesh.validate(clean_customdata=False)
    smooth = all(p.normals is not None for p in parts)
    mesh.polygons.foreach_set("use_smooth", np.full(len(mesh.polygons), smooth))
    if smooth:
        mesh.normals_split_custom_set_from_vertices(np.vstack([p.normals for p in parts]))
    return new_object(name, mesh, collection, place)


def export_gltf(file):
    """Writes the whole scene; the images stay where they are."""
    file.parent.mkdir(exist_ok=True)
    arrays = file.with_suffix(".bin")
    before = [f.read_bytes() if f.exists() else b"" for f in (file, arrays)]
    bpy.ops.export_scene.gltf(
        filepath=str(file),
        export_format="GLTF_SEPARATE",
        export_keep_originals=True,
        export_animations=False,
        export_skins=False,
        export_morph=False,
        export_cameras=False,
        export_lights=False,
        export_yup=True,
        export_apply=False,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True,
    )
    if file.read_bytes() == before[0] and arrays.read_bytes() != before[1]:
        godot_import.redo(file)  # Godot only watches the .gltf, whose numbers are in the .bin
