"""Trees and hedges of an area, read from the laser survey, one by one."""

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, maximum_filter
from scipy.spatial import cKDTree

HIGHEST = 40  # above, it is an error of the survey (m)
# a tree is the highest point around it: radius (cells of 50 cm), lowest and highest crowns concerned (m)
SUMMITS = ((3, 2.6, 6.0), (5, 6.0, 12.0), (7, 12.0, 40.0))
HEDGES_WITHIN = 110  # of the road (m)


def _heights(laser, buildings):
    """Height above the ground, 0 on the buildings and just around them."""
    height = laser.surface - laser.ground
    rows, columns = height.shape
    mask = Image.new("1", (columns, rows))
    draw = ImageDraw.Draw(mask)
    for p in buildings:
        edge = p.buffer(1.3).exterior.coords
        draw.polygon([((x - laser.west) * 2, (laser.north - y) * 2) for x, y in edge], fill=1)
    height = np.where(np.array(mask), 0, height)
    height[height > HIGHEST] = 0
    return height


class _Vegetation:
    def __init__(self, laser, buildings, axis):
        self.height = _heights(laser, buildings)
        rows, columns = self.height.shape
        self.x = laser.west + (np.arange(columns) + 0.5) / 2
        self.y = laser.north - (np.arange(rows) + 0.5) / 2
        self.axis = axis

    def _places(self, rows, columns):
        return np.c_[self.x[columns], self.y[rows]]

    def _near_road(self, places, reach):
        return shapely.distance(shapely.points(places), self.axis) < reach

    def _summits(self, reach):
        """Places and heights of the tops of the trees."""
        smooth = gaussian_filter(self.height, 1.3)
        found = np.zeros(smooth.shape, bool)
        for radius, low, high in SUMMITS:
            highest = smooth == maximum_filter(smooth, 2 * radius + 1)
            found |= highest & (smooth >= low * 0.7) & (smooth < high)
        found &= self.height > 2.4
        rows, columns = np.nonzero(found)
        places = self._places(rows, columns)
        near = self._near_road(places, reach)
        return places[near], maximum_filter(self.height, 5)[rows[near], columns[near]]

    def trees(self, reach):
        """(x, y, height, radius of the crown)"""
        summits, heights = self._summits(reach)
        rows, columns = np.nonzero(self.height > 1.8)
        distance, owner = cKDTree(summits).query(self._places(rows, columns), distance_upper_bound=8.0)
        crown = np.isfinite(distance)
        crown[crown] = self.height[rows[crown], columns[crown]] > 0.38 * heights[owner[crown]]
        surface = np.bincount(owner[crown], minlength=len(summits)) / 4  # m²
        radius = np.sqrt(surface / np.pi)
        real = (radius > 0.7) & (radius > 0.07 * heights)
        return np.c_[summits, heights, np.clip(radius, 0.8, 7.5)][real]

    def hedges(self):
        """(x, y, height), at most one plant per square metre, taken at random in it."""
        smooth = gaussian_filter(self.height, 0.8)
        low = (smooth > 0.85) & (smooth < 3.2) & (maximum_filter(self.height, 5) < 3.6)
        rows, columns = np.nonzero(low)
        order = np.random.default_rng(12).permutation(len(rows))
        rows, columns = rows[order], columns[order]
        chosen = np.unique(np.c_[(rows // 2), (columns // 2)], axis=0, return_index=True)[1]
        rows, columns = rows[chosen], columns[chosen]
        places = self._places(rows, columns)
        return np.c_[places, self.height[rows, columns]][self._near_road(places, HEDGES_WITHIN)]


def read_plants(laser, buildings, axis, reach, fronts=None):
    """Trees within reach of the axis, and hedges.

    fronts: grounds in front of the facades, where a small echo is a blind or a parasol.
    """
    shapely.prepare(axis)
    vegetation = _Vegetation(laser, buildings, axis)
    trees = vegetation.trees(reach)
    if fronts is not None:
        trees = trees[(trees[:, 2] > 8) | ~shapely.contains_xy(fronts, *trees[:, :2].T)]
    return trees, vegetation.hedges()
