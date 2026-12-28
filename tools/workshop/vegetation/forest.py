"""Forests of the detailed mountains: every tree is a summit of the vegetation height model surveyed by laser (1 m
grid).

Place, height and width are measured. The species comes from the stands of BD Forêt, the outline of the tree and the
lightness of the aerial photo, which also gives its tint.
"""

import json
from dataclasses import dataclass

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter, maximum_filter
from scipy.spatial import cKDTree

from workshop.download.corridor import files_of
from workshop.download.mountains import FOREST
from workshop.frame import IMAGE_MARGIN, IMAGE_SIDE, TILE, tile_corner
from workshop.vegetation.instances import upright
from workshop.vegetation.photo import leafy, read_photo, tint
from workshop.vegetation.species import BRIGHTEST, IMAGES, TREE_PROPORTIONS

LARCH, PINE, FIR, BROADLEAF, MIXED, NO_STAND = "M", "P", "S", "F", "X", "-"  # main species of a stand
HIGHEST_TREE = 42  # what is higher is an error of the survey (m)
# trees between two heights are the summits of a window that reaches this far on each side (m)
WINDOWS = ((1, 1.5, 5.0), (2, 5.0, 11.0), (3, 11.0, 60.0))
WIDEST_CROWN = 7.0  # radius (m)
DARK = 0.27  # lightness of the photo under which a tree is dark


@dataclass
class Trees:
    """One value per tree."""

    places: np.ndarray  # (n, 2), Lambert-93
    heights: np.ndarray  # m
    crowns: np.ndarray  # radius (m)
    images: np.ndarray  # see species.py
    tints: np.ndarray  # (n, 3)

    def __len__(self):
        return len(self.places)

    def __getitem__(self, kept):
        return Trees(self.places[kept], self.heights[kept], self.crowns[kept], self.images[kept], self.tints[kept])


class Stands:
    """Stands of BD Forêt and their main species."""

    def __init__(self):
        shapes, species = [], []
        for stand in (stand for file in files_of(FOREST) for stand in json.loads(file.read_text())):
            name = (stand["a"].get("tfv") or "").lower()
            if "forêt" in name or "bois" in name or "peupl" in name:
                shapes.append(shapely.make_valid(shapely.force_2d(shapely.geometry.shape(stand["g"]))))
                species.append(self._species(name))
        self.tree = shapely.STRtree(shapes)
        self.species = np.array(species or [MIXED])

    @staticmethod
    def _species(name):
        if "mélèze" in name or "ouverte de conifères" in name:
            return LARCH
        if "pin" in name and "sapin" not in name:
            return PINE
        if "sapin" in name or "épicéa" in name:
            return FIR
        return BROADLEAF if "feuillus" in name and "conif" not in name else MIXED

    def at(self, places):
        """Main species under each place, NO_STAND outside the woods."""
        found = np.full(len(places), NO_STAND)
        point, stand = self.tree.query(shapely.points(places), "intersects")
        found[point] = self.species[stand]
        return found


def choose_images(stands, heights, crowns, lightness, draws):
    """Image of each tree, and which ones are larches, then conifers."""
    n = len(heights)
    chance = draws.random(n)
    slender = crowns < 0.25 * heights
    dark = lightness < DARK
    unknown = np.where(dark, chance < 0.85, np.where(heights > 4, chance < np.where(slender, 0.9, 0.2), chance < 0.35))
    conifer = np.select(
        [stands == LARCH, stands == PINE, stands == FIR, stands == BROADLEAF],
        [chance < 0.97, chance < 0.95, chance < 0.96, chance < 0.12],
        unknown,
    )
    # larches: light outline and soft green; pines and firs: dark
    elsewhere = np.isin(stands, (NO_STAND, MIXED)) & ~dark & (draws.random(n) < 0.6)
    larch = conifer & ((stands == LARCH) | elsewhere)
    round_and_low = ~slender & (heights < 14)
    pine = conifer & ~larch & ((stands == PINE) | round_and_low | (draws.random(n) < 0.3))
    larches, pines, firs = draws.choice([1, 2, 1], n), draws.choice([3, 4], n), draws.choice([0, 0, 1], n)
    broadleaves = np.where(heights > 6, 5, draws.choice([5, 6, 7], n, p=[0.5, 0.25, 0.25]))
    images = np.where(larch, larches, np.where(pine, pines, np.where(conifer, firs, broadleaves)))
    return images, larch, conifer


