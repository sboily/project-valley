"""Chooses the mountains that deserve a detailed survey: near the road, and visible from it.

The flat bottom of the valley only counts close to the road: further away, houses and trees hide it.
"""

import numpy as np
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

from workshop.download.corridor import MOUNTAINS_FROM, REGION, TILE, axis, distances_along
from workshop.paths import DATA

PIXEL = REGION.step / 1024  # of the distant relief (m)
REACH = 6000  # the detail stops at this distance from the road (m)
ALWAYS = 1800  # everything is detailed up to this distance (m)
SIGHT = 9000  # longest line of sight tested (m)
VIEWPOINTS = 200  # between two points of the road from which one looks (m)
EYE, TREE = 3, 8  # height of the eye above the road, height of what is looked at above the ground (m)
SAMPLES = 6  # points per side of a tile
STEEP = 40  # difference of altitude that makes a slope of a tile (m)
SEEN = 0.04  # share of a tile that has to be visible
RAYS = 20000  # lines of sight tested at a time, to save memory


class DistantGround:
    """Altitudes every 8 m, read in data/far_fine."""

    def __init__(self, west_limit):
        self.columns = [x for x in range(REGION.west, REGION.east, REGION.step) if x + REGION.step > west_limit]
        rows = range(REGION.north - REGION.step, REGION.south - 1, -REGION.step)
        self.altitude = np.vstack([np.hstack([self._square(x, y) for x in self.columns]) for y in rows])

    @staticmethod
    def _square(x, y):
        with np.load(DATA / "far_fine" / f"{x}_{y}.npz") as square:
            return square["z"][16:-16, 16:-16].astype("f4") / 10

    def altitude_at(self, points):
        rows = (REGION.north - points[..., 1].ravel()) / PIXEL - 0.5
        columns = (points[..., 0].ravel() - self.columns[0]) / PIXEL - 0.5
        found = map_coordinates(self.altitude, [rows, columns], order=1, mode="nearest")
        return found.reshape(points.shape[:-1])


def _in_sight(ground, targets, tops, viewpoints):
    """Which targets have a clear line of sight from at least one viewpoint."""
    visible = np.zeros(len(targets), bool)
    fractions = np.linspace(0.01, 0.985, 120)  # along the line of sight
    for viewpoint in viewpoints:
        eye = float(ground.altitude_at(viewpoint[None])[0]) + EYE
        candidates = np.flatnonzero(~visible & (np.hypot(*(targets - viewpoint).T) < SIGHT))
        for k in np.array_split(candidates, max(1, len(candidates) // RAYS)):
            rays = viewpoint + (targets[k] - viewpoint)[:, None] * fractions[None, :, None]
            heights = eye + (tops[k] - eye)[:, None] * fractions
            visible[k] = (ground.altitude_at(rays) <= heights + 1).all(1)
    return visible


def choose_tiles():
    line = axis()
    line = line[distances_along(line) >= MOUNTAINS_FROM * 1000]
    ground = DistantGround(line[:, 0].min() - 7000)
    columns = np.arange(ground.columns[0] // TILE + 1, REGION.east // TILE)
    rows = np.arange(REGION.south // TILE + 1, REGION.north // TILE)
    tiles = np.stack(np.meshgrid(columns, rows), -1).reshape(-1, 2)
    distance = cKDTree(line).query((tiles + 0.5) * TILE)[0]
    tiles, distance = tiles[distance < REACH], distance[distance < REACH]

    side = (np.arange(SAMPLES) + 0.5) * TILE / SAMPLES
    samples = np.stack(np.meshgrid(side, side), -1).reshape(-1, 2)
    targets = (tiles[:, None] * TILE + samples).reshape(-1, 2).astype(float)
    altitude = ground.altitude_at(targets)
    along = distances_along(line)
    viewpoints = line[np.searchsorted(along, np.arange(0, along[-1], VIEWPOINTS))]
    visible = _in_sight(ground, targets, altitude + TREE, viewpoints).reshape(len(tiles), -1)
    altitude = altitude.reshape(len(tiles), -1)
    steep = altitude.max(1) - altitude.min(1) > STEEP
    chosen = (visible.mean(1) > SEEN) & steep | (distance < ALWAYS)
    return {(int(i), int(j)) for i, j in tiles[chosen]}
