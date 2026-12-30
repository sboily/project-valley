"""What people can walk on in one tile, cell by cell, read from the meshes of the "geometry" step."""

from dataclasses import dataclass

import cv2
import numpy as np

from workshop.frame import TILE, tile_corner
from workshop.paths import ASSETS, MESHES

CELL = 0.25  # m
MARGIN = 80  # cells of the neighbouring tiles that are taken in on each side, so that the tiles agree along their edges
SIDE = round(TILE / CELL) + 2 * MARGIN
NOTHING, PAVEMENT, STREET, ROAD = range(4)  # what a cell is made of
# group|material of the meshes -> what it is; the last one wins
SURFACES = {
    "parkings|parking": STREET,
    "streets|roadway": STREET,
    "road|roadway": ROAD,
    "streets|setts": PAVEMENT,
    "pavements|pavement": PAVEMENT,
    "structures|pavement": PAVEMENT,
}
OBSTACLES = ("village", "buildings", "structures", "signs", "guardrails")
LOW, HIGH = 0.3, 1.9  # an obstacle reaches between these two heights above the ground (m)
BODY = 0.32  # from the middle of someone to their shoulder (m)
TRUNK = 0.35  # half width of a tree, with its roots (m)
VALUES = 16  # per tree in a file, see vegetation/instances.py


@dataclass
class Ground:
    """One cell every CELL metres, from the south to the north, MARGIN cells wider than the tile on each side."""

    kind: np.ndarray
    altitude: np.ndarray  # m; nothing where there is no surface
    free: np.ndarray  # nobody would hit anything there


def has_pavement(tile):
    file = MESHES / f"{tile[0]}_{tile[1]}.npz"
    if not file.exists():
        return False
    with np.load(file) as mesh:
        return any(f"{key}|v" in mesh.files for key, kind in SURFACES.items() if kind == PAVEMENT)


def _points_on(triangles, spacing):
    """Points spread over triangles, no further apart than this."""
    longest = np.linalg.norm(triangles - np.roll(triangles, 1, 1), axis=2).max(1)
    steps = np.maximum(np.ceil(longest / spacing).astype(int), 1)
    found = []
    for n in np.unique(steps):
        i, j = np.meshgrid(np.arange(n + 1), np.arange(n + 1))
        shares = np.stack([i, j, n - i - j], -1)[i + j <= n] / n
        found.append(np.einsum("ij,njk->nik", shares, triangles[steps == n]).reshape(-1, 3))
    return np.concatenate(found) if found else np.zeros((0, 3))


class _Meshes:
    """The triangles of a tile and of the edge of its neighbours, counted from the south-west corner of the cells."""

    def __init__(self, tile):
        self.files = []
        corner = np.array(tile_corner(tile), float) - MARGIN * CELL
        for i in range(-1, 2):
            for j in range(-1, 2):
                name = (tile[0] + i, tile[1] + j)
                file = MESHES / f"{name[0]}_{name[1]}.npz"
                if file.exists():
                    self.files.append((name, np.load(file), np.array(tile_corner(name)) - corner))

    def triangles(self, wanted):
        """wanted: tells whether a "group|material" is to be read."""
        found = [np.zeros((0, 3, 3))]
        for _, mesh, shift in self.files:
            for key in mesh.files:
                name, _, letter = key.rpartition("|")
                if letter != "f" or not wanted(name):
                    continue
                triangles = mesh[f"{name}|v"].astype(float)[mesh[key].reshape(-1, 3)]
                triangles[..., :2] += shift
                low, high = triangles[..., :2].min(1), triangles[..., :2].max(1)
                found.append(triangles[((high > 0) & (low < SIDE * CELL)).all(1)])
        return np.concatenate(found)

    def trees(self):
        found = [np.zeros((0, 2))]
        for name, _, shift in self.files:
            file = ASSETS / "trees" / f"{name[0]}_{name[1]}.trees"
            if file.exists():
                plants = np.fromfile(file, "<f4").reshape(-1, VALUES)
                found.append(np.c_[plants[:, 3], -plants[:, 11]] + shift)
        return np.concatenate(found)


def _cells(points):
    """Rows and columns of the points that fall in the tile, and which ones do."""
    columns, rows = np.floor(points[:, :2] / CELL).astype(int).T
    inside = (columns >= 0) & (rows >= 0) & (columns < SIDE) & (rows < SIDE)
    return rows[inside], columns[inside], inside


def read(tile):
    meshes = _Meshes(tile)
    kind = np.zeros((SIDE, SIDE), "u1")
    altitude = np.full((SIDE, SIDE), np.nan, "f4")
    for name, what in SURFACES.items():
        triangles = meshes.triangles(name.__eq__)
        normal = np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0])
        flat = np.abs(normal[:, 2]) > 0.8 * np.linalg.norm(normal, axis=1)
        points = _points_on(triangles[flat], CELL * 0.6)
        rows, columns, inside = _cells(points)
        kind[rows, columns] = what
        altitude[rows, columns] = points[inside, 2]
    return Ground(kind, altitude, _free(meshes, kind, altitude))


def _free(meshes, kind, altitude):
    walked = cv2.dilate((kind == PAVEMENT).astype("u1"), np.ones((9, 9), "u1"))
    # the altitude is needed a little beyond the pavements, where the walls that line them stand
    around = np.where(np.isnan(altitude), -1e4, altitude)
    around = cv2.dilate(around, np.ones((5, 5), "u1"))
    triangles = meshes.triangles(lambda name: name.partition("|")[0] in OBSTACLES and name not in SURFACES)
    low = np.clip(np.floor(triangles[..., :2].min(1) / CELL).astype(int), 0, SIDE - 1)
    high = np.clip(np.floor(triangles[..., :2].max(1) / CELL).astype(int), 0, SIDE - 1)
    total = cv2.integral(walked)
    near = (
        total[high[:, 1] + 1, high[:, 0] + 1]
        - total[low[:, 1], high[:, 0] + 1]
        - total[high[:, 1] + 1, low[:, 0]]
        + total[low[:, 1], low[:, 0]]
    )
    points = _points_on(triangles[near > 0], CELL * 0.8)
    rows, columns, inside = _cells(points)
    above = points[inside, 2] - around[rows, columns]
    hit = (above > LOW) & (above < HIGH)
    blocked = np.ones((SIDE, SIDE), "u1")
    blocked[rows[hit], columns[hit]] = 0
    clearance = cv2.distanceTransform(blocked, cv2.DIST_L2, 5) * CELL
    free = clearance > BODY
    rows, columns, _ = _cells(meshes.trees())
    trunks = np.ones((SIDE, SIDE), "u1")
    trunks[rows, columns] = 0
    return free & (cv2.distanceTransform(trunks, cv2.DIST_L2, 5) * CELL > TRUNK + BODY)
