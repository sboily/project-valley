"""What changes with the seasons.

- Larches: the only conifers that turn yellow and then lose their needles. They share the image of the firs; they are
  told apart by the decimal part of 8 x alpha in the .trees files (0.8 instead of 0.5). Species from BD Forêt in the
  detailed mountains, plausible elsewhere.
- seasons/foliage.bin: width, height, then two bytes per cell of 15.6 m: share of the ground covered by broadleaves, by
  larches. Same frame as sky/relief.bin. It tells which forests of the aerial photo turn russet and where dead leaves
  gather.
- seasons/shelters.png: same frame; light in the tunnels and galleries of the route, where snow does not reach the road.
"""

import struct
from dataclasses import dataclass

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom
from scipy.spatial import cKDTree

from workshop import godot_import
from workshop.paths import ASSETS
from workshop.route_file import RouteFile
from workshop.vegetation import forest
from workshop.vegetation.species import FIRST_BROADLEAF, TREE_PROPORTIONS

LAST_FIR = 2  # species that may be larches: 0 to 2
LARCH_MARK, OTHER_MARK = 0.8, 0.5  # decimal part of 8 x alpha
WITHOUT_LARCH, WITH_LARCH = 50, 77  # km: from one to the other, the larch gradually replaces the fir
SURVEYED = 285  # the trees are known up to this distance from the road (m)
PLAUSIBLE = 0.30  # weight of the guesses: low enough to count only where the photo shows a wood


@dataclass
class Frame:
    """Grid of the map: twice as fine as the altitudes of sky/relief.bin."""

    west: float
    north: float
    cell: float
    width: int
    height: int
    altitude: np.ndarray

    @classmethod
    def read(cls):
        raw = (ASSETS / "sky" / "relief.bin").read_bytes()
        width, height = struct.unpack("<ii", raw[:8])
        west, north, step = struct.unpack("<fff", raw[8:20])
        altitude = np.frombuffer(raw[20:], "<u2").reshape(height, width) / 10.0
        return cls(west, north, step / 2, width * 2, height * 2, zoom(altitude, 2, order=1))

    def x(self, column):
        return self.west + (column + 0.5) * self.cell

    def z(self, row):
        return self.north + (row + 0.5) * self.cell

    def rank(self, x, z):
        row = np.clip(((z - self.north) / self.cell).astype(int), 0, self.height - 1)
        return row * self.width + np.clip(((x - self.west) / self.cell).astype(int), 0, self.width - 1)


