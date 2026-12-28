"""Masonry that follows the road: tunnels, galleries and dam are drawn in the frame of the axis, then cut tile by tile.

This frame: `along` in metres from the start of the line, `offset` to the left, `height` above the road. Texture units:
1 = 1 metre; the colour of the vertices carries the height (/ 8 m) and the distance to the nearest exit (/ 64 m).
"""

from dataclasses import dataclass
from typing import NamedTuple

import numpy as np

from workshop.shapes.polylines import to_the_left

PLAIN_CONCRETE = 0.25  # texture units per metre
DAYLIGHT_REACH = 64.0  # inside the tunnels (m)
TEXTURE_PERIOD = 64  # the textures along the axis start again from 0 (m)


@dataclass
class Line:
    """What a structure needs to know of its axis; a route has it too. One value every `step` metres."""

    axis: np.ndarray
    tangent: np.ndarray
    left: np.ndarray
    altitude: np.ndarray
    half_width: np.ndarray
    step: float


class Frame(NamedTuple):
    """The axis at one or several places."""

    place: np.ndarray
    tangent: np.ndarray
    left: np.ndarray
    altitude: np.ndarray
    half_width: np.ndarray


class Section(NamedTuple):
    """A line drawn across the axis: one value per point, or one line per section (sections x points)."""

    offset: np.ndarray
    height: np.ndarray
    normal_offset: np.ndarray  # normal, in the plane of the section
    normal_height: np.ndarray
    unrolled: np.ndarray  # distance along the line, for the texture

    def between(self, points):
        """The same line, limited to some of its points."""
        return Section(
            self.offset[:, points],
            self.height[:, points],
            self.normal_offset[points],
            self.normal_height[points],
            self.unrolled[points],
        )


class Paint(NamedTuple):
    """How a surface is textured."""

    material: str
    data: bool = True  # the colour of the vertices carries the height and the distance to the exit
    scale: float = 1.0  # texture units per metre


def face_outwards(vertices, triangles, normals):
    """Turns over the triangles that look away from their normals (one per vertex); returns their cross products too."""
    corners = vertices[triangles]
    cross = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    wrong = (cross * normals[triangles].sum(1)).sum(1) < 0
    triangles[wrong] = triangles[wrong][:, ::-1]
    return triangles, cross


