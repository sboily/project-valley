"""A cockpit being built in Blender: each method adds a part to it, in the frame of the car.

Every part belongs to a node of the file of the game: FIXED, STEERING (turns with the steering wheel) or OUTSIDE.
"""

import math
from dataclasses import dataclass
from typing import NamedTuple

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from workshop.cockpit.geometry import Frame, circle, distances_along, end_faces, grid_faces, unit

FIXED, STEERING, OUTSIDE = "fixed", "steering", "outside"
CAR_TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
BLOCK_FACES = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)]


@dataclass(frozen=True)
class Finish:
    node: str = FIXED
    smooth: float = 35.0  # edges sharper than this angle stay visible (degrees)
    bevel: float = 0.0  # width of the bevel of the edges (m)
    segments: int = 3  # of the bevel
    thickness: float = 0.0  # given to a surface (m)
    mirror: bool = False  # adds the same part on the other side of the car
    toward: tuple | None = None  # point that an open surface faces; otherwise, the outside of a volume


@dataclass(frozen=True)
class Stitch:
    step: float = 0.0075
    length: float = 0.0048
    radius: float = 0.00055


STITCH = Stitch()


class Glass(NamedTuple):
    """Glass of a mirror."""

    frame: Frame
    dome: float


@dataclass
class Part:
    object: bpy.types.Object
    node: str
    smooth: float
    glass: Glass | None = None


class CockpitModel:
    def __init__(self, steering_frame):
        self.parts = []
        self.steering_frame = steering_frame  # the parts of the steering wheel are drawn flat, around the y axis

    def beside_steering_wheel(self, point):
        """Place in the car of a point given in the frame of the steering wheel."""
        return np.array(self.steering_frame @ Vector(point), float)

    def add(self, name, vertices, faces, material, **finish):
        """material: one for all, or one per face; finish: see Finish."""
        finish = Finish(**finish)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(map(float, v)) for v in vertices], [], [tuple(map(int, f)) for f in faces])
        _set_materials(mesh, [material] * len(faces) if isinstance(material, str) else list(material))
        mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
        _orient(mesh, finish.toward)
        if finish.mirror:
            _add_reflection(mesh)
        mesh.validate()
        part = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(part)
        part.matrix_world = CAR_TO_BLENDER @ (self.steering_frame if finish.node == STEERING else Matrix())
        _add_modifiers(part, finish)
        self.parts.append(Part(part, finish.node, finish.smooth))
        return self.parts[-1]

    # ---------------------------------------------------------------- surfaces
    def sheet(self, name, grid, material, closed=False, **finish):
        """Surface stretched over a grid of points (rows, columns, 3).

        material: one for all, or one per interval of columns; closed: the last column joins the first.
        """
        grid = np.asarray(grid, float)
        rows, columns = grid.shape[:2]
        if not isinstance(material, str):
            material = [material[j] for _ in range(rows - 1) for j in range(columns if closed else columns - 1)]
        return self.add(name, grid.reshape(-1, 3), grid_faces(rows, columns, closed), material, **finish)

    def sweep(self, name, path, section, material, up=(0, 1, 0), capped=True, **finish):
        """Outline moved along a path: its first axis is sideways, the second towards "up".

        section and up may be functions of the progress along the path (0 to 1); material: one for all, or one per side.
        """
        path = np.asarray(path, float)
        rows = len(path)
        directions = np.gradient(path, axis=0)
        rings = []
        for i in range(rows):
            progress = i / (rows - 1)
            along = unit(directions[i])
            side = unit(np.cross(np.array(up(progress) if callable(up) else up, float), along))
            outline = section(progress) if callable(section) else section
            rings.append(path[i] + outline[:, :1] * side + outline[:, 1:] * np.cross(along, side))
        rings = np.array(rings)
        columns = rings.shape[1]
        faces = grid_faces(rows, columns) + (end_faces(rows, columns) if capped else [])
        if not isinstance(material, str):
            sides = [material[j] for _ in range(rows - 1) for j in range(columns)]
            material = sides + [material[0]] * (2 if capped else 0)
        return self.add(name, rings.reshape(-1, 3), faces, material, **finish)

    def tube(self, name, path, radius, material, count=10, **finish):
        direction = unit(np.asarray(path[-1], float) - path[0])
        up = (0, 1, 0) if abs(direction[1]) < 0.9 else (0, 0, 1)
        return self.sweep(name, path, circle(radius, count), material, up=up, **finish)

    # ---------------------------------------------------------------- volumes set in a frame
    def slab(self, name, frame, outline, heights, material, **finish):
        """Plate cut along an outline, thick from the first height to the second."""
        count = len(outline)
        vertices = np.vstack([frame.lay(outline, height) for height in heights])
        return self.add(name, vertices, grid_faces(2, count) + end_faces(2, count), material, **finish)

    def block(self, name, frame, size, material, bevel=0.004, **finish):
        x, y, z = np.array(size) / 2
        corners = [(-x, -y), (x, -y), (x, y), (-x, y)]
        vertices = frame.at([(*corner, height) for height in (-z, z) for corner in corners])
        return self.add(name, vertices, BLOCK_FACES, material, bevel=bevel, **finish)

    def lathe(self, name, frame, profile, material, count=48, **finish):
        """Part turned around the z axis of the frame.

        profile: (radius, height), from rear to front; material: one for all, or one per interval of the profile.
        """
        angles = np.linspace(0, 2 * np.pi, count, endpoint=False)
        rings = [
            np.stack([np.cos(angles) * radius, np.sin(angles) * radius, np.full(count, float(height))], 1)
            for radius, height in profile
        ]
        if not isinstance(material, str):
            material = [material[i] for i in range(len(profile) - 1) for _ in range(count)]
        return self.add(name, frame.at(np.concatenate(rings)), grid_faces(len(profile), count), material, **finish)

    # ---------------------------------------------------------------- seams
    def stitches(self, path, normals, material, stitch=STITCH, offset=0.0, node=FIXED):
        """Small stitches along a path, laid on the surface that has these normals (one, or one per point).

        offset: sideways, from the path.
        """
        path = np.asarray(path, float)
        along = distances_along(path)
        normals = np.broadcast_to(np.asarray(normals, float), path.shape)

        def on(values, distance):
            return np.array([np.interp(distance, along, values[:, k]) for k in range(3)])

        half, radius = stitch.length / 2, stitch.radius
        vertices, faces = [], []
        for i in range(int(along[-1] / stitch.step)):
            distance = (i + 0.5) * stitch.step
            place = on(path, distance)
            if distance + 0.002 <= along[-1]:  # otherwise, the direction of the stitch before
                direction = unit(on(path, min(distance + 0.002, along[-1])) - place)
            normal = unit(on(normals, distance))
            side = np.cross(normal, direction)
            first = len(vertices)
            for forward, swell in ((-half, 0.55), (-half / 2, 1.0), (half / 2, 1.0), (half, 0.55)):
                for sideways, height in ((-1.4, 0), (-0.8, 1.0), (0.8, 1.0), (1.4, 0)):
                    across = side * (sideways * radius * swell + offset)
                    vertices.append(place + direction * forward + across + normal * (height * radius * 1.5 * swell))
            faces += [(first + a, first + d, first + c, first + b) for a, b, c, d in grid_faces(4, 4, closed=False)]
        return self.add("seam", vertices, faces, material, node=node, smooth=80)


