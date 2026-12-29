"""Facets of the scenery, gathered material by material before being written for Blender."""

from typing import NamedTuple

import numpy as np

# What a tile is made of: each group becomes one object in the game.
GROUPS = (
    "road",
    "streets",
    "parkings",
    "pavements",
    "road_marking",
    "structures",
    "guardrails",
    "wall",
    "buildings",
    "village",
    "signs",
    "water",
    "tunnels",
    "clearance",
)


class Patch(NamedTuple):
    vertices: np.ndarray  # (n, 3)
    faces: np.ndarray  # (m, 3)
    uv: np.ndarray  # (n, 2)
    colors: np.ndarray  # (n, 3)
    normals: np.ndarray | None  # None: deduced from the faces


class Facets:
    """Collects facets, one list of patches per material, then writes them as compact arrays."""

    def __init__(self):
        self.patches = {}

    def quads(self, material, a, b, c, d, uv=None, colors=None):
        """Four-sided facets: a, b, c, d are their corners, (n, 3) each or a single point, counterclockwise seen from
        outside.
        """
        a, b, c, d = (np.atleast_2d(q) for q in (a, b, c, d))
        n = len(a)
        vertices = np.stack([a, b, c, d], 1).reshape(-1, 3)
        faces = (np.arange(n)[:, None, None] * 4 + np.array([[0, 1, 2], [0, 2, 3]])).reshape(-1, 3)
        uv = np.zeros((n * 4, 2)) if uv is None else np.asarray(uv, float).reshape(-1, 2)
        self._add(material, vertices, faces, uv, colors, None)

    def tinted(self, tint):
        """The same collection, for what will be of this colour."""
        return _Tinted(self, tint)

    def triangles(self, material, vertices, faces, uv=None, colors=None, normals=None):
        vertices = np.asarray(vertices, float)
        uv = np.zeros((len(vertices), 2)) if uv is None else np.asarray(uv, float)
        self._add(material, vertices, np.asarray(faces, int), uv, colors, normals)

    def _add(self, material, vertices, faces, uv, colors, normals):
        shape = (len(vertices), 3)
        colors = np.ones(shape) if colors is None else np.broadcast_to(np.asarray(colors, float), shape)
        self.patches.setdefault(material, []).append(Patch(vertices, faces, uv, colors, normals))

    def write_into(self, arrays, group, origin, with_normals=False):
        """Adds to `arrays` the vertices, faces, texture coordinates and colours of each material, under
        "group|material|letter".
        """
        for material, patches in self.patches.items():
            name = f"{group}|{material}|"
            first = np.cumsum([0] + [len(p.vertices) for p in patches])
            arrays[name + "v"] = (np.vstack([p.vertices for p in patches]) - origin).astype("f4")
            arrays[name + "f"] = np.vstack([p.faces + first[n] for n, p in enumerate(patches)]).astype("i4")
            arrays[name + "u"] = np.vstack([p.uv for p in patches]).astype("f4")
            arrays[name + "c"] = np.vstack([p.colors for p in patches]).astype("f4")
            if with_normals:
                normals = [vertex_normals(p.vertices, p.faces) if p.normals is None else p.normals for p in patches]
                arrays[name + "n"] = np.vstack(normals).astype("f4")


class _Tinted(NamedTuple):
    facets: Facets
    tint: np.ndarray

    def quads(self, material, a, b, c, d, uv=None):
        self.facets.quads(material, a, b, c, d, uv, self.tint)


def empty_tiles(tiles):
    """{tile: {group: Facets}}, to be filled by each subject in turn."""
    return {tile: {group: Facets() for group in GROUPS} for tile in tiles}


def vertex_normals(vertices, faces):
    """Normals of the vertices: average of the faces around them, the large ones counting more."""
    corners = vertices[faces[:, 0]], vertices[faces[:, 1]], vertices[faces[:, 2]]
    of_faces = np.cross(corners[1] - corners[0], corners[2] - corners[0])
    normals = np.zeros_like(vertices)
    for corner in range(3):
        np.add.at(normals, faces[:, corner], of_faces)
    return normals / np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]


def box(facets, material, centre, along, half_length, half_width, bottom, top):
    """Upright box without its underside: `centre` seen from above, `along` the direction of its length."""
    across = np.array([-along[1], along[0]])
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    outline = np.array([centre + along * half_length * a + across * half_width * b for a, b in corners])
    low, high = np.c_[outline, np.full(4, bottom)], np.c_[outline, np.full(4, top)]
    following = [1, 2, 3, 0]
    height = top - bottom
    uv = np.array([[0, 0], [half_width, 0], [half_width, height], [0, height]]) / 4
    facets.quads(material, low, low[following], high[following], high, np.repeat(uv[None], 4, 0))
    facets.quads(material, high[0], high[1], high[2], high[3], uv[None])


class Edge(NamedTuple):
    """One side of a ribbon: a line of points, and the texture coordinate across the ribbon along that line."""

    line: np.ndarray  # (n, 3)
    u: np.ndarray | float


def ribbon(facets, material, left, right, v, segments):
    """Band stretched between two `Edge`s, for the chosen segments (i: from point i to i + 1). The visible side is the
    one from which `left` is on the left when following the line; v: texture coordinate along it.
    """
    n = len(left.line)
    u_left, u_right = np.broadcast_to(left.u, n), np.broadcast_to(right.u, n)
    i, j = segments, segments + 1
    uv = np.stack([np.c_[u_right[i], v[i]], np.c_[u_right[j], v[j]], np.c_[u_left[j], v[j]], np.c_[u_left[i], v[i]]], 1)
    if len(segments):
        uv[..., 1] -= np.floor(v[i].min())
    facets.quads(material, right.line[i], right.line[j], left.line[j], left.line[i], uv)
