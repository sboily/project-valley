"""Writes the meshes of the tiles, one meshes/<column>_<row>.npz each, for workshop/blender/export.py.

Keys: group|material|letter, with v = vertices from the south-west corner of the tile, f = faces, u = place on the
image, c = colour, n = normals (only where the faces do not give them).
"""

import shutil

import numpy as np

from workshop.frame import tile_corner
from workshop.geometry.terrain import tile_mesh
from workshop.paths import MESHES


def write_tiles(relief, terrain, tiles):
    """terrain: mesh of all the tiles; tiles: {tile: {group: Facets}}. The folder is emptied first."""
    shutil.rmtree(MESHES, ignore_errors=True)
    MESHES.mkdir()
    order = np.argsort(terrain.tile_rank, kind="stable")
    faces = terrain.faces[order]
    first = np.searchsorted(terrain.tile_rank[order], np.arange(len(relief.rank) + 1))
    for tile in relief.tiles:
        n, corner = relief.rank[tile], tile_corner(tile)
        arrays = tile_mesh(terrain, faces[first[n] : first[n + 1]], corner)
        for group, facets in tiles[tile].items():
            facets.write_into(arrays, group, np.array([*corner, 0.0]), with_normals=group == "tunnels")
        np.savez(MESHES / f"{tile[0]}_{tile[1]}.npz", **arrays)