class Seasons:
    def __init__(self, route, frame):
        self.route, self.frame = route, frame
        self.stands = forest.Stands()
        self.surveyed_tiles = set(route.detailed_mountains)
        self.cover = np.zeros((2, frame.height * frame.width))  # broadleaves, larches
        self.count = np.zeros(3, int)  # trees, broadleaves, larches
        self.west_east = [route.points[int(km * 1000 / route.step)][0] for km in (WITHOUT_LARCH, WITH_LARCH)]

    def _eastness(self, x):
        west, east = self.west_east
        return np.clip((x - west) / (east - west), 0, 1)

    def _larch_share(self, tile, species, x, altitude, east, north):
        """Probability that each tree is a larch."""
        fir = species <= LAST_FIR
        if tile not in self.surveyed_tiles:
            guess = (0.04 + 0.6 * self._eastness(x)) * np.clip((altitude - 900) / 400, 0, 1)
            return np.where(fir, guess, 0) * (species != 0)
        stand = self.stands.at(np.c_[east, north])
        elsewhere = np.where(species == 0, 0.1, 0.7)
        surveyed = np.select(
            [stand == forest.LARCH, np.isin(stand, (forest.FIR, forest.PINE))], [0.98, 0.05], elsewhere
        )
        return np.where(fir, surveyed, 0)

    def mark_larches(self, file):
        """Chooses the larches of a tile, writes them into its .trees file and adds its trees to the map."""
        trees = np.fromfile(file, "<f4").reshape(-1, 16).copy()
        if not len(trees):
            return
        i, j = map(int, file.stem.split("_"))
        size = self.route.tile
        species = np.floor(trees[:, 15] * 8).astype(int)
        east, north = trees[:, 3] + i * size, j * size - trees[:, 11]
        x, z = east - self.route.origin_east, self.route.origin_north - north
        chance = np.random.default_rng(i * 104729 + j).random(len(trees))
        larch = chance < self._larch_share((i, j), species, x, trees[:, 7], east, north)
        trees[:, 15] = (species + np.where(larch, LARCH_MARK, OTHER_MARK)) / 8
        file.write_bytes(trees.astype("<f4").tobytes())
        radius = 0.42 * TREE_PROPORTIONS[species] * np.hypot(trees[:, 0], trees[:, 2])
        shaded = np.pi * radius * radius / self.frame.cell**2
        rank = self.frame.rank(x, z)
        broadleaf = species >= FIRST_BROADLEAF
        for layer, chosen in enumerate((broadleaf, larch)):
            np.add.at(self.cover[layer], rank[chosen], shaded[chosen])
        self.count += [len(trees), broadleaf.sum(), larch.sum()]

    def _surveyed(self):
        """1 where the trees are known, 0 elsewhere, softly in between."""
        frame, axis = self.frame, self.route.points[:, [0, 2]]
        known = np.zeros((frame.height, frame.width), "f4")
        u, v = np.meshgrid(frame.x(np.arange(frame.width)), frame.z(np.arange(frame.height)))
        around = (
            (u > axis[:, 0].min() - 300)
            & (u < axis[:, 0].max() + 300)
            & (v > axis[:, 1].min() - 300)
            & (v < axis[:, 1].max() + 300)
        )
        points = np.c_[u[around], v[around]]
        known[around] = cKDTree(axis).query(points, distance_upper_bound=SURVEYED, workers=8)[0] < SURVEYED
        size = self.route.tile
        cells = int(round(size / frame.cell)) + 1
        for i, j in self.route.detailed_mountains:
            column = int((i * size - self.route.origin_east - frame.west) / frame.cell)
            row = int((self.route.origin_north - (j + 1) * size - frame.north) / frame.cell)
            known[max(row, 0) : row + cells, max(column, 0) : column + cells] = 1
        return gaussian_filter(known, 2.0)

    def foliage(self):
        """Shares of the ground under broadleaves and larches. Where trees are not surveyed: plausible, from the
        altitude and the longitude.
        """
        frame, known = self.frame, self._surveyed()
        cover = [1 - np.exp(-1.3 * gaussian_filter(c.reshape(frame.height, frame.width), 0.8)) for c in self.cover]
        altitude = frame.altitude
        eastness = self._eastness(frame.x(np.arange(frame.width)))[None]
        larch = (0.02 + 0.8 * eastness) * np.clip((altitude - 1000) / 400, 0, 1)
        broadleaf = (1 - np.clip((altitude - 350) / 1300, 0, 0.93)) * (1 - larch)
        layers = [
            c * known + PLAUSIBLE * guess * (1 - known) for c, guess in zip(cover, (broadleaf, larch), strict=True)
        ]
        return np.stack(layers, -1), known

    def shelters(self):
        """Tunnels and galleries: the cells less than 18 m from their axis, a little inside the portals."""
        frame, route = self.frame, self.route
        light = np.zeros((frame.height, frame.width), "f4")
        for start, end in route.tunnels:
            first, last = int((start * 1000 + 12) / route.step), int((end * 1000 - 12) / route.step)
            for x, z in route.points[first : last + 1][:, [0, 2]]:
                column, row = int((x - frame.west) / frame.cell), int((z - frame.north) / frame.cell)
                rows, columns = np.mgrid[row - 2 : row + 3, column - 2 : column + 3]
                distance = np.hypot(frame.x(columns) - x, frame.z(rows) - z)
                light[rows, columns] = np.maximum(light[rows, columns], np.clip((26 - distance) / 8, 0, 1))
        return light


def main():
    frame = Frame.read()
    seasons = Seasons(RouteFile(), frame)
    for file in sorted((ASSETS / "trees").glob("*.trees")):
        seasons.mark_larches(file)
    folder = ASSETS / "seasons"
    folder.mkdir(exist_ok=True)
    foliage, known = seasons.foliage()
    size = struct.pack("<ii", frame.width, frame.height)
    (folder / "foliage.bin").write_bytes(size + (np.clip(foliage, 0, 1) * 255).round().astype("u1").tobytes())
    Image.fromarray((seasons.shelters() * 255).round().astype("u1")).save(folder / "shelters.png")
    godot_import.raw_texture(folder / "shelters.png")
    trees, broadleaves, larches = seasons.count
    print(
        f"{trees} trees: {broadleaves} broadleaves, {larches} larches; map {frame.width} x {frame.height}, "
        f"average cover along the tiles {foliage[known > 0.9].mean(0).round(3)}"
    )
