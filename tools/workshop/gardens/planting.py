"""Chooses where the ornamental trees and the flowers of a tile grow."""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner, tile_of
from workshop.gardens.ground import TileGround
from workshop.gardens.species import HEIGHTS, KINDS, flower_share, tree_share
from workshop.roundabouts.designs import DESIGNS
from workshop.vegetation.instances import upright
from workshop.vegetation.plot import patches
from workshop.vegetation.species import BRIGHTEST, FIRST_BROADLEAF, IMAGES

VALUES = 16  # per plant in a file, see vegetation/instances.py
WITHIN = 260.0  # m from the road: further away, the trees stay those of the forests
FIRS = 3  # the first images of the trees of the forests
IN_GARDENS = 26.0  # a conifer this close to a house was planted there (m)
ROOTS = 0.12  # a plant goes this deep into the ground (m)

FRONTS = 90.0  # m from the road: up to there, some houses have flowers along their walls
SEGMENT = 4.5  # length of wall that has the same flowers, or none (m)
FLOWERED = 0.30  # share of the walls
BORDERS = (
    ("red_mound", "pink_mound"),
    ("lupins", "cosmos", "rudbeckia"),
    ("lavender", "yellow_mound"),
    ("pink_mound", "lavender", "yarrow"),
    ("cosmos", "pink_mound", "lupins"),
    ("yellow_mound", "red_mound"),
    ("rudbeckia", "lavender"),
)
SHRUBS = (  # kind, share, lowest and highest (m)
    ("thuja", 0.17, 2.4, 5.0),
    ("clipped_bush", 0.24, 0.8, 1.5),
    ("purple_shrub", 0.13, 1.2, 2.2),
    ("yellow_shrub", 0.13, 1.0, 1.8),
    ("mountain_pine", 0.13, 1.0, 1.8),
    ("clipped_cone", 0.08, 1.2, 2.2),
    ("rowan", 0.12, 3.2, 5.5),
)
VERGE = 1.5, 9.5  # distances to the edge of the road between which wild flowers grow (m)
WILD = ("meadow", "meadow", "meadow", "yarrow", "yarrow")


class Plants(NamedTuple):
    """One value each. kinds: names of species.py."""

    kinds: np.ndarray
    places: np.ndarray
    altitudes: np.ndarray
    heights: np.ndarray

    @classmethod
    def together(cls, plants):
        nothing = cls(np.zeros(0, "U16"), np.zeros((0, 2)), np.zeros(0), np.zeros(0))
        return cls(*(np.concatenate(values) for values in zip(nothing, *plants, strict=True)))

    def __getitem__(self, kept):
        return Plants(*(values[kept] for values in self))


class Roadside(NamedTuple):
    """The part of the route that goes through the valley."""

    tree: cKDTree  # of its axis
    half_width: np.ndarray
    with_parks: bool = False


