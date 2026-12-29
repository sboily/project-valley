"""Parked cars and traffic: the unbranded models of workshop/cars/traffic_cars.py, in few triangles.

The parts are built in the frame of the model (x = distance to the front bumper, y = offset from the axis, z = height),
then placed as the game wants them: centred, the front towards -y, which is +z in Godot like the cars of the players.
"""

import math

import bmesh
import bpy
import numpy as np

from workshop.blender.meshes import mesh_of, new_object
from workshop.blender.shapes import Shape, joined
from workshop.cars.sheet import CENTRES, RIM, TYRE_EDGE, WHEEL_CELL, on_sheet, swatch
from workshop.cars.traffic_cars import MODELS, NAMES
from workshop.cars.traffic_shape import main_lines, section, stations, texture_coordinates

SPOKES = 26  # sides of the wheels and of their arches
ARCH_GAP = 0.05  # between the wheel and its arch (m)
SIDES = (1, -1)
BEVEL = 0.05  # of the edges of the boxes (m)
CORNERS = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
BLOCK_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
BLOCK_TRIANGLES = np.array([(a, *pair) for a, b, c, d in BLOCK_FACES for pair in ((b, c), (c, d))])


# ---------------------------------------------------------------- body
def _shell(model):
    """Closed surface laid over the cross-sections, one half per side."""
    places = stations(model)
    sections = np.array([section(model, x) for x in places])
    count, across = sections.shape[:2]
    along, y, z = np.repeat(places, across), sections[..., 0].ravel(), sections[..., 1].ravel()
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


def _box_shell(box):
    """The outline of a box, stretched across the car; its long edges are cut off."""
    outline = np.array(box.outline, float)
    to_next = np.roll(outline, -1, 0) - outline
    to_next /= np.hypot(*to_next.T)[:, None]
    inwards = np.c_[to_next[:, 1], -to_next[:, 0]]
    if np.sum(outline[:, 0] * np.roll(outline[:, 1], -1) - np.roll(outline[:, 0], -1) * outline[:, 1]) > 0:
        inwards = -inwards
    corner = inwards + np.roll(inwards, 1, 0)
    corner /= np.maximum((corner * inwards).sum(1), 0.5)[:, None]
    smaller, count = outline + corner * BEVEL, len(outline)
    rings = (
        (smaller, -box.half_width),
        (outline, BEVEL - box.half_width),
        (outline, box.half_width - BEVEL),
        (smaller, box.half_width),
    )
    vertices = np.vstack([np.c_[ring[:, 0], np.full(count, y), ring[:, 1]] for ring, y in rings])
    faces = [
        (r * count + i, r * count + (i + 1) % count, (r + 1) * count + (i + 1) % count, (r + 1) * count + i)
        for r in range(3)
        for i in range(count)
    ]
    return vertices, [*faces, tuple(range(count)), tuple(range(3 * count, 4 * count))]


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


def _body_mesh(name, shell_of, model, collection):
    """The body or the box of a model, with its wheel arches, not drawn yet."""
    mesh = mesh_of(name, *shell_of)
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


def _body(name, collection):
    """The body, and what stands behind the cab."""
    model = MODELS[name]
    parts = [_dressed(name, _body_mesh(name, _shell(model), model, collection))]
    if model.box:
        parts.append(_dressed(name, _body_mesh(name, _box_shell(model.box), model, collection)))
        low, end = model.box.outline[0][1], model.length - 0.15
        start = model.body_end - 0.3
        chassis = (start + end) / 2, 0, (low + model.underside) / 2 + 0.1
        size = (end - start) / 2, model.half_width * 0.55, (low - model.underside) / 2
        parts.append(_block(chassis, size, swatch("dark", NAMES.index(name))))
        if low > 0.9:  # its rear lights are under the box, on a beam
            beam = _block((model.length - 0.05, 0, low - 0.23), (0.04, model.box.half_width - 0.04, 0.13), 0.0)
            parts.append(_dressed(name, beam))
    return joined(parts)


def _dressed(name, shape):
    """With its place on the sheet; the inside of the wheel arches is black."""
    model, body = MODELS[name], shape.turned_outwards()
    corners = body.vertices[body.triangles]
    normals = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    uv = texture_coordinates(name, body.vertices, body.triangles, normals)
    x, y, z = corners.mean(1).T
    half_width, radius, sideways = model.half_width, model.wheel_radius, np.abs(normals[:, 1])
    for axle in model.axles:
        distance = np.hypot(x - axle, z - radius - 0.01)
        bottom = (sideways > 0.9) & (np.abs(y) < half_width - 0.2)
        rim = (sideways < 0.3) & (distance > radius - 0.02)
        uv[(distance < radius + 0.06) & (np.abs(y) < half_width + model.flare) & (bottom | rim)] = swatch(
            "dark", NAMES.index(name)
        )
    return Shape(body.vertices, body.triangles, uv)


