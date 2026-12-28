"""Parked cars: five unbranded models in few triangles, drawn on the sheet of workshop/cars/traffic_cars.py.

The parts are built in the frame of the model (x = distance to the front bumper, y = offset from the axis, z = height),
then placed as the game wants them: centred, the front towards -y, which is +z in Godot like the cars of the players.
"""

import math

import bmesh
import bpy
import numpy as np

from workshop.blender.meshes import mesh_of, new_object
from workshop.blender.shapes import Shape, joined
from workshop.cars import traffic_cars
from workshop.cars.traffic_cars import WHEEL_CELL, on_sheet

SPOKES = 22  # sides of the wheels and of their arches
ARCH_GAP = 0.05  # between the wheel and its arch (m)
SIDES = (1, -1)
MIRROR_TRIANGLES = [
    (0, 1, 5),
    (0, 5, 4),
    (1, 2, 6),
    (1, 6, 5),
    (2, 3, 7),
    (2, 7, 6),
    (3, 0, 4),
    (3, 4, 7),
    (4, 5, 6),
    (4, 6, 7),
]


def _shell(model):
    """Closed surface laid over the cross-sections, one half per side."""
    stations = traffic_cars.stations(model)
    sections = np.array([traffic_cars.section(model, x) for x in stations])
    count, across = sections.shape[:2]
    along, y, z = np.repeat(stations, across), sections[..., 0].ravel(), sections[..., 1].ravel()
    vertices = np.vstack([np.c_[along, y * side, z] for side in SIDES])

    def rank(station, point, half):
        return station * across + point + half * across * count

    faces = []
    for a in range(count - 1):
        for b in range(across - 1):
            faces += [
                (rank(a, b, 0), rank(a + 1, b, 0), rank(a + 1, b + 1, 0), rank(a, b + 1, 0)),
                (rank(a, b, 1), rank(a, b + 1, 1), rank(a + 1, b + 1, 1), rank(a + 1, b, 1)),
            ]
    end = count - 1
    for b in range(across - 1):
        faces += [
            (rank(0, b, 0), rank(0, b + 1, 0), rank(0, b + 1, 1), rank(0, b, 1)),
            (rank(end, b, 0), rank(end, b, 1), rank(end, b + 1, 1), rank(end, b + 1, 0)),
        ]
    return vertices, faces


def _cut_arches(body, model, collection):
    """Hollows out the body around the wheels. Returns the cylinders used."""
    cylinders = []
    for axle in model.axles:
        for side in SIDES:
            radius = model.wheel_radius + ARCH_GAP
            cylinder = bmesh.new()
            bmesh.ops.create_cone(cylinder, cap_ends=True, segments=SPOKES, radius1=radius, radius2=radius, depth=0.5)
            mesh = bpy.data.meshes.new("c")
            cylinder.to_mesh(mesh)
            cylinder.free()
            place = (axle, side * (model.half_width - 0.24 + 0.25), model.wheel_radius + 0.01)
            tool = new_object("c", mesh, collection, place)
            tool.rotation_euler = (math.pi / 2, 0, 0)
            cylinders.append(tool)
            cut = body.modifiers.new("b", "BOOLEAN")
            cut.operation = "DIFFERENCE"
            cut.object = tool
            cut.solver = "EXACT"
    return cylinders


