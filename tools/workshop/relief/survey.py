"""Altitudes surveyed by IGN: every 2 m around the route (LiDAR HD), every 40 m further away, every 8 m for the
mountains.

Read from data/lidar, data/far and data/far_fine, written by the "download" step.
"""

import numpy as np
from scipy.ndimage import map_coordinates

from workshop.download import corridor
from workshop.frame import TILE
from workshop.paths import DATA

FAR_WEST, FAR_SOUTH, FAR_EAST, FAR_NORTH, FAR_BLOCK = corridor.REGION  # whole region, cut into square blocks (m)
FAR_CELL = 40  # m
FINE_CELL = FAR_BLOCK / 1024  # 7.8 m
FINE_MARGIN = 16  # cells

CELL = 2  # of the survey around the route (m)
MARGIN = 16  # the grid of a tile goes beyond it by this much on each side (m)
SIDE = (TILE + 2 * MARGIN) // CELL  # points of that grid along one side
MISSING = 50  # no point of the region is that low: such altitudes are holes in the survey (m)


class Relief:
    """Altitudes around the route, tile by tile, and those of the whole region where there is no tile.

    distance_to_route: {tile: smallest distance to the route (m)}; tiles: their names, in the order of the grids;
    rank: {tile: place of its grids}. One grid per tile, first row to the north: `ground`, altitude of the soil;
    `surface`, of what stands on it; `water` and `shore`, see road/water.py.
    """

    def __init__(self, say):
        self.distance_to_route = corridor.tiles()
        self.tiles = list(self.distance_to_route)
        self.rank = {tile: n for n, tile in enumerate(self.tiles)}
        grids = [np.load(DATA / "lidar" / f"{i}_{j}.npz") for i, j in self.tiles]
        self.ground = np.stack([g["ground"] for g in grids])
        self.surface = np.stack([g["surface"] for g in grids])
        self.water = self.shore = None
        self.ramparts = None  # with the close survey of a walled town, once its streets are known
        self.far = _assembled(lambda west, south: np.load(DATA / "far" / f"{west}_{south}.npy"), *whole_region())
        holes = self.ground < MISSING
        if holes.any():
            say("relief pixels without a value:", int(holes.sum()))
            self.ground[holes] = np.nan
        self.surface = np.where(self.surface < MISSING, self.ground, self.surface)

    def keep_only(self, tiles):
        """Limits what is built to these tiles; the altitudes of the others stay known."""
        self.tiles = [tile for tile in self.tiles if tile in tiles]
        self.distance_to_route = {tile: self.distance_to_route[tile] for tile in self.tiles}

    def far_altitude(self, x, y):
        places = [(FAR_NORTH - y) / FAR_CELL - 0.5, (x - FAR_WEST) / FAR_CELL - 0.5]
        return map_coordinates(self.far, places, order=1, mode="nearest")

    def __call__(self, x, y, layer="ground"):
        """Altitudes at some places, for one of the layers "ground", "surface" or "water" (nan where there is no
        water); for "shore", the distance to the water.
        """
        i, j = np.floor(x / TILE).astype(int), np.floor(y / TILE).astype(int)
        n = np.array([self.rank.get(tile, -1) for tile in zip(i.tolist(), j.tolist(), strict=True)], int)
        column = np.clip((x - i * TILE + MARGIN) / CELL - 0.5, 0, SIDE - 1.01)
        row = np.clip(((j + 1) * TILE + MARGIN - y) / CELL - 0.5, 0, SIDE - 1.01)
        c, r = column.astype(int), row.astype(int)
        u, v = column - c, row - r
        grid = getattr(self, layer)
        north = grid[n, r, c] * (1 - u) + grid[n, r, c + 1] * u
        south = grid[n, r + 1, c] * (1 - u) + grid[n, r + 1, c + 1] * u
        z = np.where(n < 0, np.nan, north * (1 - v) + south * v)
        unknown = np.isnan(z)
        if unknown.any() and layer in ("ground", "surface"):
            z[unknown] = self.far_altitude(x[unknown], y[unknown])
        if self.ramparts and layer == "ground":
            z = self.ramparts.refine(x, y, z)
        return z

    def nearest_cell(self, tile, places):
        """Row and column, in the grids of a tile, of the measure nearest to each place."""
        i, j = tile
        row = (((j + 1) * TILE + MARGIN - places[:, 1]) / CELL).astype(int)
        return row, ((places[:, 0] - i * TILE + MARGIN) / CELL).astype(int)


def whole_region():
    """West edges and south edges of the blocks that cover the region, from west to east and from north to south."""
    return range(FAR_WEST, FAR_EAST, FAR_BLOCK), range(FAR_NORTH - FAR_BLOCK, FAR_SOUTH - 1, -FAR_BLOCK)


def fine_block(west, south):
    """8 m altitudes of a block, with a margin of FINE_MARGIN cells around it."""
    with np.load(DATA / "far_fine" / f"{west}_{south}.npz") as block:
        return block["z"].astype("f4") / 10


def fine_altitudes(wests, souths):
    """8 m altitudes of several neighbouring blocks, in a single grid whose first row is to the north."""
    inside = slice(FINE_MARGIN, -FINE_MARGIN)
    return _assembled(lambda west, south: fine_block(west, south)[inside, inside], wests, souths)


def _assembled(read, wests, souths):
    return np.vstack([np.hstack([read(west, south) for west in wests]) for south in souths])
