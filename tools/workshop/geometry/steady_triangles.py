"""Keeps the triangles of the previous run wherever the points have not moved.

Four points on a circle can be cut along either diagonal, and that is the case of every square of the grid: the choice
of the triangulation changes everywhere as soon as one point does. Going back to the previous one, read in data/meshes,
leaves the other tiles as they were: players only download those where the ground has really changed. A branch goes back
to the triangles of the route in the same way, so that both sceneries meet without a gap.
"""

from concurrent.futures import ThreadPoolExecutor

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

from workshop.frame import TILE
from workshop.paths import MESHES_OF_ROUTE

SAME_PLACE = 0.002  # m
SHIFT = 23  # bits for the rank of a point: up to 8 million of them


def previous_triangles(places):
    """Triangles of the terrain in data/meshes, as ranks of these places; those whose corners are all still there."""
    files = sorted(MESHES_OF_ROUTE.glob("[0-9]*_[0-9]*.npz"))
    with ThreadPoolExecutor() as pool:
        tiles = [tile for tile in pool.map(_terrain_of, files) if tile]
    if not tiles or len(places) >= 1 << SHIFT:
        return np.zeros((0, 3), int)
    corners = np.vstack([corners for corners, _ in tiles])
    first = np.cumsum([0, *(len(corners) for corners, _ in tiles)])
    faces = np.vstack([faces + start for (_, faces), start in zip(tiles, first, strict=False)])
    distance, rank = cKDTree(places).query(corners, distance_upper_bound=SAME_PLACE, workers=-1)
    faces = faces[np.isfinite(distance)[faces].all(1)]
    return rank[faces]


def _terrain_of(file):
    with np.load(file) as meshes:
        if "terrain|ground|v" not in meshes.files:
            return None
        corner = np.array(file.stem.split("_"), int) * TILE
        return meshes["terrain|ground|v"][:, :2].astype(float) + corner, meshes["terrain|ground|f"]


def go_back(faces, neighbors, previous):
    """Cuts again, in place, as the previous triangles did; returns the group of each face, those cut again together.

    All the triangles counterclockwise; neighbors[i, k]: face across the edge opposite to the corner k of the face i.
    A group is a polygon between edges that both triangulations have: it is cut as before if it was whole.
    """
    if not len(previous):
        return np.arange(len(faces))
    new, old = _edges(faces), _edges(previous)
    same_side, neighbors = _find(new, old), neighbors.ravel()
    inside = (same_side < 0) & (_find(_reversed(new), old) < 0) & (neighbors >= 0)
    group = _groups(inside, neighbors, len(faces))
    opposite = _find(_reversed(old), old)
    old_inside = (opposite >= 0) & ~np.isin(old, new) & ~np.isin(_reversed(old), new)
    old_group = _groups(old_inside, opposite // 3, len(previous))

    # A group was whole if its outline was that of a single previous one, with as many triangles.
    outline = np.flatnonzero(~inside)
    around, before = group[outline // 3], same_side[outline]
    before = np.where(before >= 0, old_group[before // 3], -1)
    match = np.full(group.max() + 1, -1)
    match[around] = before
    whole = match >= 0
    whole[around[before != match[around]]] = False
    whole &= np.bincount(group) == np.bincount(old_group)[match]
    old_outline = old_group[np.flatnonzero(~old_inside) // 3]
    whole &= np.bincount(around, minlength=len(match)) == np.bincount(old_outline)[match]

    now = np.full(old_group.max() + 1, -1)
    now[match[whole]] = np.flatnonzero(whole)
    faces[_in_order(np.where(whole, np.arange(len(match)), -1)[group])] = previous[_in_order(now[old_group])]
    return np.where(whole[group], group, len(whole) + np.arange(len(faces)))


def _edges(faces):
    """One number for each edge, in the direction of the face; the edge 3 i + k is opposite to the corner k of the face
    i.
    """
    return (faces[:, [1, 2, 0]].astype(np.int64) << SHIFT | faces[:, [2, 0, 1]]).ravel()


def _reversed(edges):
    return (edges & (1 << SHIFT) - 1) << SHIFT | edges >> SHIFT


def _find(wanted, among):
    """Place of each number among others, all different; -1 for those that are not there."""
    order = np.argsort(among)
    place = order[np.minimum(np.searchsorted(among, wanted, sorter=order), len(among) - 1)]
    return np.where(among[place] == wanted, place, -1)


def _groups(inside, neighbors, count):
    """Label of the faces that touch by these edges."""
    edges = np.flatnonzero(inside)
    links = coo_matrix((np.ones(len(edges), bool), (edges // 3, neighbors[edges])), (count, count))
    return connected_components(links, directed=False)[1]


def _in_order(labels):
    """Places of the labels, by increasing label, without the negative ones."""
    order = np.argsort(labels, kind="stable")
    return order[np.searchsorted(labels[order], 0) :]