def _body_mesh(name, model, collection):
    """The body with its wheel arches, not drawn yet."""
    mesh = mesh_of(name, *_shell(model))
    shell = bmesh.new()
    shell.from_mesh(mesh)
    bmesh.ops.remove_doubles(shell, verts=shell.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(shell, edges=shell.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(shell, faces=shell.faces)
    shell.to_mesh(mesh)
    shell.free()
    body = new_object(name, mesh, collection)
    cylinders = _cut_arches(body, model, collection)
    bpy.context.view_layer.update()
    cut = bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    for thing in [*cylinders, body]:
        bpy.data.objects.remove(thing)
    clean = bmesh.new()
    clean.from_mesh(cut)
    bmesh.ops.triangulate(clean, faces=clean.faces)
    bmesh.ops.remove_doubles(clean, verts=clean.verts, dist=5e-4)
    bmesh.ops.dissolve_degenerate(clean, edges=clean.edges, dist=5e-4)
    clean.normal_update()
    vertices = np.array([v.co[:] for v in clean.verts])
    clean.verts.index_update()
    triangles = np.array([[v.index for v in face.verts] for face in clean.faces if len(face.verts) == 3])
    clean.free()
    return Shape(vertices, triangles, np.zeros((len(triangles), 3, 2)))


def _black(cell):
    """Texture coordinates of a dark triangle: the last pixels of the cell of each model."""
    return on_sheet(np.full((3, 2), traffic_cars.CELL - 6.0), cell)


def _body(name, cell, collection):
    model = traffic_cars.MODELS[name]
    body = _body_mesh(name, model, collection).turned_outwards()
    corners = body.vertices[body.triangles]
    normals = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    uv = traffic_cars.texture_coordinates(name, body.vertices, body.triangles, normals)
    x, y, z = corners.mean(1).T
    half_width, radius, sideways = model.half_width, model.wheel_radius, np.abs(normals[:, 1])
    for axle in model.axles:  # the inside of the arches is black
        distance = np.hypot(x - axle, z - radius - 0.01)
        bottom = (sideways > 0.9) & (np.abs(y) < half_width - 0.2)
        rim = (sideways < 0.3) & (distance > radius - 0.02)
        uv[(distance < radius + 0.06) & (np.abs(y) < half_width - 0.001) & (bottom | rim)] = _black(cell)
    return Shape(body.vertices, body.triangles, uv)


def _wheel(model, axle, side):
    """Hollow outer side and tread. Rings of vertices, from the edge of the tyre: 0 outer edge, 1 edge of the rim,
    2 bottom of the rim, 3 and 4 the tread; then the hub."""
    radius, face = model.wheel_radius, side * (model.half_width - 0.03)
    angles = np.arange(SPOKES) * 2 * math.pi / SPOKES

    def ring(size, y):
        return np.c_[axle + np.cos(angles) * size, np.full(SPOKES, y), radius + np.sin(angles) * size]

    def drawn_ring(size):
        return np.c_[256 + np.cos(angles) * size, 256 - np.sin(angles) * size]

    rings = [
        ring(radius - 0.015, face),
        ring(radius * 0.70, face),
        ring(radius * 0.64, face - side * 0.045),
        ring(radius, face - side * 0.02),
        ring(radius, face - side * 0.2),
    ]
    hub = len(rings) * SPOKES
    vertices = np.vstack([*rings, [(axle, face - side * 0.03, radius)]])
    pixels = np.vstack([drawn_ring(size) for size in (249, 178, 165)] + [np.full((2 * SPOKES, 2), 20.0), [(256, 256)]])
    triangles = []
    for a, b in ((0, 1), (1, 2), (3, 0), (4, 3)):
        for i in range(SPOKES):
            j = (i + 1) % SPOKES
            triangles.append((a * SPOKES + i, a * SPOKES + j, b * SPOKES + j))
            triangles.append((a * SPOKES + i, b * SPOKES + j, b * SPOKES + i))
    triangles += [(2 * SPOKES + i, 2 * SPOKES + (i + 1) % SPOKES, hub) for i in range(SPOKES)]
    triangles = np.array(triangles)
    if side > 0:
        triangles = triangles[:, ::-1]
    uv = on_sheet(pixels[triangles], WHEEL_CELL)
    tread = (triangles >= 3 * SPOKES).any(1) & (triangles < hub).all(1)
    uv[tread] = on_sheet(np.array([20.0, 20.0]), WHEEL_CELL)
    return Shape(vertices, triangles, uv)


def _mirror(name, cell, side):
    model = traffic_cars.MODELS[name]
    van = name == "van"
    x = 1.12 if van else model.windscreen[0] + 0.22
    z = float(np.interp(x, *np.array(model.belt_line).T)) + 0.10
    half_height = 0.17 if van else 0.075
    inner, outer = model.half_width * 0.93, model.half_width + 0.17
    outline = ((-0.07, -half_height), (0.06, -half_height), (0.05, half_height), (-0.05, half_height))
    vertices = [
        (x + dx * size, side * y, z + dz * size) for y, size in ((inner, 0.4), (outer, 1.0)) for dx, dz in outline
    ]
    triangles = np.array(MIRROR_TRIANGLES)
    if side > 0:
        triangles = triangles[:, ::-1]
    if van:
        uv = _black(cell)[0]
    else:  # a painted spot of the roof, just behind the windscreen
        scale = traffic_cars.views(model).top.scale
        uv = on_sheet(np.array([4 + (model.windscreen[1] + 0.5) * scale, 456 + 30.0]), cell)
    return Shape(np.array(vertices), triangles, np.broadcast_to(uv, (len(triangles), 3, 2)))


def _placed(shape, model):
    x, y, z = shape.vertices.T
    return Shape(np.c_[y, x - model.length / 2, z], shape.triangles, shape.uv)


def _facing_out(wheel):
    """A wheel is hollow at the back: only its disc, the last triangle, tells which side is seen."""
    a, b, c = wheel.vertices[wheel.triangles[-1]]
    outwards = np.cross(b - a, c - a)[0] * wheel.vertices[:, 0].mean() > 0
    return wheel if outwards else wheel.flipped()


def _unit_wheel(wheel, model):
    """Radius 1, centred, its outer side at x = 0."""
    vertices = wheel.vertices / model.wheel_radius
    low, high = vertices.min(0), vertices.max(0)
    centre = np.r_[high[0], (high[1] + low[1]) / 2, (high[2] + low[2]) / 2]
    return Shape(vertices - centre, wheel.triangles, wheel.uv)


def car_shapes(collection):
    """By name: the whole cars (object_0 to object_4), then what the traffic needs, whose wheels turn: the bodies alone
    and one wheel."""
    whole, apart = {}, {}
    for cell, name in enumerate(traffic_cars.NAMES):
        model = traffic_cars.MODELS[name]
        body = _placed(_body(name, cell, collection), model).turned_outwards()
        wheels = [_facing_out(_placed(_wheel(model, axle, side), model)) for axle in model.axles for side in SIDES]
        mirrors = [_placed(_mirror(name, cell, side), model).turned_outwards() for side in SIDES]
        whole[f"object_{cell}"] = joined([body, *wheels, *mirrors])
        apart[f"body_{cell}"] = joined([body, *mirrors])
        if name == "compact":
            apart["wheel"] = _unit_wheel(wheels[0], model)
    return whole, apart
