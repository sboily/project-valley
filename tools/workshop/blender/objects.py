"""Objects that the game sets down along the road: parked cars, picnic table, and the cars of the traffic."""

import math

import numpy as np

from workshop.blender.meshes import mesh_of, new_object
from workshop.blender.parked_cars import car_shapes
from workshop.blender.picnic_table import table_shape

SHARP_CAR, SHARP_TABLE = 34, 10  # beyond this angle between two faces, their edge is sharp (degrees)


def _add(name, shape, sharp, collection, material):
    count = len(shape.triangles)
    mesh = mesh_of(name, shape.vertices, shape.triangles)
    corners = np.empty(count * 3, "i4")
    mesh.loops.foreach_get("vertex_index", corners)
    if not np.array_equal(corners.reshape(-1, 3), shape.triangles):
        raise ValueError(f"{name}: Blender changed the triangles, which no longer match their texture coordinates")
    mesh.uv_layers.new(name="UV").data.foreach_set("uv", shape.uv.astype("f4").ravel())
    mesh.materials.append(material)
    mesh.polygons.foreach_set("use_smooth", np.ones(count, bool))
    mesh.set_sharp_from_angle(angle=math.radians(sharp))
    mesh.update()
    new_object(name, mesh, collection)
    print("object", name, count, "faces")


def build_objects(collection, materials):
    """object_0…: parked cars, then the picnic table; body_…, wheel_… and ski_box: cars of the traffic."""
    material = materials.get("car", colour=(0.5, 0.5, 0.5, 1))
    whole_cars, parts = car_shapes(collection)
    for name, shape in whole_cars.items():
        _add(name, shape, SHARP_CAR, collection, material)
    _add(f"object_{len(whole_cars)}", table_shape(), SHARP_TABLE, collection, material)
    for name, shape in parts.items():
        _add(name, shape, SHARP_CAR, collection, material)