def surveyed_trees(tile, vegetation, buildings, stands, shading):
    """Trees of a tile. vegetation: height of what stands on the ground, 1 m grid; buildings: tree of their outlines;
    shading: see Mountains.shading.
    """
    draws = np.random.default_rng(tile[0] * 7919 + tile[1])
    west, south = tile_corner(tile)
    margin = (len(vegetation) - TILE) // 2
    west, north = west - margin, south + TILE + margin
    vegetation = np.where(vegetation > HIGHEST_TREE, 0, vegetation)
    _remove_buildings(vegetation, west, north, buildings)
    rows, columns, heights, crowns = _summits(vegetation, draws)
    places = np.c_[west + columns + 0.5, north - rows - 0.5]
    inside = (places // TILE == tile).all(1) & (crowns > 0.55) & (crowns > 0.06 * heights)
    places, heights, crowns = places[inside], heights[inside].astype(float), np.clip(crowns[inside], 0.7, WIDEST_CROWN)
    colors = _photo_colors(tile, places)
    lightness = colors.mean(1)
    stand = stands.at(places)
    kept = (stand != NO_STAND) | leafy(colors, 0.95, 0.97) | (lightness < DARK)
    places, heights, crowns, colors, lightness, stand = (
        a[kept] for a in (places, heights, crowns, colors, lightness, stand)
    )
    draws.random(len(places))  # used to choose something else: the draws that follow depend on it
    images, larch, conifer = choose_images(stand, heights, crowns, lightness, draws)
    tints = np.clip(tint(colors, (0.62, 0.85), [0.55, 0.5, 0.25], darkest=0.06), 0.42, 1.3)
    tints *= draws.uniform(0.84, 1.12, (len(places), 1))
    of_conifers = np.where(conifer[:, None], [0.46, 0.55, 0.52], [0.62, 0.70, 0.56])
    tints *= np.where(larch[:, None], [0.60, 0.68, 0.52], of_conifers)
    hidden_sky, shadow = shading(*places.T).T
    tints *= ((1 - 0.32 * shadow) * (1 - 0.55 * hidden_sky))[:, None]
    return Trees(places, heights, crowns, images, np.clip(tints, 0.2, 1.3))


def _remove_buildings(vegetation, west, north, buildings):
    """Roofs are not trees."""
    side = len(vegetation)
    for outline in buildings.geometries[buildings.query(shapely.box(west, north - side, west + side, north))]:
        outline = outline.buffer(1.6)
        x0, y0, x1, y1 = outline.bounds
        rows = slice(max(int(north - y1), 0), min(int(north - y0) + 1, side))
        columns = slice(max(int(x0 - west), 0), min(int(x1 - west) + 1, side))
        if rows.stop > rows.start and columns.stop > columns.start:
            x = west + np.arange(columns.start, columns.stop) + 0.5
            y = north - np.arange(rows.start, rows.stop) - 0.5
            vegetation[rows, columns][shapely.contains_xy(outline, *np.meshgrid(x, y))] = 0


def _summits(vegetation, draws):
    """Row, column, height and radius of the crown of each tree."""
    smooth = gaussian_filter(vegetation, 0.65) + draws.uniform(0, 1e-4, vegetation.shape)  # no two equal neighbours
    summit = np.zeros(vegetation.shape, bool)
    for reach, low, high in WINDOWS:
        summit |= (smooth == maximum_filter(smooth, 2 * reach + 1)) & (smooth >= low * 0.8) & (smooth < high)
    highest = maximum_filter(vegetation, 3)
    rows, columns = np.nonzero(summit & (highest > 1.6))
    heights = highest[rows, columns]
    if not len(rows):
        return rows, columns, heights, np.zeros(0)
    # each cell of foliage belongs to the nearest summit, if it is not much lower
    y, x = np.nonzero(vegetation > 1.4)
    distance, nearest = cKDTree(np.c_[columns, rows]).query(np.c_[x, y], distance_upper_bound=WIDEST_CROWN)
    of_tree = np.isfinite(distance)
    of_tree[of_tree] = vegetation[y[of_tree], x[of_tree]] > 0.35 * heights[nearest[of_tree]]
    area = np.bincount(nearest[of_tree], minlength=len(rows))
    return rows, columns, heights, np.sqrt(area / np.pi)


def _photo_colors(tile, places):
    photo = read_photo(tile)
    west, south = tile_corner(tile)
    side = len(photo)
    scale = side / IMAGE_SIDE
    rows = ((south + TILE + IMAGE_MARGIN - places[:, 1]) * scale).astype(int)
    columns = ((places[:, 0] - west + IMAGE_MARGIN) * scale).astype(int)
    return photo[np.clip(rows, 0, side - 1), np.clip(columns, 0, side - 1)]


def tree_buffer(tile, trees, altitudes):
    """Bytes of a .trees file."""
    draws = np.random.default_rng(tile[0] * 31 + tile[1])
    n = len(trees)
    heights = np.clip(trees.heights, 1.8, 38) * draws.uniform(0.96, 1.08, n)
    widths = np.clip(2.25 * trees.crowns / TREE_PROPORTIONS[trees.images], 0.55 * heights, 1.4 * heights)
    turns = draws.uniform(0, 2 * np.pi, n)
    size = widths, heights, widths
    alpha = (trees.images + 0.5) / IMAGES
    return upright(tile, trees.places, altitudes, size, turns, trees.tints / BRIGHTEST, alpha).tobytes()
