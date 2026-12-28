"""Bushes of a tile: low vegetation measured by the survey, moorland at altitude, hedges and flower beds of the
villages.
"""

import numpy as np

from workshop.vegetation.instances import upright
from workshop.vegetation.photo import greenish, leafy, tint
from workshop.vegetation.plot import Grid, Planted, patches
from workshop.vegetation.species import BRIGHTEST, BUSH_PROPORTIONS, IMAGES

GRIDS = Grid(2.6, 0, 110), Grid(5.0, 110, 300)
VISIBLE = 0.35  # height from which the survey tells a bush from the grass (m)


def plant_bushes(plot):
    bushes = _wild(plot)
    if plot.scenery.gardens.zone.intersects(plot.zone):
        pairs = zip(bushes, _of_gardens(plot), strict=True)
        bushes = tuple(np.concatenate(pair) for pair in pairs)
    places, colors, heights, altitudes, to_edge, images = bushes
    off_road = to_edge > heights * BUSH_PROPORTIONS[images] * 0.55 + 0.5
    places, colors, heights, altitudes, images = (
        values[off_road] for values in (places, colors, heights, altitudes, images)
    )
    n, draws = len(places), plot.draws
    if not n:
        return Planted()
    tints = np.clip(tint(colors, (0.62, 0.8), 0.6), 0.4, 1.3) * draws.uniform(0.85, 1.12, (n, 1))
    widths = heights * draws.uniform(0.95, 1.35, n)
    turns = draws.uniform(0, 6.28, n)
    size, alpha = (widths, heights, widths), (images + 0.5) / IMAGES
    buffer = upright(plot.tile, places, altitudes - 0.1 * heights, size, turns, tints / BRIGHTEST, alpha)
    return Planted(n, buffer.tobytes())


def _wild(plot):
    """Places, colours of the photo, heights, altitudes, distances to the edge of the roads and images."""
    draws = plot.draws
    places = plot.candidates(*GRIDS)
    to_edge = plot.roadside(places).to_edge
    colors = plot.read(plot.photo, places)
    measured = plot.standing()[plot.relief.nearest_cell(plot.tile, places)]
    altitudes = plot.ground(places)
    heath = np.clip((altitudes - 1250) / 500, 0, 1) * np.clip(patches(places, 13.0) * 1.6 - 0.35, 0, 1)
    chance = draws.random(len(places))
    seen = (measured > VISIBLE) & (measured < 1.6) & (chance < 0.6)
    guessed = (measured < 0.5) & (chance < 0.16 * heath + 0.006)
    kept = greenish(colors) & (seen | guessed) & plot.clear_of(places, hard=2.0, water=0.8, paths=1.0)
    kept &= plot.read(plot.painted.town, places) < 0.3
    places, colors, measured, altitudes, to_edge = (
        values[kept] for values in (places, colors, measured, altitudes, to_edge)
    )
    n = len(places)
    heights = np.where(measured > VISIBLE, measured * 1.35, 0) + draws.uniform(0.35, 0.8, n)
    heights = np.clip(heights, 0.45, 2.1) * np.where(altitudes > 1500, 0.8, 1)
    dark = draws.random(n) < np.clip((altitudes - 700) / 1200, 0.25, 0.85)
    images = np.where(dark, draws.choice([2, 3], n), draws.choice([0, 1], n))
    return places, colors, heights, altitudes, to_edge, images


def _of_gardens(plot):
    """Clipped hedges and flower beds of the villages surveyed up close; same values as _wild."""
    hedges = plot.within(plot.scenery.gardens.hedges)
    colors = plot.read(plot.photo, hedges)
    kept = leafy(colors) & plot.clear_of(hedges, hard=0.6) & ~plot.read(plot.painted.built, hedges)
    hedges, colors = hedges[kept], colors[kept]
    places = hedges[:, :2]
    images = plot.draws.choice([0, 1], len(hedges))
    return places, colors, hedges[:, 2] * 1.12, plot.ground(places), plot.roadside(places).to_edge, images
