"""Six rocks of Poly Haven, lightened, 1 m wide and standing on z = 0, each in a detailed and a simple version.

Their textures share one sheet of 3 x 2 cells, put together by workshop/textures.
"""

import bmesh
import bpy
import numpy as np

from workshop.blender.meshes import new_object
from workshop.paths import FREE_ASSETS

# model, name of the object in its file; in the order of the cells of the sheet
ROCKS = [
    ("boulder_01", "boulder_01"),
    ("namaqualand_boulder_03", "boulder_03_LOD0"),
    ("namaqualand_boulder_05", "namaqualand_boulder_05"),
    ("namaqualand_boulder_06", "namaqualand_boulder_06"),
    ("moon_rock_02", "moon_rock_02_LOD0"),
    ("rock_moss_set_02", "rock_moss_set_02_rock08"),
]
DETAILED, SIMPLE = 420, 90  # triangles


def _import_rock(model, name, collection):
    """The object alone, without the frames and the other objects of its file."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(FREE_ASSETS / "models" / model / f"{model}.gltf"))
    imported = [thing for thing in bpy.data.objects if thing not in before]
    rock = next(thing for thing in imported if thing.type == "MESH" and thing.name.split(".")[0] == name)
    rock.data.transform(rock.matrix_world)
    for thing in imported:
        if thing is not rock:
            bpy.data.objects.remove(thing)
    rock.parent = None
    rock.matrix_world.identity()
    if rock.name not in collection.objects:
        collection.objects.link(rock)
    return rock


def _lighten(rock, triangles):
    """Consumes the object and returns a mesh of about this many triangles."""
    mesh = bmesh.new()
    mesh.from_mesh(rock.data)
    bmesh.ops.remove_doubles(mesh, verts=mesh.verts, dist=1e-4)
    mesh.to_mesh(rock.data)
    mesh.free()
    simplify = rock.modifiers.new("d", "DECIMATE")
    simplify.ratio = min(1, triangles / sum(len(face.vertices) - 2 for face in rock.data.polygons))
    bpy.context.view_layer.update()
    light = bpy.data.meshes.new_from_object(rock.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(rock)
    return light


def _stand_up(mesh):
    """1 m wide, centred, its lowest point at z = 0. Returns its height."""
    vertices = np.empty(len(mesh.vertices) * 3, "f4")
    mesh.vertices.foreach_get("co", vertices)
    vertices = vertices.reshape(-1, 3)
    low, high = vertices.min(0), vertices.max(0)
    width = max(high[0] - low[0], high[1] - low[1])
    vertices = (vertices - [(low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]]) / width
    mesh.vertices.foreach_set("co", vertices.astype("f4").ravel())
    return vertices[:, 2].max()


def _dress(mesh, cell, material):
    """Moves the texture coordinates into the cell of the sheet, and leaves nothing else than them."""
    layer = mesh.uv_layers[0]
    uv = np.empty(len(layer.data) * 2, "f4")
    layer.data.foreach_get("uv", uv)
    uv = np.clip(uv.reshape(-1, 2), 0, 1)
    uv = np.c_[(cell % 3 + uv[:, 0]) / 3, (1 - cell // 3 + uv[:, 1]) / 2]
    layer.data.foreach_set("uv", uv.astype("f4").ravel())
    while len(mesh.uv_layers) > 1:
        mesh.uv_layers.remove(mesh.uv_layers[-1])
    for colours in list(mesh.color_attributes):
        mesh.color_attributes.remove(colours)
    mesh.materials.clear()
    mesh.materials.append(material)
    mesh.polygons.foreach_set("material_index", np.zeros(len(mesh.polygons), "i4"))
    mesh.polygons.foreach_set("use_smooth", np.ones(len(mesh.polygons), bool))
    mesh.update()


def build_rocks(collection, materials):
    """Objects rock_0 to rock_5, detailed, and rock_6 to rock_11, the same ones simplified."""
    material = materials.get("boulder", colour=(0.4, 0.4, 0.4, 1))
    for cell, (model, name) in enumerate(ROCKS):
        for triangles, first in ((DETAILED, 0), (SIMPLE, len(ROCKS))):
            rock = _import_rock(model, name, collection)
            before = len(rock.data.polygons)
            mesh = _lighten(rock, triangles)
            height = _stand_up(mesh)
            _dress(mesh, cell, material)
            new_object(f"rock_{cell + first}", mesh, collection)
            print("boulder", model, before, "->", len(mesh.polygons), f"faces, height {height:.2f}")