# ---------------------------------------------------------------- making of a mesh
def _set_materials(mesh, names):
    """names: one per face."""
    ranks = {name: rank for rank, name in enumerate(dict.fromkeys(names))}
    for name in ranks:
        mesh.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    mesh.polygons.foreach_set("material_index", [ranks[name] for name in names])


def _orient(mesh, toward):
    """Joins the vertices that touch each other and turns the faces to the outside, or towards the given point."""
    edited = bmesh.new()
    edited.from_mesh(mesh)
    bmesh.ops.remove_doubles(edited, verts=edited.verts[:], dist=1e-6)
    bmesh.ops.recalc_face_normals(edited, faces=edited.faces[:])
    if toward is not None:
        point = Vector(toward)
        facing = sum(f.normal.dot(point - f.calc_center_median()) * f.calc_area() for f in edited.faces)
        if facing < 0:
            bmesh.ops.reverse_faces(edited, faces=edited.faces[:])
    edited.to_mesh(mesh)
    edited.free()


def _add_reflection(mesh):
    edited = bmesh.new()
    edited.from_mesh(mesh)
    everything = edited.verts[:] + edited.edges[:] + edited.faces[:]
    copies = bmesh.ops.duplicate(edited, geom=everything)["geom"]
    for vertex in copies:
        if isinstance(vertex, bmesh.types.BMVert):
            vertex.co.x = -vertex.co.x
    bmesh.ops.reverse_faces(edited, faces=[f for f in copies if isinstance(f, bmesh.types.BMFace)])
    edited.to_mesh(mesh)
    edited.free()


def _add_modifiers(part, finish):
    if finish.thickness:
        modifier = part.modifiers.new("thickness", "SOLIDIFY")
        modifier.thickness = finish.thickness
        modifier.offset = -1
    if finish.bevel:
        modifier = part.modifiers.new("bevel", "BEVEL")
        modifier.width = finish.bevel
        modifier.segments = finish.segments
        modifier.limit_method = "ANGLE"
        modifier.angle_limit = math.radians(30)
        modifier.harden_normals = False
