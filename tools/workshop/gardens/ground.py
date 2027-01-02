"""What is free on a tile and how high it is, read from the meshes of the "geometry" step.

One cell every CELL metres, from the south-west corner of the tile, with a margin all around.
"""

from functools import cached_property

import cv2
import numpy as np
import shapely

from workshop.frame import TILE, tile_corner
from workshop.paths import MESHES

CELL = 0.25  # m
MARGIN = 40  # cells
SIDE = round(TILE / CELL) + 2 * MARGIN
SHIFT = 4  # fractional bits of the coordinates given to OpenCV
ROADS = ("road", "streets", "parkings")
BUILT = ("pavements", "structures", "guardrails", "signs", "water")
HOUSES = ("village", "buildings")
WALL = 1.6  # a facet higher than this belongs to a house (m)


class TileGround:
    def __init__(self, tile):
        self.tile, self.corner = tile, np.array(tile_corner(tile), float)
        self.meshes = np.load(MESHES / f"{tile[0]}_{tile[1]}.npz")

    def _triangles(self, wanted):
        """In the frame of the tile; wanted: tells whether a "group|material" is to be read."""
        found = [np.zeros((0, 3, 3))]
        for key in self.meshes.files:
            name, _, letter = key.rpartition("|")
            if letter == "f" and wanted(name):
                found.append(self.meshes[f"{name}|v"].astype(float)[self.meshes[key].reshape(-1, 3)])
        return np.concatenate(found)

    def _covered(self, triangles):
        """Cells under these triangles, their edges included."""
        cells = np.zeros((SIDE, SIDE), "u1")
        places = np.round((triangles[..., :2] / CELL + MARGIN) * (1 << SHIFT)).astype("i4")
        for corners in places:
            cv2.fillConvexPoly(cells, corners, 1, lineType=8, shift=SHIFT)
        return cells

    @cached_property
    def _to_roads(self):
        return self._distance_to(self._covered(self._triangles(lambda name: name.partition("|")[0] in ROADS)))

    @cached_property
    def _to_built(self):
        groups = ROADS + BUILT + HOUSES
        return self._distance_to(self._covered(self._triangles(lambda name: name.partition("|")[0] in groups)))

    @cached_property
    def _to_houses(self):
        """Only their walls: the edge of a roof stands out."""
        walls = self._triangles(lambda name: name.partition("|")[0] in HOUSES)
        normal = np.cross(walls[:, 1] - walls[:, 0], walls[:, 2] - walls[:, 0])
        upright = np.abs(normal[:, 2]) < 0.2 * np.linalg.norm(normal, axis=1)
        return self._distance_to(self._covered(walls[upright & (np.ptp(walls[..., 2], axis=1) > WALL)]))

    @staticmethod
    def _distance_to(cells):
        return cv2.distanceTransform(1 - cells, cv2.DIST_L2, 5) * CELL

    def _read(self, image, places):
        columns, rows = (np.floor((places - self.corner) / CELL).astype(int) + MARGIN).clip(0, SIDE - 1).T
        return image[rows, columns]

    def to_roads(self, places):
        """Distance to the nearest road, street or car park (m)."""
        return self._read(self._to_roads, places)

    def to_built(self, places):
        """Distance to the nearest thing that is not bare ground (m)."""
        return self._read(self._to_built, places)

    def to_houses(self, places):
        """Distance to the nearest wall (m)."""
        return self._read(self._to_houses, places)

    def altitudes(self, places, islands=False):
        """Of the bare ground, or of the lawns of the roundabouts; nan where there is none."""
        triangles, tree = self._lawns if islands else self._terrain
        found = np.full(len(places), np.nan)
        if not len(triangles):
            return found
        local = places - self.corner
        ranks, below = tree.query(shapely.points(local), "intersects")
        a, b, c = np.moveaxis(triangles[below], 1, 0)
        d1, d2, p = b - a, c - a, local[ranks] - a[:, :2]
        area = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
        u = (p[:, 0] * d2[:, 1] - p[:, 1] * d2[:, 0]) / area
        v = (d1[:, 0] * p[:, 1] - d1[:, 1] * p[:, 0]) / area
        level = a[:, 2] + u * d1[:, 2] + v * d2[:, 2]
        np.fmax.at(found, ranks, level)
        return found

    @cached_property
    def _terrain(self):
        return self._indexed(self._triangles(lambda name: name.partition("|")[0] == "terrain"))

    @cached_property
    def _lawns(self):
        return self._indexed(self._triangles(lambda name: name in ("pavements|lawn", "pavements|pavement")))

    @staticmethod
    def _indexed(triangles):
        d1, d2 = triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0]
        flat = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) > 1e-6
        triangles = triangles[flat]
        return triangles, shapely.STRtree(shapely.polygons(triangles[..., :2]))

    def terrain_facets(self, area):
        """Terrain triangles touching an outline, in the tile frame."""
        tree = self._terrain[1]
        return tree.geometries[tree.query(area, "intersects")]

    def occupied_ground(self, area):
        """Keep lawns and gravel off existing pavements, roads, houses and water."""
        groups = ROADS + BUILT + HOUSES + ("wall",)
        triangles = self._triangles(lambda name: name.partition("|")[0] in groups)
        _, tree = self._indexed(triangles)
        faces = tree.geometries[tree.query(area, "intersects")]
        return shapely.union_all(faces, grid_size=0.01)

    def water_edges(self):
        """Tree trunks from the laser survey may stand in water after the lake has been cut."""
        _, tree = self._indexed(self._triangles(lambda name: name.partition("|")[0] == "water"))
        return shapely.union_all(tree.geometries, grid_size=0.01).buffer(0.35)
