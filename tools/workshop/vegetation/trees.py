"""Trees of a tile. Close to the route, from the best source available, in this order:

- the villages surveyed up close: each tree, measured;
- the detailed mountains: each tree, measured too (forest.py), at any distance from the route;
- elsewhere, trees scattered where the surface model rises above the ground and where the photo is green.
"""

from dataclasses import dataclass

import numpy as np
import shapely
from scipy.ndimage import maximum_filter

from workshop.road.tunnels.shape import VAULT_HEIGHT
from workshop.vegetation.forest import DARK, NO_STAND, choose_images, tree_buffer
from workshop.vegetation.instances import upright
from workshop.vegetation.photo import leafy, tint
from workshop.vegetation.plot import Grid, Planted
from workshop.vegetation.species import BRIGHTEST, FIRST_BROADLEAF, IMAGES, TREE_PROPORTIONS

GRIDS = Grid(5.5, 0, 90), Grid(8.0, 90, 300)
NEAR = 300  # up to this distance from the route, each tree is placed with care (m)
NOT_CHOSEN = -1  # image of a tree whose species is not known yet


@dataclass
class Found:
    """Trees to plant, one value each."""

    places: np.ndarray
    heights: np.ndarray  # m
    colors: np.ndarray  # of the photo
    crowns: np.ndarray  # radius (m), nan when it was not measured
    images: np.ndarray  # see species.py, or NOT_CHOSEN

    def __len__(self):
        return len(self.places)

    def __getitem__(self, kept):
        return Found(*(values[kept] for values in vars(self).values()))

    def __add__(self, more):
        pairs = zip(vars(self).values(), vars(more).values(), strict=True)
        return Found(*(np.concatenate(pair) for pair in pairs))


@dataclass
class Grown:
    """Trees at their final size, one value each."""

    places: np.ndarray
    altitudes: np.ndarray
    heights: np.ndarray
    widths: np.ndarray  # m, for an image as wide as it is high
    images: np.ndarray
    turns: np.ndarray  # angle around the vertical
    colors: np.ndarray

    def __getitem__(self, kept):
        return Grown(*(values[kept] for values in vars(self).values()))

    def crown_radius(self):
        return 0.5 * TREE_PROPORTIONS[self.images] * self.widths


def plant_trees(plot, surveyed):
    """surveyed: Trees of the detailed mountains, None outside them."""
    near = _near_route(plot, surveyed)
    count, content = _planted(plot, near, surveyed is not None) if len(near) else (0, b"")
    if surveyed is not None and len(surveyed):
        far = plant_far_trees(plot, surveyed)
        count, content = count + far.count, content + far.content
    return Planted(count, content if count else None)


def plant_far_trees(plot, surveyed):
    """More than NEAR metres from the route: the surveyed trees as they are."""
    distance = plot.route.axis_tree.query(surveyed.places)[0]
    trees = surveyed[(distance >= NEAR) & plot.clear_of(surveyed.places, hard=0.6)]
    return Planted(len(trees), tree_buffer(plot.tile, trees, plot.ground(trees.places) - 0.25))


def _near_route(plot, surveyed):
    trees = _seen_from_above(plot)
    in_village = plot.scenery.gardens.zone.intersects(plot.zone)
    if in_village:
        trees = _outside_village(plot, trees) + _of_village(plot)
    if surveyed is None:
        return trees
    measured = trees[np.isfinite(trees.crowns)]
    if len(measured):
        _choose_from_stands(plot, measured)
    places = surveyed.places
    kept = plot.route.axis_tree.query(places)[0] < NEAR
    kept[kept] = ~shapely.contains_xy(plot.scenery.gardens.zone, *places[kept].T)
    more = surveyed[kept]
    return measured + Found(more.places, more.heights, plot.read(plot.photo, more.places), more.crowns, more.images)


def _seen_from_above(plot):
    """Trees scattered where the survey and the photo show some."""
    route, found = plot.route, []
    for grid in GRIDS:
        places = plot.scattered(grid.spacing, 0.42)
        distance, k = route.axis_tree.query(places)
        above_tunnel = route.in_tunnel[k] & (plot.relief(*places.T) > route.altitude[k] + VAULT_HEIGHT + 2)
        free = (distance > route.half_width[k] + 3.4) | above_tunnel
        found.append(places[(distance >= grid.nearest) & (distance < grid.farthest) & free])
    places = np.vstack(found)
    heights = maximum_filter(plot.standing(), 3)[plot.relief.nearest_cell(plot.tile, places)]
    colors = plot.read(plot.photo, places)
    tree = (heights > 1.4) & (heights < 45) & leafy(colors, 0.93, 0.98)
    tree &= plot.clear_of(places, hard=2.2, water=0.8, paths=1.2)
    places, heights, colors = places[tree], heights[tree], colors[tree]
    if len(places):
        away = np.ones(len(places), bool)
        away[plot.scenery.building_tree.query(shapely.points(places), "dwithin", 1.8)[0]] = False
        places, heights, colors = places[away], heights[away], colors[away]
    return Found(places, heights, colors, np.full(len(places), np.nan), np.full(len(places), NOT_CHOSEN))


def _outside_village(plot, trees):
    x, y = trees.places.T
    near = plot.route.axis_tree.query(trees.places)[0] < NEAR
    return trees[~(shapely.contains_xy(plot.scenery.gardens.zone, x, y) & near)]


def _of_village(plot):
    trees = plot.within(plot.scenery.gardens.trees)
    colors = plot.read(plot.photo, trees)
    green = leafy(colors) | (colors.mean(1) < 0.3)
    trees, colors = trees[green], colors[green]
    return Found(trees[:, :2], trees[:, 2], colors, trees[:, 3], np.full(len(trees), NOT_CHOSEN))