class TileGarden:
    def __init__(self, tile, road, trees):
        """trees: of the forests and gardens already planted there, as in their file."""
        self.tile, self.road, self.trees = tile, road, trees
        self.draws = np.random.default_rng(tile[0] * 7919 + tile[1])
        self.ground = TileGround(tile)
        west, south = tile_corner(tile)
        self.places_of_trees = np.c_[west + trees[:, 3], south - trees[:, 11]].astype(float)
        self.on_islands = self._what_islands_hold()

    def _to_road(self, places):
        """Distance to the edge of the main road (m)."""
        distance, k = self.road.tree.query(places)
        return distance - self.road.half_width[k]

    # ------------------------------------------------ trees
    def grow_trees(self):
        """Returns the ranks of the trees that others replace, and the latter."""
        islands, replaced = self.on_islands[0], np.zeros(len(self.trees), bool)
        for design in DESIGNS:
            radius = design.radius or max([5.0, *(np.hypot(p.east, p.north) + 2.0 for p in design.plants)])
            replaced |= np.hypot(*(self.places_of_trees - design.centre).T) < radius
        kinds = self._other_kinds()
        kinds[replaced] = ""
        changed = kinds != ""
        altitudes, heights = self.trees[changed, 7], self.trees[changed, 5]
        others = Plants(kinds[changed], self.places_of_trees[changed], altitudes + ROOTS, heights)
        grown = Plants.together([islands, others, self._shrubs()])
        return np.flatnonzero(replaced | changed), grown

    def _other_kinds(self):
        """Birches, poplars, maples and rowans among the broadleaves, in groups; garden firs near the houses."""
        n = len(self.trees)
        kinds, chance = np.zeros(n, "U16"), self.draws.random(n)
        if not n:
            return kinds
        images, heights, places = (self.trees[:, 15] * IMAGES).astype(int), self.trees[:, 5], self.places_of_trees
        near = self._to_road(places) < WITHIN
        broadleaf = near & (images >= FIRST_BROADLEAF)
        groups, other_groups = patches(places, 7.0), patches(places[:, ::-1] + 811, 11.0)
        kinds[broadleaf & (heights < 7.5) & (chance > 0.72)] = "rowan"
        kinds[broadleaf & (heights >= 4) & (other_groups > 0.15) & (chance < 0.42)] = "maple"
        kinds[broadleaf & (heights > 5) & (groups > 0.10) & (chance < 0.68)] = "birch"
        kinds[broadleaf & (heights > 12.5) & (other_groups < -0.45) & (chance < 0.7)] = "poplar"
        fir = near & (images < FIRS) & (heights > 3.5) & (chance < 0.4)
        fir[fir] = self.ground.to_houses(places[fir]) < IN_GARDENS
        kinds[fir] = np.where(chance[fir] < 0.26, "blue_spruce", "cedar")
        return kinds

    def _shrubs(self):
        """Clipped shrubs and small trees around the houses."""
        places = self._scattered(5.2)
        ground, chance = self.ground, self.draws.random(len(places))
        kept = (chance < 0.34) & (self._to_road(places) < FRONTS)
        kept[kept] = np.abs(ground.to_houses(places[kept]) - 4.2) < 2.4
        kept[kept] = (ground.to_built(places[kept]) > 1.1) & (ground.to_roads(places[kept]) > 2.2)
        if len(self.places_of_trees):
            kept[kept] = cKDTree(self.places_of_trees).query(places[kept])[0] > 2.6
        places = places[kept]
        shares = np.array([shrub[1] for shrub in SHRUBS])
        which = self.draws.choice(len(SHRUBS), len(places), p=shares / shares.sum())
        lowest, highest = (np.array([shrub[k] for shrub in SHRUBS])[which] for k in (2, 3))
        kinds = np.array([shrub[0] for shrub in SHRUBS])[which].astype("U16")
        return self._on_ground(kinds, places, self.draws.uniform(lowest, highest))

    # ------------------------------------------------ flowers
    def grow_flowers(self):
        return Plants.together([self.on_islands[1], self._borders(), self._wild_flowers()])

    def _borders(self):
        """Along the walls of some houses."""
        places, ground = self._scattered(0.4), self.ground
        kept = self._to_road(places) < FRONTS
        kept[kept] = np.abs(ground.to_houses(places[kept]) - 0.85) < 0.38
        kept[kept] = (ground.to_built(places[kept]) > 0.2) & (ground.to_roads(places[kept]) > 1.4)
        places = places[kept]
        cells = np.floor(places / SEGMENT).astype(np.int64)
        chance = (cells[:, 0] * 7349 + cells[:, 1] * 9151 + cells[:, 0] * cells[:, 1] % 613) % 1000 / 1000
        places, chance = places[chance < FLOWERED], chance[chance < FLOWERED]
        border = (chance / FLOWERED * len(BORDERS)).astype(int)
        drawn = self.draws.random(len(places))
        kinds = np.array([BORDERS[b][int(d * len(BORDERS[b]))] for b, d in zip(border, drawn, strict=True)], "U16")
        return self._on_ground(kinds, places)

    def _wild_flowers(self):
        """In the grass beside the road, in patches."""
        places, ground = self._scattered(0.9), self.ground
        to_road = self._to_road(places)
        kept = (to_road > VERGE[0]) & (to_road < VERGE[1])
        places = places[kept]
        density = np.clip(0.12 + 0.55 * patches(places, 2.2) + 0.25 * patches(places + 977, 9.0), 0, 0.75)
        kept = self.draws.random(len(places)) < density
        kept[kept] = (ground.to_built(places[kept]) > 0.6) & (ground.to_houses(places[kept]) > 3.0)
        places = places[kept]
        kinds = self.draws.choice(np.array(WILD, "U16"), len(places))
        tall = patches(places[:, ::-1] + 313, 4.0) > 0.55
        kinds[tall & (self.draws.random(len(places)) < 0.6)] = "willowherb"
        return self._on_ground(kinds, places)

    # ------------------------------------------------ both
    def _scattered(self, spacing):
        """Places all over the tile, one in each square of this side."""
        line = np.arange(spacing / 2, TILE - spacing / 2, spacing)
        x, y = (grid.ravel() for grid in np.meshgrid(line, line))
        places = np.c_[x, y] + self.ground.corner
        near = self.road.tree.query(places, distance_upper_bound=FRONTS + 10)[0] < np.inf
        places = places[near]
        return places + self.draws.uniform(-0.45, 0.45, places.shape) * spacing

    def _on_ground(self, kinds, places, heights=None):
        """heights: None for flowers, whose size is known."""
        altitudes = self.ground.altitudes(places)
        if heights is None:
            heights = _natural(kinds) * self.draws.uniform(0.75, 1.15, len(kinds))
        return Plants(kinds, places, altitudes, heights)[np.isfinite(altitudes)]

    def _what_islands_hold(self):
        """Trees, then flowers of the roundabouts that are on this tile."""
        trees, flowers = [], []
        for design in DESIGNS:
            if np.hypot(*(np.array(design.centre) - self.ground.corner - TILE / 2)) > 0.8 * TILE:
                continue
            for plant in design.plants:
                trees.append((plant.kind, *(np.array(design.centre) + [plant.east, plant.north]), plant.height))
            for bed in design.beds:
                flowers += self._in_bed(bed, design.centre)
        found = []
        for rows in (trees, flowers):
            kinds = np.array([row[0] for row in rows], "U16")
            places = np.array([row[1:3] for row in rows], float).reshape(-1, 2)
            heights = np.array([row[3] for row in rows], float)
            here = np.array([tile_of(place) == self.tile for place in places], bool)
            plants = Plants(kinds, places, np.full(len(rows), np.nan), heights)[here]
            found.append(plants._replace(altitudes=self.ground.altitudes(plants.places, islands=True)))
        return [plants[np.isfinite(plants.altitudes)] for plants in found]

    def _in_bed(self, bed, centre):
        """The same clumps for all the tiles that the bed touches."""
        draws = np.random.default_rng(int(centre[0] + 13 * bed.outline.centroid.x + 7 * bed.outline.centroid.y))
        west, south, east, north = bed.outline.buffer(-0.1).bounds
        rows = []
        for j, y in enumerate(np.arange(south, north + 0.01, bed.spacing * 0.87)):
            for x in np.arange(west + (j % 2) * bed.spacing / 2, east + 0.01, bed.spacing):
                place = np.array([x, y]) + draws.uniform(-0.12, 0.12, 2) * bed.spacing
                kind = bed.flowers[draws.integers(len(bed.flowers))]
                if bed.outline.covers(shapely.Point(place)):
                    rows.append((kind, *(place + centre), HEIGHTS[kind] * draws.uniform(0.85, 1.15)))
        return rows


