"""A tile being planted: its images, and what surrounds each place where something could grow."""

from functools import cached_property
from typing import NamedTuple

import numpy as np
import shapely

from workshop.frame import IMAGE_MARGIN, IMAGE_SIDE, TILE, tile_corner
from workshop.geometry.earthworks import FAR_FROM_STREETS, from_street_edge
from workshop.vegetation.painted_ground import PaintedGround, image_zone
from workshop.vegetation.photo import read_photo

LAST_PLACE = TILE - 0.01  # the instances of a tile stay strictly inside it (m)


class Grid(NamedTuple):
    """Places looked at between two distances to the route; spacing and distances in metres."""

    spacing: float
    nearest: float
    farthest: float


class Roadside(NamedTuple):
    """Where places are from the roads."""

    to_axis: np.ndarray  # distance to the axis of the route (m)
    k: np.ndarray  # nearest point of the route
    to_edge: np.ndarray  # distance to the edge of the nearest road, the route or a street (m)


class Planted(NamedTuple):
    count: int = 0
    content: bytes | None = None  # of the file, None when there is nothing to write


class Plot:
    """scenery: see planting.Scenery.

    draws: random generator of the tile, shared by all that is planted in it: the order of the draws decides the result.
    """

    def __init__(self, scenery, tile):
        self.scenery, self.tile = scenery, tile
        self.route, self.relief = scenery.route, scenery.relief
        self.corner = np.array(tile_corner(tile))
        self.zone = image_zone(tile)
        self.tended = None
        self.draws = np.random.default_rng(tile[0] * 100003 + tile[1])
        self.painted = PaintedGround(tile, scenery.surroundings, scenery.outlines, scenery.building_tree)

    @cached_property
    def photo(self):
        return read_photo(self.tile, reduced=True)

    def read(self, image, places):
        """Values of an image laid on the tile."""
        side = len(image)
        west, north = self.corner[0] - IMAGE_MARGIN, self.corner[1] + TILE + IMAGE_MARGIN
        rows = ((north - places[:, 1]) / IMAGE_SIDE * side).astype(int)
        columns = ((places[:, 0] - west) / IMAGE_SIDE * side).astype(int)
        return image[np.clip(rows, 0, side - 1), np.clip(columns, 0, side - 1)]

    def clear_of(self, places, **distances):
        """Places far enough from the edge of some layers of PaintedGround (m): clear_of(places, hard=2, water=1)."""
        clear = [self.read(getattr(self.painted, layer), places) < -d for layer, d in distances.items()]
        if self.tended is not None:
            clear.append(~shapely.contains_xy(self.tended, *places[:, :2].T))
        return np.logical_and.reduce(clear)

    def scattered(self, spacing, jitter):
        """Places of a grid, each moved at random by up to `jitter` times its spacing."""
        line = np.arange(spacing / 2, TILE, spacing)
        x, y = (g.ravel() for g in np.meshgrid(line, line))
        places = np.c_[x, y] + self.draws.uniform(-jitter, jitter, (len(x), 2)) * spacing
        return np.clip(places, 0, LAST_PLACE) + self.corner

    def candidates(self, *grids):
        """Places to look at, by distance to the route."""
        found = []
        for grid in grids:
            places = self.scattered(grid.spacing, 0.48)
            distance = self.route.axis_tree.query(places)[0]
            found.append(places[(distance >= grid.nearest) & (distance < grid.farthest)])
        return np.vstack(found)

    def within(self, rows):
        """Among rows that start with x and y, those of the tile."""
        return rows[(rows[:, :2] // TILE == self.tile).all(1)]

    def kept_inside(self, places):
        """Places that have moved, brought back to the edge of the tile if they left it."""
        return np.clip(places, self.corner, self.corner + LAST_PLACE)

    def ground(self, places):
        return self.route.ground(places[:, 0], places[:, 1])

    def slope(self, places):
        """Slope of the ground towards the east and the north (m per metre)."""
        x, y, ground = places[:, 0], places[:, 1], self.route.ground
        return np.stack([ground(x + 1, y) - ground(x - 1, y), ground(x, y + 1) - ground(x, y - 1)], 1) / 2

    def standing(self):
        """Height of what stands on the ground, on the 2 m grid of the relief."""
        rank = self.relief.rank[self.tile]
        return self.relief.surface[rank] - self.relief.ground[rank]

    def to_streets(self, places, reach):
        """Distance to the edge of the nearest street, looked for up to `reach` metres."""
        heights = self.route.street_height
        return from_street_edge(heights, *heights.street_tree.query(places, distance_upper_bound=reach))

    def roadside(self, places):
        distance, k = self.route.axis_tree.query(places)
        to_route = np.where(self.route.in_tunnel[k], FAR_FROM_STREETS, distance - self.route.half_width[k])
        return Roadside(distance, k, np.minimum(to_route, self.to_streets(places, 40)))


def patches(places, length):
    """Irregular patches from -1 to 1, about `length` times six metres wide: plants grow in clumps."""
    x, y = places[:, 0] / length, places[:, 1] / length
    return np.sin(x + np.sin(y * 0.55) * 2) * np.sin(y * 0.87 + np.sin(x * 0.42) * 2)