def _block(centre, half_size, uv, slope=0.0):
    """Plain block; slope: how much its far end rises (m)."""
    vertices = CORNERS * half_size + centre
    vertices[:, 2] += (CORNERS[:, 0] > 0) * slope
    shape = Shape(vertices, BLOCK_TRIANGLES, np.zeros((len(BLOCK_TRIANGLES), 3, 2)) + uv)
    return shape.turned_outwards()


# ---------------------------------------------------------------- wheels and accessories
def _wheel(model, axle, side, design):
    """Hollow outer side and tread. Rings of vertices, from the edge of the tyre: 0 outer edge, 1 edge of the rim,
    2 bottom of the rim, 3 and 4 the tread; then the hub. design: rank of its picture."""
    radius, face = model.wheel_radius, side * (model.half_width + 0.6 * model.flare - 0.03)
    angles = np.arange(SPOKES) * 2 * math.pi / SPOKES

    def ring(size, y):
        return np.c_[axle + np.cos(angles) * size, np.full(SPOKES, y), radius + np.sin(angles) * size]

    def drawn_ring(size):
        return CENTRES[design] + np.c_[np.cos(angles) * size, -np.sin(angles) * size]

    rings = [
        ring(radius * 0.955, face),
        ring(radius * RIM / TYRE_EDGE, face - side * 0.012),
        ring(radius * 0.66, face - side * 0.05),
        ring(radius, face - side * 0.03),
        ring(radius, face - side * 0.21),
    ]
    hub = len(rings) * SPOKES
    vertices = np.vstack([*rings, [(axle, face - side * 0.022, radius)]])
    pixels = np.vstack(
        [drawn_ring(size) for size in (TYRE_EDGE - 6, RIM, RIM - 14)]
        + [np.full((2 * SPOKES, 2), 20.0), [CENTRES[design]]]
    )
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


def _mirror_case(middle, half_size, uv):
    """Rounded towards the front, flat behind."""
    corners = np.array([(1, 0.55), (0.65, 1), (-0.65, 1), (-1, 0.55), (-1, -0.6), (-0.65, -1), (0.65, -1), (1, -0.6)])
    rings = [
        np.c_[np.full(8, s), corners * half_size * share] for s, share in ((0.03, 1), (-0.03, 0.96), (-0.075, 0.6))
    ]
    return _tube(np.vstack(rings) + middle, 8, uv)


def _tube(vertices, around, uv):
    """Solid laid over rings of `around` points each, closed at both ends."""
    last = len(vertices) - around
    triangles = [(0, i + 1, i) for i in range(1, around - 1)]
    triangles += [(last, last + i, last + i + 1) for i in range(1, around - 1)]
    for first in range(0, last, around):
        for i in range(around):
            a, b = first + i, first + (i + 1) % around
            triangles += [(a, b, b + around), (a, b + around, a + around)]
    return Shape(vertices, np.array(triangles), np.zeros((len(triangles), 3, 2)) + uv).turned_outwards()


def _mirror(name, side):
    model, cell = MODELS[name], NAMES.index(name)
    tall = model.over_glass > 0.15  # like those of vans
    x = model.windscreen[0] + (0.2 if tall or model.front == "round" else 0.24)
    lines = main_lines(model, x)
    z = float(lines.belt) + (0.26 if tall else 0.10)
    half_height = 0.17 if tall else 0.075
    if model.front == "lorry":
        x, z = model.windscreen[1] - 0.12, float(lines.roof) * 0.5 + 0.95
    start, width = float(lines.half_width) * 0.93, 0.16 if tall else 0.13
    case, arm = swatch("black" if tall or model.raised else "paint", cell), swatch("black", cell)
    middle = np.array([x, side * (start + 0.08 + width / 2), z])
    parts = [
        _block((x, side * (start + 0.05), z - half_height * 0.7), (0.03, 0.09, 0.02), arm),
        _mirror_case(middle, (width / 2, half_height), case),
        _block(middle + (0.028, 0, 0), (0.006, width / 2 - 0.016, half_height - 0.016), swatch("glass", cell)),
    ]
    return joined(parts)


