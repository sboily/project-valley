"""Mountains seen from afar, drawn from the 8 m survey, which gives the ridges and the ledges.

- meshes/far.npz: everything that is not detailed, block by block (those of the survey): a point every 32 m less than 4
  km from the route, where the outline of the mountains shows, every 64 m further away;
- meshes/lod.npz: a simplified version of each detailed tile, which the game shows when it is far.

Keys: name|v, f, u, n (vertices from the corner of the world, faces, place on the image of the block, normals) and
name|t (south-west corner of the block).
"""

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

from workshop.download.corridor import squares_in_sight
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, TILE
from workshop.geometry import overlay
from workshop.paths import MESHES
from workshop.relief import survey
from workshop.relief.skirts import outer_edges, with_skirt

FINE, COARSE = 32, 64  # spacing of the points (m)
FINE_REACH = 4000  # m
SKIRT = 60  # m
WEST, SOUTH = -(-survey.FAR_WEST // TILE), -(-survey.FAR_SOUTH // TILE)  # first and last whole tiles of the region
EAST, NORTH = survey.FAR_EAST // TILE, survey.FAR_NORTH // TILE


class Sheet:
    """Regular grid of the ground of the whole region, first row to the south."""

    def __init__(self, survey_altitudes, step):
        self.step = step
        smooth = gaussian_filter(survey_altitudes, 0.28 * step / survey.FINE_CELL)
        east, north = np.arange(WEST * TILE, EAST * TILE + 1, step), np.arange(SOUTH * TILE, NORTH * TILE + 1, step)
        x, y = np.meshgrid(east, north)
        rows = (survey.FAR_NORTH - y.ravel()) / survey.FINE_CELL - 0.5
        columns = (x.ravel() - survey.FAR_WEST) / survey.FINE_CELL - 0.5
        altitudes = map_coordinates(smooth, [rows, columns], order=1, mode="nearest").reshape(x.shape)
        slope_x, slope_y = np.gradient(altitudes, step, axis=1), np.gradient(altitudes, step, axis=0)
        normals = np.dstack([-slope_x, -slope_y, np.ones_like(altitudes)])
        self.normals = (normals / np.linalg.norm(normals, axis=2, keepdims=True)).reshape(-1, 3)
        self.vertices = np.c_[x.ravel() - ORIGIN_EAST, y.ravel() - ORIGIN_NORTH, altitudes.ravel()]
        self.ranks = np.arange(altitudes.size).reshape(altitudes.shape)
        self.cell_x, self.cell_y = np.meshgrid(east[:-1], north[:-1])  # south-west corners of the cells

    def in_block(self, west, south):
        """Cells of a block of the survey."""
        x, y = self.cell_x + self.step / 2, self.cell_y + self.step / 2
        return (x >= west) & (x < west + survey.FAR_BLOCK) & (y >= south) & (y < south + survey.FAR_BLOCK)

    def in_tile(self, tile):
        n = TILE // self.step
        row, column = (tile[1] - SOUTH) * n, (tile[0] - WEST) * n
        cells = np.zeros(self.cell_x.shape, bool)
        cells[row : row + n, column : column + n] = True
        return cells

    def mesh(self, cells, west, south):
        """Arrays of some cells of a block, with a skirt around them."""
        row, column = np.nonzero(cells)
        a, b = self.ranks[row, column], self.ranks[row, column + 1]
        c, d = self.ranks[row + 1, column + 1], self.ranks[row + 1, column]
        used, faces = np.unique(np.vstack([np.c_[a, b, c], np.c_[a, c, d]]), return_inverse=True)
        faces = faces.reshape(-1, 3)
        vertices, normals, faces = with_skirt(self.vertices[used], self.normals[used], faces, outer_edges(faces), SKIRT)
        places = vertices[:, :2] + [ORIGIN_EAST, ORIGIN_NORTH] - [west, south]
        return {
            "v": vertices.astype("f4"),
            "f": faces.astype("i4"),
            "u": np.clip(places / survey.FAR_BLOCK, 0, 1).astype("f4"),
            "n": normals.astype("f4"),
            "t": np.array([west, south]),
        }


def build_distant(relief, mountains, route, say):
    altitudes = survey.fine_altitudes(*survey.whole_region())
    fine, coarse = Sheet(altitudes, FINE), Sheet(altitudes, COARSE)
    chunks, simplified = {}, {}
    for sheet in (fine, coarse):
        cells = _to_draw(sheet, sheet is fine, relief, mountains, route)
        for west, south in squares_in_sight():
            inside = sheet.in_block(west, south) & cells
            if inside.any():
                _add(chunks, f"{west}_{south}_{sheet.step}", sheet.mesh(inside, west, south))
    for tile in (*relief.tiles, *mountains.outside):
        _add(simplified, f"{tile[0]}_{tile[1]}", fine.mesh(fine.in_tile(tile), *_block_of(tile)))
    for name, meshes in (("far", chunks), ("lod", simplified)):
        np.savez(MESHES / f"{name}.npz", **overlay.pieces_that_change(name, meshes))
    triangles = sum(len(array) for key, array in chunks.items() if key.endswith("|f"))
    say(f"distant relief: {len(chunks) // 5} chunks, {triangles} triangles, {len(relief.tiles)} simplified tiles")


def _to_draw(sheet, close, relief, mountains, route):
    """Cells that no detailed tile covers, less than FINE_REACH from the route if `close`, further away otherwise."""
    corners = np.c_[sheet.cell_x.ravel() // TILE, sheet.cell_y.ravel() // TILE]
    tiles, tile_of_cell = np.unique(corners, axis=0, return_inverse=True)
    names = [tuple(tile) for tile in tiles.tolist()]
    detailed = np.array([tile in relief.rank or mountains.covers(tile) for tile in names])
    near = route.axis_tree.query((tiles + 0.5) * TILE)[0] < FINE_REACH
    return (~detailed & (near == close))[tile_of_cell.ravel()].reshape(sheet.cell_x.shape)


def _block_of(tile):
    """South-west corner of the block of the survey that holds the middle of a tile."""
    x, y = (tile[0] + 0.5) * TILE - survey.FAR_WEST, (tile[1] + 0.5) * TILE - survey.FAR_SOUTH
    block = survey.FAR_BLOCK
    return survey.FAR_WEST + int(x // block) * block, survey.FAR_SOUTH + int(y // block) * block


def _add(arrays, name, mesh):
    arrays.update({f"{name}|{key}": array for key, array in mesh.items()})