def _choose_from_stands(plot, trees):
    """Species of the trees of a village, where BD Forêt or the photo tells it."""
    stands, lightness = plot.scenery.mountains.stands.at(trees.places), trees.colors.mean(1)
    images = choose_images(stands, trees.heights, trees.crowns, lightness, plot.draws)[0]
    trees.images = np.where((stands != NO_STAND) | (lightness < DARK), images, NOT_CHOSEN)


def _planted(plot, found, in_mountains):
    """Number of trees and their buffer."""
    trees = _off_roads(plot, _grown(plot, found), np.isfinite(found.crowns))
    tints = np.clip(tint(trees.colors, (0.72, 0.75), 0.55), 0.5, 1.3)
    tints = tints * plot.draws.uniform(0.88, 1.1, (len(tints), 1))
    if in_mountains:
        tints = tints * np.where(trees.images[:, None] < FIRST_BROADLEAF, [0.54, 0.62, 0.55], [0.64, 0.72, 0.58])
    size = trees.widths, trees.heights, trees.widths
    alpha = (trees.images + 0.5) / IMAGES
    altitudes = trees.altitudes - 0.12
    buffer = upright(plot.tile, trees.places, altitudes, size, trees.turns, tints / BRIGHTEST, alpha)
    return len(tints), buffer.tobytes()


def _grown(plot, found):
    """Final size and species of the trees; conifers become more frequent with the altitude."""
    n, draws = len(found), plot.draws
    altitudes = plot.ground(found.places)
    heights = np.clip(found.heights, 1.6, 32) * draws.uniform(0.88, 1.1, n)
    conifer = (draws.random(n) < np.clip((altitudes - 350) / 900, 0.1, 0.93)) & (heights > 3.5)
    conifers = draws.choice([0, 1, 2, 3, 4], n, p=[0.26, 0.3, 0.28, 0.08, 0.08])
    broadleaves = draws.choice([5, 6, 7], n, p=[0.6, 0.2, 0.2])
    images = np.where(conifer, conifers, np.where(heights > 6.5, 5, broadleaves))
    turns = draws.uniform(0, 2 * np.pi, n)
    widths = heights * draws.uniform(0.9, 1.2, n) * np.where(conifer & (heights > 14), 0.92, 1.05)
    measured = np.isfinite(found.crowns)
    if measured.any():
        chosen, crowns = found.images[measured], found.crowns[measured]
        images[measured] = np.where(chosen >= 0, chosen, _guessed_images(heights[measured], crowns, draws))
        width = 2.15 * crowns / TREE_PROPORTIONS[images[measured]]
        widths[measured] = np.clip(width, 0.55 * heights[measured], 1.35 * heights[measured])
    return Grown(found.places, altitudes, heights, widths, images, turns, found.colors)


def _guessed_images(heights, crowns, draws):
    """Slender trees are conifers, the others are broadleaves."""
    slender = (crowns < 0.19 * heights) & (heights > 4)
    conifers = draws.choice([0, 1, 2], len(crowns))
    large = (heights > 5) & (crowns > 0.3 * heights) | (draws.random(len(crowns)) < 0.6)
    return np.where(slender, conifers, np.where(large, 5, 6))


def _off_roads(plot, trees, measured):
    """No foliage above or across the road: a tree that is too close moves away, then shrinks, otherwise it
    disappears.
    """
    route = plot.route
    foliage_start = np.where((trees.images == 1) | (trees.images == 2), 0.1, 0.3)  # share of the height

    def spreads_above(heights, k):
        """The foliage starts high enough for the cars to pass under it."""
        road, ground = route.altitude[k], trees.altitudes
        return (ground + foliage_start * heights - road > 6.5) & (ground > road - 0.5)

    distance, k = route.axis_tree.query(trees.places)
    radius = trees.crown_radius()
    below = trees.altitudes + trees.heights < route.altitude[k] - 0.3
    harmless = route.in_tunnel[k] | below
    required = np.where(spreads_above(trees.heights, k), 0.6, 1.0) * radius + 0.35
    push = np.where(harmless, 0, np.clip(required - (distance - route.half_width[k]), 0, 4.0))
    away = (trees.places - route.axis[k]) / np.maximum(distance, 0.1)[:, None]
    trees.places = plot.kept_inside(trees.places + away * push[:, None])
    trees.altitudes = plot.ground(trees.places)

    distance, k = route.axis_tree.query(trees.places)
    beyond_edge = distance - route.half_width[k]
    to_streets = plot.to_streets(trees.places, 30)
    room = np.where(harmless, 1, (beyond_edge - 0.35) / (required - 0.35))
    share = np.minimum(np.minimum(room, (to_streets - 0.1) / radius), 1.0)
    heights = trees.heights * share
    kept = (share > 0.5) & (heights > 1.4)
    off_paved = measured & (beyond_edge > 0.8) & (to_streets > 0.5)
    kept &= plot.clear_of(trees.places, hard=1.0) | off_paved
    kept &= plot.clear_of(trees.places, water=0.6, paths=0.8)
    # at the exit of the tunnels too, where the nearest point of the route may be underground
    distance, k = plot.scenery.open_air_tree.query(trees.places)
    k = plot.scenery.open_air[k]
    needed = np.where(spreads_above(heights, k), 0.6, 1.0) * radius * share
    kept &= (distance - route.half_width[k] > needed) | (trees.altitudes + heights < route.altitude[k] - 0.3)
    trees.heights, trees.widths = heights, trees.widths * share
    return trees[kept]