def _accessories(name):
    """Roof bars, spare wheel, step of the motorhomes."""
    model, cell = MODELS[name], NAMES.index(name)
    parts = []
    if model.roof_bars:
        start, end = model.windscreen[1] + 0.3, model.rear_window[0] - 0.12
        places = np.linspace(start, end, 5)
        lines = main_lines(model, places)
        uv = swatch(model.roof_bars, cell)
        for side in SIDES:
            y = side * (float(lines.roof_half_width.min()) - 0.07)
            for a in range(4):
                x, rise = (places[a] + places[a + 1]) / 2, lines.roof[a + 1] - lines.roof[a]
                half = (places[a + 1] - places[a]) / 2
                parts.append(_block((x, y, lines.roof[a] + 0.055), (half, 0.018, 0.012), uv, rise))
            for a in (0, 4):
                parts.append(_block((places[a], y, lines.roof[a] + 0.02), (0.05, 0.018, 0.035), uv))
    if model.spare_wheel:
        wheel = _wheel(model, 0.0, 1, model.wheel)
        x, y, z = wheel.vertices.T
        behind = np.c_[y - y.min() + model.length - 0.05, -x + 0.12, z - model.wheel_radius + 1.0]
        parts.append(_facing(Shape(behind, wheel.triangles, wheel.uv), 0))
    return parts


# ---------------------------------------------------------------- whole cars
def _placed(shape, model):
    """Turned as the game wants it: this mirrors nothing, the triangles still face outwards."""
    x, y, z = shape.vertices.T
    return Shape(np.c_[y, x - model.length / 2, z], shape.triangles, shape.uv).flipped()


def _facing(wheel, axis):
    """A wheel is hollow at the back: only its disc, the last triangle, tells which side is seen. axis: of the wheel."""
    a, b, c = wheel.vertices[wheel.triangles[-1]]
    outwards = np.cross(b - a, c - a)[axis] * wheel.vertices[:, axis].mean() > 0
    return wheel if outwards else wheel.flipped()


def _unit_wheel(wheel, model):
    """Radius 1, centred, its outer side at x = 0."""
    vertices = wheel.vertices / model.wheel_radius
    low, high = vertices.min(0), vertices.max(0)
    centre = np.r_[high[0], (high[1] + low[1]) / 2, (high[2] + low[2]) / 2]
    return Shape(vertices - centre, wheel.triangles, wheel.uv)


def ski_box():
    """Set on the roof of some cars; its origin is the middle of its underside, the length along y."""
    uv = swatch("paint", 0)
    sections = ((-0.95, 0.20, 0.10), (-0.80, 0.33, 0.26), (0.55, 0.38, 0.34), (0.90, 0.34, 0.22), (1.0, 0.22, 0.10))
    ring = np.array([(-1, 0.0), (-1, 0.55), (-0.72, 0.95), (0, 1.05), (0.72, 0.95), (1, 0.55), (1, 0.0)])
    rings = [np.c_[ring[:, 0] * w, np.full(len(ring), y), 0.05 + ring[:, 1] * h] for y, w, h in sections]
    parts = [_tube(np.vstack(rings), len(ring), uv)]
    for y in (-0.42, 0.42):
        parts.append(_block((0, y, 0.03), (0.52, 0.03, 0.015), swatch("chrome", 0)))
        parts += [_block((x, y, -0.03), (0.03, 0.05, 0.06), swatch("black", 0)) for x in (-0.49, 0.49)]
    return joined(parts)


def car_shapes(collection):
    """By name: the whole cars (object_0…), then what the traffic needs, whose wheels turn: the bodies alone (body_0…),
    each design of wheel (wheel_0…) and the ski box."""
    whole, apart = {}, {"ski_box": ski_box()}
    for rank, name in enumerate(NAMES):
        model = MODELS[name]
        body = _placed(_body(name, collection), model)
        wheels = [
            _facing(_placed(_wheel(model, axle, side, model.wheel), model), 0) for axle in model.axles for side in SIDES
        ]
        added = [_placed(part, model) for part in (*(_mirror(name, side) for side in SIDES), *_accessories(name))]
        whole[f"object_{rank}"] = joined([body, *wheels, *added])
        apart[f"body_{rank}"] = joined([body, *added])
        apart.setdefault(f"wheel_{model.wheel}", _unit_wheel(wheels[0], model))
    return whole, apart
