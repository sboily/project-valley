"""What a branch lays over the scenery of the route: the tiles that it changes, and only them.

The branch is built with the route and everything around it, as if both had always been there; then whatever came out
the same as in the scenery of the route is thrown away. What is left is shown instead of the tiles of the route of the
same name, for the players who have downloaded the branch.
"""

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download import corridor
from workshop.frame import TILE
from workshop.paths import ASSETS, BRANCH, MESHES, MESHES_OF_ROUTE

BUILT = 1900.0  # tiles rebuilt around the branch, their centre at most this far from it (m)
KEPT = 1300.0  # beyond, a tile only serves as a neighbour of the others: it is not kept (m)
TOUCHED = 480.0  # the same, for a tile that the route shows in detail: what still differs there cannot be seen (m)
FINER = 3300.0  # up to this far, the mountains are seen closer than from the route, and need more detail (m)
SAME = 2e-3  # difference between two meshes that nobody can see (m)
SAME_COLOUR = 0.1  # the same, between two shades: the mountains added with the branch hide a little more of the sky
KINDS = ("trees", "grass", "bushes", "rocks", "objects")  # folders and extensions of the files of a tile
IMAGES = ("control", "relief")


def _distance(tiles):
    """From the branch to the centre of each tile (m)."""
    return cKDTree(np.vstack(corridor.axes()[1:])).query((np.array(tiles) + 0.5) * TILE)[0]


def around_branch(tiles):
    """Those that have to be built with the branch."""
    return {tile for tile, distance in zip(tiles, _distance(tiles), strict=True) if distance < BUILT}


def villages_around_branch(villages):
    """The areas surveyed up close whose tiles are built with the branch."""
    return villages.around(shapely.LineString(np.vstack(corridor.axes()[1:])), BUILT + TILE)


def may_change(tile):
    """Whether a tile of the mountains has to be built: always for the route."""
    return not BRANCH or not (MESHES_OF_ROUTE / _file(tile)).exists() or _distance([tile])[0] < FINER


def _file(tile):
    return f"{tile[0]}_{tile[1]}.npz"


def pieces_that_change(name, meshes):
    """The pieces of the distant relief (piece|letter: array) that are not the same as along the route."""
    if not BRANCH:
        return meshes
    with np.load(MESHES_OF_ROUTE / f"{name}.npz") as before:
        known = {}
        for key in before.files:
            known.setdefault(key.split("|")[0], []).append(key)
        same = {
            piece
            for piece in {key.split("|")[0] for key in meshes}
            if piece in known and all(_alike(meshes[key], before[key]) for key in known[piece])
        }
    return {key: array for key, array in meshes.items() if key.split("|")[0] not in same}


def _alike(a, b, tolerance=SAME):
    return a.shape == b.shape and (np.abs(a.astype(float) - b).max(initial=0) < tolerance)


def _same_triangles(a, b):
    return a.shape == b.shape and np.array_equal(*(np.unique(np.sort(faces, axis=1), axis=0) for faces in (a, b)))


SAME_ARRAY = {"v": _alike, "f": _same_triangles, "c": lambda a, b: _alike(a, b, SAME_COLOUR)}


def _same_mesh(name):
    """Whether the tile has the same shapes as in the scenery of the route, which has it."""
    with np.load(MESHES / f"{name}.npz") as new, np.load(MESHES_OF_ROUTE / f"{name}.npz") as old:
        if set(new.files) != set(old.files):
            return False
        return all(SAME_ARRAY.get(key[-1], lambda a, b: True)(new[key], old[key]) for key in new.files)


def _files_of(assets, name):
    return [assets / kind / f"{name}.{kind}" for kind in KINDS] + [
        assets / "textures" / kind / f"{name}.png" for kind in IMAGES
    ]


def drop_what_is_the_same(say):
    """Removes the files of the tiles that the branch does not change; returns the names of the others."""
    names = [tuple(map(int, file.stem.split("_"))) for file in sorted(MESHES.glob("[0-9]*_[0-9]*.npz"))]
    kept, far, limits = set(), dict(zip(names, _distance(names), strict=True)), _limits(names)
    for tile in names:
        name = f"{tile[0]}_{tile[1]}"
        new = not (MESHES_OF_ROUTE / _file(tile)).exists()
        if new or not _same_mesh(name) and far[tile] < limits[tile]:
            kept.add(tile)
            continue
        (MESHES / f"{name}.npz").unlink()
        for file in _files_of(ASSETS, name):
            file.unlink(missing_ok=True)
    say(f"tiles laid over those of the route: {len(kept)} out of {len(names)}")
    return kept


def _limits(tiles):
    """How far from the branch each tile is kept if it has changed (m)."""
    mountains = {tile for tile in tiles if _is_mountain(MESHES, tile)}
    detailed = {tile for tile in tiles if not _is_mountain(MESHES_OF_ROUTE, tile)}
    finer = {tile for tile in tiles if tile not in mountains and tile not in detailed}  # they have other edges now
    beside = {(east + a, north + b) for east, north in finer for a in (-1, 0, 1) for b in (-1, 0, 1)}
    return {
        tile: FINER if tile in mountains else TOUCHED if tile in detailed and tile not in beside else KEPT
        for tile in tiles
    }


def _is_mountain(meshes, tile):
    """Whether a tile is a piece of mountain, without anything else; one that is not there counts as such."""
    file = meshes / _file(tile)
    if not file.exists():
        return True
    with np.load(file) as mesh:
        return any(key.startswith("mountain|") for key in mesh.files)
