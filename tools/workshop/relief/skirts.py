"""Skirts: the edge of a piece of ground extended downwards, to hide the joint with a neighbour drawn more or less
finely.
"""

import numpy as np


def edges_of(faces):
    """The three edges of each face, as pairs of vertices."""
    return np.vstack([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])


def outer_edges(faces):
    """Edges that belong to a single face."""
    edges = edges_of(faces)
    key = np.sort(edges, 1) @ [int(faces.max()) + 1, 1]
    _, first, count = np.unique(key, return_index=True, return_counts=True)
    return edges[first[count == 1]]


def with_skirt(vertices, normals, faces, edges, depth):
    """The mesh extended downwards by `depth` metres along some of its edges."""
    upper, lower = np.unique(edges, return_inverse=True)
    lower = lower.reshape(-1, 2) + len(vertices)
    a, b = edges.T
    faces = np.vstack([faces, np.c_[b, a, lower[:, 0]], np.c_[b, lower]])
    return np.vstack([vertices, vertices[upper] - [0, 0, depth]]), np.vstack([normals, normals[upper]]), faces