class Structure:
    """A stretch of a line, and what is needed to lay sheets, bands and blocks along it, tile by tile."""

    def __init__(self, line, tile_facets, tile, start, end):
        """line: a Line or a route; start, end: its points."""
        self.tile_facets = tile_facets
        self.tile = tile
        self.start, self.end = start * line.step, end * line.step
        self.known = np.arange(start, end + 1) * line.step
        kept = slice(start, end + 1)
        self.axis, self.tangent = line.axis[kept], line.tangent[kept]
        self.altitude, self.half_width = line.altitude[kept], line.half_width[kept]
        self.darkest = 1.0  # greatest distance to the exit written in the colours (1 = 64 m)

    @property
    def length(self):
        return self.end - self.start

    def frames(self, along):
        """The axis at several places; extended in a straight line beyond both ends."""
        along = np.atleast_1d(np.asarray(along, float))
        inside = np.clip(along, self.start, self.end)

        def at(values):
            return np.interp(inside, self.known, values)

        tangent = np.c_[at(self.tangent[:, 0]), at(self.tangent[:, 1])]
        tangent /= np.hypot(*tangent.T)[:, None]
        slope = np.gradient(self.altitude, self.known)
        return Frame(
            np.c_[at(self.axis[:, 0]), at(self.axis[:, 1])] + tangent * (along - inside)[:, None],
            tangent,
            to_the_left(tangent),
            at(self.altitude) + (along - inside) * at(slope),
            at(self.half_width),
        )

    def frame(self, along):
        """The axis at a single place."""
        return Frame(*(values[0] for values in self.frames(along)))

    def facets_at(self, place):
        """Where the triangles of the tile of this place go; None off the map."""
        return self.tile_facets.get(tuple(np.floor(place / self.tile).astype(int)))

    def sheet(self, paint, along, section, relief=False, group="tunnels", cells=None):
        """Surface stretched over the sections `along`. relief: its normals follow its bumps; cells: those to keep."""
        frames = self.frames(along)
        shape = len(along), section.offset.shape[1]
        height, normal_offset, normal_height, unrolled = (np.broadcast_to(values, shape) for values in section[1:])
        away = frames.left[:, None]
        points = np.dstack(
            [frames.place[:, None] + away * section.offset[..., None], frames.altitude[:, None] + height]
        )
        normals = np.dstack([away * normal_offset[..., None], normal_height])
        if relief:
            cross = np.cross(np.gradient(points, axis=0), np.gradient(points, axis=1))
            cross *= np.sign((cross * normals).sum(2, keepdims=True))
            normals = cross
        normals = normals / np.maximum(np.linalg.norm(normals, axis=2, keepdims=True), 1e-9)
        colours = np.ones((*shape, 3))
        if paint.data:
            to_exit = np.minimum(along - self.start, self.end - along) / DAYLIGHT_REACH
            colours[..., 0] = np.clip(height / 8, 0, 1)
            colours[..., 1] = np.clip(to_exit, 0, self.darkest)[:, None]
        middle = np.floor((frames.place[:-1] + frames.place[1:]) / 2 / self.tile).astype(int)
        cuts = np.r_[0, np.flatnonzero((np.diff(middle, axis=0) != 0).any(1)) + 1, shape[0] - 1]
        for i, j in zip(cuts[:-1], cuts[1:], strict=True):
            facets = self.tile_facets.get(tuple(middle[i]))
            if facets is None:
                continue
            part = slice(i, j + 1)
            vertices, part_normals = points[part].reshape(-1, 3), normals[part].reshape(-1, 3)
            triangles = _sheet_triangles(vertices, part_normals, shape[1], None if cells is None else cells[i:j])
            if len(triangles):
                from_period = along[part] - np.floor(along[i] / TEXTURE_PERIOD) * TEXTURE_PERIOD
                texture = np.dstack([unrolled[part], np.broadcast_to(from_period[:, None], unrolled[part].shape)])
                facets[group].triangles(
                    paint.material,
                    vertices,
                    triangles,
                    texture.reshape(-1, 2) * paint.scale,
                    colours[part].reshape(-1, 3),
                    part_normals,
                )

    def band(self, paint, along, line, other_line, normal, group="tunnels"):
        """Flat band between two lines (offset, height), each constant or given section by section."""

        def across(rank):
            return np.stack([np.broadcast_to(values[rank], len(along)) for values in (line, other_line)], 1)

        offset, height = across(0), across(1)
        width = float(np.hypot(offset[0, 1] - offset[0, 0], height[0, 1] - height[0, 0]))
        self.sheet(paint, along, Section(offset, height, *normal, np.array([0, width])), group=group)

    def block_along(self, material, along, offset, heights, half_sides, scale=PLAIN_CONCRETE, colour=None):
        """Six-sided box standing at a place of the axis; see block."""
        frame = self.frame(along)
        low, high = heights
        centre = frame.place + frame.left * offset
        self.block(
            material, centre, frame.tangent, (frame.altitude + low, frame.altitude + high), half_sides, scale, colour
        )

    def block(self, material, centre, tangent, altitudes, half_sides, scale=PLAIN_CONCRETE, colour=None):
        """Six-sided box between two altitudes. half_sides: along the tangent, then across."""
        facets = self.facets_at(centre)
        if facets is None:
            return
        low, high = altitudes
        half_length, half_width = half_sides
        left = np.array([-tangent[1], tangent[0]])
        x, y = np.r_[tangent, 0] * half_length, np.r_[left, 0] * half_width
        z = np.array([0, 0, (high - low) / 2])
        middle = np.r_[centre, (low + high) / 2]
        for a, b, c in ((x, y, z), (y, z, x), (z, x, y)):
            for side in (1, -1):
                corners = [middle + c * side + a * i * side + b * j for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                u, v = 2 * np.linalg.norm(a) * scale, 2 * np.linalg.norm(b) * scale
                facets["tunnels"].quads(material, *corners, np.array([[0, 0], [u, 0], [u, v], [0, v]])[None], colour)

    def ring(self, material, along, direction, centre, radii):
        """Flat ring across the axis (mouth of a fan). centre: (offset, height); direction: 1 or -1, its face."""
        frame = self.frame(along)
        facets = self.facets_at(frame.place)
        if facets is None:
            return
        offset, height = centre
        a = np.linspace(0, 2 * np.pi, 21)
        circles = [
            np.c_[
                frame.place + frame.left * (offset + radius * np.cos(a))[:, None],
                frame.altitude + height + radius * np.sin(a),
            ]
            for radius in radii
        ]
        vertices = np.vstack(circles)
        i = np.arange(20)
        triangles = np.vstack([np.c_[i, i + 1, i + 22], np.c_[i, i + 22, i + 21]])
        normal = np.r_[frame.tangent * direction, 0.0]
        a, b, c = vertices[triangles[0]]
        if np.cross(b - a, c - a) @ normal < 0:
            triangles = triangles[:, ::-1]
        facets["tunnels"].triangles(material, vertices, triangles, None, None, np.broadcast_to(normal, vertices.shape))


def lay_pavement(structure, along, side, kerb, wall):
    """Pavement of a tunnel or of the dam on one side (1: left, -1: right), from the kerb to the wall (offsets, m)."""
    height, kerb_width = 0.16, 0.14
    stone, floor = Paint("tun_kerb"), Paint("tun_pavement")
    structure.band(floor, along, (side * (kerb + kerb_width), height), (side * wall, height), (0, 1))
    structure.band(stone, along, (side * kerb, height), (side * (kerb + kerb_width), height), (0, 1))
    structure.band(stone, along, (side * kerb, -0.06), (side * kerb, height), (-side, 0))
    fewer = every_few(along, 3)
    kerb, wall = (np.broadcast_to(offset, len(along))[fewer] for offset in (kerb, wall))
    obstacle, along = Paint("concrete"), along[fewer]
    structure.band(obstacle, along, (side * kerb, height), (side * wall, height), (0, 1), "clearance")
    structure.band(obstacle, along, (side * kerb, -0.06), (side * kerb, height), (-side, 0), "clearance")


def every_few(along, count):
    """Ranks of one section out of `count`, and of the last one: enough for the collisions."""
    return np.r_[np.arange(0, len(along) - 1, count), len(along) - 1]


def _sheet_triangles(vertices, normals, across, cells):
    """Two triangles per cell of a grid of `across` columns, without the flat ones; cells: those to keep."""
    rows = len(vertices) // across
    first = (np.arange(rows - 1)[:, None] * across + np.arange(across - 1)).ravel()
    triangles = np.vstack(
        [np.c_[first, first + 1, first + across + 1], np.c_[first, first + across + 1, first + across]]
    )
    triangles, cross = face_outwards(vertices, triangles, normals)
    kept = np.linalg.norm(cross, axis=1) > 1e-7
    if cells is not None:
        kept &= np.tile(cells.ravel(), 2)
    return triangles[kept]
