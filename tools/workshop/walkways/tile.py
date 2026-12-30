"""One tile of the walkways: its middle lines, its zebra crossings, and what is on the ground, for later questions."""

import zlib
from dataclasses import dataclass

import cv2
import numpy as np
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner
from workshop.paths import MESHES
from workshop.walkways import ground
from workshop.walkways.ground import CELL, MARGIN, PAVEMENT, ROAD, SIDE, STREET
from workshop.walkways.skeleton import thin

BAND = (0.5, 0.0, 0.0)  # colour of the paint of a zebra crossing: see LineStyle in signs/markings.py
BAND_LENGTH = (2.3, 3.1)  # m
BETWEEN_BANDS = 1.3  # at most (m)
FEWEST_BANDS = 3
SURROUNDED = 0.9  # share of the edge of an island that touches the road
REFUGE = 70.0  # surface of a refuge, at most (m²)
ROUND = 0.75  # a disc has 1, a square 0.79 (the edge is counted cell by cell)
WIDE = 2.0  # from the edges to the middle of a street or of a square with a way along each side, at least (m)
LARGE = 12.0  # surface of such a middle, at least (m²)


@dataclass
class Tile:
    name: tuple
    cells: np.ndarray  # (n, 2) of the middle lines: column and row, counted from the origin of Lambert-93
    room: np.ndarray  # from each of them to the nearest obstacle or edge (m)
    zebras: np.ndarray  # (n, 5): x, y of the middle, direction in which one crosses, half length (m)
    packed: tuple  # Ground, compressed

    def ground(self):
        kind, altitude, free = self.packed
        shape = (SIDE, SIDE)
        return ground.Ground(
            np.frombuffer(zlib.decompress(kind), "u1").reshape(shape),
            np.frombuffer(zlib.decompress(altitude), "f4").reshape(shape),
            np.unpackbits(np.frombuffer(zlib.decompress(free), "u1")).reshape(shape).astype(bool),
        )


def read(name):
    seen = ground.read(name)
    walkable = (seen.kind == PAVEMENT) & seen.free & ~_islands(seen.kind)
    room = cv2.distanceTransform(walkable.astype("u1"), cv2.DIST_L2, 5) * CELL
    inside = np.zeros_like(walkable)
    inside[MARGIN:-MARGIN, MARGIN:-MARGIN] = True
    rows, columns = np.nonzero(thin(walkable & ~_open_middle(room)) & inside)
    first = np.array(name) * round(TILE / CELL) - MARGIN
    packed = (seen.kind, seen.altitude, np.packbits(seen.free))
    return Tile(
        name,
        np.c_[columns, rows] + first,
        room[rows, columns],
        _zebras(name),
        tuple(zlib.compress(values.tobytes(), 1) for values in packed),
    )


def _islands(kind):
    """The pavements that the road surrounds: heart of the roundabouts, refuges between the two directions."""
    paved = (kind == PAVEMENT).astype("u1")
    driven = cv2.dilate(np.isin(kind, (STREET, ROAD)).astype("u1"), np.ones((5, 5), "u1"))
    islands = np.zeros_like(paved)
    for outline in cv2.findContours(paved, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0]:
        area, around = cv2.contourArea(outline) * CELL**2, cv2.arcLength(outline, True) * CELL
        surrounded = driven[outline[:, 0, 1], outline[:, 0, 0]].mean() > SURROUNDED
        if surrounded and (area < REFUGE or 4 * np.pi * area > ROUND * around**2):
            cv2.drawContours(islands, [outline], -1, 1, cv2.FILLED)
    return islands.astype(bool)


def _open_middle(room):
    """The middle of the squares and of the wide streets: people walk around it, along the edges."""
    count, labels, measures, _ = cv2.connectedComponentsWithStats((room > WIDE).astype("u1"))
    large = np.arange(count) > 0
    large &= measures[:, cv2.CC_STAT_AREA] * CELL**2 > LARGE
    return large[labels]


def _zebras(name):
    """The bands painted on the road, gathered crossing by crossing."""
    with np.load(MESHES / f"{name[0]}_{name[1]}.npz") as mesh:
        if "road_marking|paint|v" not in mesh.files:
            return np.zeros((0, 5))
        corners = mesh["road_marking|paint|v"].astype(float)
        colours = mesh["road_marking|paint|c"][:, :3]
        faces = mesh["road_marking|paint|f"].reshape(-1, 3)
    faces = faces[np.abs(colours[faces[:, 0]] - BAND).max(1) < 0.004]
    if not len(faces):
        return np.zeros((0, 5))
    middles, directions = _bands(corners[faces][..., :2])
    if not len(middles):
        return np.zeros((0, 5))
    found = []
    for group in _groups(middles, BETWEEN_BANDS):
        if len(group) >= FEWEST_BANDS:
            places = middles[group]
            across = np.array([-directions[group[0]][1], directions[group[0]][0]])
            along = (places - places.mean(0)) @ across
            centre = places.mean(0) + across * (along.max() + along.min()) / 2
            found.append([*(centre + tile_corner(name)), *across, np.ptp(along) / 2 + 0.55])
    return np.array(found).reshape(-1, 5)


def _bands(triangles):
    """Middle and direction of the painted rectangles that have the length of a band."""
    middles, directions = [], []
    for group in _groups(triangles.mean(1), 1.2, triangles):
        points = triangles[group].reshape(-1, 2)
        _, _, axes = np.linalg.svd(points - points.mean(0), full_matrices=False)
        length = np.ptp((points - points.mean(0)) @ axes[0])
        if BAND_LENGTH[0] < length < BAND_LENGTH[1]:
            middles.append((points.max(0) + points.min(0)) / 2)
            directions.append(axes[0])
    return np.array(middles), np.array(directions)


def _groups(places, reach, triangles=None):
    """Lists of the ranks of places close to each other; with triangles, those that share a corner."""
    parent = np.arange(len(places))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for i, j in cKDTree(places).query_pairs(reach):
        if triangles is None or np.abs(triangles[i][:, None] - triangles[j][None]).max(2).min() < 0.01:
            parent[root(i)] = root(j)
    gathered = {}
    for i in range(len(places)):
        gathered.setdefault(root(i), []).append(i)
    return list(gathered.values())