def _natural(kinds):
    return np.array([HEIGHTS[kind] for kind in kinds], float)


def tree_buffer(tile, plants, draws):
    """Same instances as in a .trees file, but for the sheet of the gardens."""
    kinds = [KINDS[kind] for kind in plants.kinds]
    breadth = np.array([kind.breadth for kind in kinds]) * draws.uniform(0.9, 1.1, len(kinds))
    tints = np.array([kind.tint for kind in kinds]).reshape(-1, 3) * draws.uniform(0.86, 1.12, (len(kinds), 1))
    share = np.array([tree_share(kind) for kind in plants.kinds])
    return _buffer(tile, plants, breadth, tints, share, draws)


def flower_buffer(tile, plants, draws):
    count = len(plants.kinds)
    share = np.array([flower_share(kind) for kind in plants.kinds])
    return _buffer(tile, plants, draws.uniform(0.9, 1.15, count), draws.uniform(0.85, 1.1, (count, 3)), share, draws)


def _buffer(tile, plants, breadth, tints, share, draws):
    width = plants.heights * breadth
    turns = draws.uniform(0, 2 * np.pi, len(width))
    colours = np.clip(tints / BRIGHTEST, 0, 2.5)
    return upright(tile, plants.places, plants.altitudes - ROOTS, (width, plants.heights, width), turns, colours, share)
