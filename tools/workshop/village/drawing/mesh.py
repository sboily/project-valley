"""Facets of one building or one object, gathered material by material.

Materials: v_plaster, v_wood, v_stone, v_metal, v_ribbed, v_shingle, v_slate, v_lacquer, v_glass, v_fence, kerb, steel,
light_pole, lamp_white, lamp_neutral, pool_water, shop_signs. Places are in metres: Lambert-93, then the altitude.
"""

from collections import defaultdict
from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import CHURCH_GLASS
from workshop.village.drawing.outlines import triangulate


@dataclass
class Mesh:
    """Triangles of one material."""

    vertices: np.ndarray
    triangles: np.ndarray
    uv: np.ndarray
    colours: np.ndarray


class Obstacle(NamedTuple):
    """Upright wall that the cars cannot go through."""

    start: np.ndarray
    end: np.ndarray
    bottom: float
    top: float


class Piece(NamedTuple):
    """Something finished: a house, a bench, a fence…"""

    centre: np.ndarray  # decides which tile it belongs to
    meshes: dict  # {material: Mesh}
    obstacles: list
    shift: np.ndarray  # to be added to all its places

    def lay_into(self, tile_facets):
        """Adds it to the facets of its tile: {"village": Facets, "wall": Facets}."""
        shift = np.r_[self.shift, 0.0]
        for material, mesh in self.meshes.items():
            tile_facets["village"].triangles(material, mesh.vertices + shift, mesh.triangles, mesh.uv, mesh.colours)
        for obstacle in self.obstacles:
            a, b = (np.asarray(end) + self.shift for end in (obstacle.start, obstacle.end))
            low, high = obstacle.bottom, obstacle.top
            tile_facets["wall"].quads("steel", np.r_[a, low], np.r_[b, low], np.r_[b, high], np.r_[a, high])


class MeshBuilder:
    """signs: sheet of the shop signs, for the walls that carry one; in_church: no light behind the windows at night."""

    def __init__(self, signs, in_church=False):
        self.signs = signs
        self.in_church = in_church
        self.obstacles = []
        self._quads = defaultdict(list)
        self._triangles = defaultdict(list)

    # ------------------------------------------------ facets
    def quad(self, material, corners, uv, colour):
        """Corners counterclockwise, seen from the visible side."""
        if material == "v_glass":
            colour = self._pane(corners, colour)
        self._quads[material].append((np.asarray(corners, float), np.asarray(uv, float), np.asarray(colour, float)))

    def triangles(self, material, vertices, uv, colour):
        """Three vertices per triangle, one triangle after the other."""
        if material == "v_glass":
            colour = self._pane(vertices, colour)
        colours = np.broadcast_to(colour, (len(vertices), 3)).astype(float)
        self._triangles[material].append((np.asarray(vertices, float), np.asarray(uv, float), colours))

    def _pane(self, corners, glass):
        """Two random draws that belong to this window, then its kind: see colours.py."""
        centre = np.asarray(corners, float).reshape(-1, 3).mean(0)
        k = np.sin(centre @ np.array([12.9898, 78.233, 37.719])) * 43758.5453
        if self.in_church and not glass[2]:
            glass = CHURCH_GLASS
        return np.array([k % 1, k * 7.31 % 1, glass[2]])

    def meshes(self):
        """{material: Mesh}"""
        return {material: self._mesh(material) for material in dict.fromkeys([*self._quads, *self._triangles])}

    def _mesh(self, material):
        vertices, triangles, uv, colours, count = [], [], [], [], 0
        if quads := self._quads.get(material):
            n = len(quads)
            vertices.append(np.stack([q[0] for q in quads]).reshape(-1, 3))
            triangles.append((np.arange(n)[:, None, None] * 4 + np.array([[0, 1, 2], [0, 2, 3]])).reshape(-1, 3))
            uv.append(np.stack([q[1] for q in quads]).reshape(-1, 2))
            colours.append(np.repeat(np.stack([q[2] for q in quads]), 4, 0))
            count = 4 * n
        for v, u, c in self._triangles.get(material, []):
            vertices.append(v)
            triangles.append(np.arange(len(v)).reshape(-1, 3) + count)
            uv.append(u)
            colours.append(c)
            count += len(v)
        return Mesh(np.vstack(vertices), np.vstack(triangles), np.vstack(uv), np.vstack(colours))

    # ------------------------------------------------ solids
    def block(self, material, centre, along, half_size, levels, colour, taper=1.0, underside=False):
        """Upright block turned along a unit vector.

        half_size: (along, across); levels: altitudes (bottom, top); taper: size of the top compared with the bottom.
        """
        (length, width), (bottom, top) = half_size, levels
        across = np.array([-along[1], along[0]])
        s = np.array(((-1, -1), (1, -1), (1, 1), (-1, 1)))
        low = centre + s[:, :1] * along * length + s[:, 1:] * across * width
        high = centre + s[:, :1] * along * length * taper + s[:, 1:] * across * width * taper
        h = top - bottom
        for i in range(4):
            j = (i + 1) % 4
            w = np.hypot(*(low[j] - low[i]))
            corners = [[*low[i], bottom], [*low[j], bottom], [*high[j], top], [*high[i], top]]
            self.quad(material, corners, [(0, 0), (w, 0), (w, h), (0, h)], colour)
        flat = [(0, 0), (2 * length, 0), (2 * length, 2 * width), (0, 2 * width)]
        self.quad(material, [[*x, top] for x in high], flat, colour)
        if underside:
            self.quad(material, [[*x, bottom] for x in low[::-1]], flat, colour)

    def slab(self, material, outline, levels, colour):
        """Polygon raised from one altitude to another, without its underside."""
        bottom, top = levels
        outline = shapely.geometry.polygon.orient(outline)
        w = triangulate(outline)
        self.triangles(material, np.c_[w, np.full(len(w), top)], w, colour)
        q = np.array(outline.exterior.coords)
        for a, b in zip(q[:-1], q[1:], strict=True):
            length = np.hypot(*(b - a))
            uv = [(0, 0), (length, 0), (length, top - bottom), (0, top - bottom)]
            self.quad(material, [[*a, bottom], [*b, bottom], [*b, top], [*a, top]], uv, colour * 0.92)

    def tube(self, material, start, end, radius, colour, sides=8, end_radius=None, closed=True):
        """Tube or cone between two places."""
        start, end = np.asarray(start, float), np.asarray(end, float)
        end_radius = radius if end_radius is None else end_radius
        d = end - start
        length = np.linalg.norm(d)
        d = d / length
        x = np.cross(d, [0, 0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0, 0])
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        a = np.arange(sides + 1) * 2 * np.pi / sides
        around = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
        first, last = start + around * radius, end + around * end_radius
        for i in range(sides):
            uv = [(a[i] * radius, 0), (a[i + 1] * radius, 0), (a[i + 1] * radius, length), (a[i] * radius, length)]
            self.quad(material, [first[i], first[i + 1], last[i + 1], last[i]], uv, colour)
        if closed:
            k = np.arange(sides)
            nothing = np.zeros((3 * sides, 2))
            for centre, ring, one, other in ((start, first, (k + 1) % sides, k), (end, last, k, (k + 1) % sides)):
                fan = np.stack([np.tile(centre, (sides, 1)), ring[one], ring[other]], 1).reshape(-1, 3)
                self.triangles(material, fan, nothing, colour)

    def rod(self, points, radius, colour, sides=6):
        """Bent tube along points: hoop, hose, cable, chain."""
        for a, b in zip(points[:-1], points[1:], strict=True):
            self.tube("v_lacquer", a, b, radius, colour, sides, closed=False)
