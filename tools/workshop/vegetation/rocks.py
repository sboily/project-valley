"""Rocks of a tile: where the survey shows a chaotic ground, at the foot of grey slopes, a few lone boulders in the
alpine pastures, and the blocks lined up along the lay-bys.
"""

import numpy as np

from workshop.vegetation.instances import upright
from workshop.vegetation.photo import greenish
from workshop.vegetation.plot import Grid, Planted, patches

GRIDS = Grid(2.2, 0, 60), Grid(4.2, 60, 170), Grid(7.5, 170, 300)
SHAPES = 6  # models of rocks in the game
LARGE = 0.55  # size from which a rock is shown from far away (m)
BLOCK_COLOR, BLOCK_TO_ROAD = 0.55, 3.0  # grey of the blocks of the lay-bys, and their distance to the road (m)


def scatter_rocks(plot, roughness):
    """roughness: image laid on the tile, see fine_relief.Ground."""
    places, colors, altitudes, to_edge, sizes, steepness = _fallen(plot, roughness)
    blocks = plot.within(plot.route.car_parks.blocks)
    if len(blocks):
        n = len(blocks)
        places = np.vstack([places, blocks[:, :2]])
        colors = np.vstack([colors, np.full((n, 3), BLOCK_COLOR)])
        altitudes = np.r_[altitudes, plot.ground(blocks[:, :2])]
        to_edge = np.r_[to_edge, np.full(n, BLOCK_TO_ROAD)]
        sizes = np.r_[sizes, blocks[:, 2]]
        steepness = np.r_[steepness, np.zeros(n)]
    n, draws = len(places), plot.draws
    if not n:
        return Planted()
    lightness = colors.mean(1, keepdims=True)
    hue = 1 + (colors / np.maximum(lightness, 0.05) - 1) * 0.45
    tints = np.clip(np.clip(lightness, 0.3, 0.75) * hue * 1.25, 0, 1) * draws.uniform(0.75, 1.1, (n, 1))
    kind = draws.integers(0, SHAPES, n) + SHAPES * (sizes < LARGE)
    length = sizes * draws.uniform(0.8, 1.2, n)
    width = sizes * draws.uniform(0.8, 1.2, n)
    height = sizes * draws.uniform(0.75, 1.25, n)
    buried = sizes * (0.13 + 0.20 * np.clip(steepness, 0, 1))
    turns = draws.uniform(0, 6.28, n)
    stops_the_car = ((sizes > 0.45) & (to_edge < 16)).astype(float)
    buffer = upright(plot.tile, places, altitudes - buried, (length, height, width), turns, tints, stops_the_car)
    # number of rocks of each kind (the large ones, shape by shape, then the small ones), then the rocks in this order
    counts = np.bincount(kind, minlength=2 * SHAPES).astype("<u4")
    return Planted(n, counts.tobytes() + buffer[np.argsort(kind, kind="stable")].tobytes())


def _fallen(plot, roughness):
    """Places, colours of the photo, altitudes, distances to the edge of the roads, sizes and slopes of the ground."""
    draws = plot.draws
    places = plot.candidates(*GRIDS)
    to_edge = plot.roadside(places).to_edge
    colors = plot.read(plot.photo, places)
    altitudes = plot.ground(places)
    steepness = np.hypot(*plot.slope(places).T)
    rough = plot.read(roughness, places) * np.clip((to_edge - 2) / 9, 0.15, 1)
    grey = ~greenish(colors) & (colors.max(1) - colors.min(1) < 0.16)
    pastures = np.clip((altitudes - 900) / 900, 0, 1)
    chance = (
        np.clip((rough - 0.15) / 0.6, 0, 0.3) * (steepness < 1.3)
        + grey * np.clip(steepness - 0.2, 0, 0.5) * 0.16 * (steepness < 1.2)
        + (0.004 + 0.035 * np.clip(patches(places, 21.0) * 1.5 - 0.5, 0, 1)) * pastures
    )
    kept = (draws.random(len(places)) < chance) & (steepness < 1.5)
    kept &= plot.clear_of(places, hard=2.4, water=0.3, paths=0.9)
    kept &= (plot.read(plot.painted.town, places) < 0.15) & ~plot.read(plot.painted.built, places)
    values = places, colors, altitudes, to_edge, rough, steepness
    places, colors, altitudes, to_edge, rough, steepness = (v[kept] for v in values)
    sizes = 0.24 * draws.random(len(places)) ** -0.55 * (1 + 1.6 * np.clip(rough, 0, 0.8))  # many small ones, few large
    sizes = np.minimum(np.clip(sizes, 0.24, 3.0), np.clip((to_edge - 1.2) * 0.55, 0, 3))
    kept = sizes > 0.22
    return tuple(values[kept] for values in (places, colors, altitudes, to_edge, sizes, steepness))
