"""Grass of a tile: mown band next to the shoulder, then tall grass, then meadow, and the lawn of the roundabouts.

Grouped in squares of 64 m, for the short-range display of the game.
"""

import numpy as np
import shapely

from workshop.frame import TILE, tile_of
from workshop.vegetation.photo import greenish
from workshop.vegetation.plot import Grid, Planted, patches

GRIDS = Grid(0.72, 0, 16), Grid(0.95, 16, 32), Grid(1.5, 32, 60)
SHOULDER = 1.15  # width without grass along the roads (m)
MOWN = 1.7  # distance to the road up to which the grass is mown (m)
MOWN_LAWN = 0.45  # height of the tufts on the island of a roundabout that is looked after
FARTHEST = 36  # distance to the road up to which grass is shown (m)
SQUARE = 64  # m
SQUARES = TILE // SQUARE  # along one side of a tile


def sow_grass(plot, roughness):
    """roughness: image laid on the tile, see fine_relief.Ground."""
    places, to_edge, k, slopes = _verges(plot, roughness)
    if not len(places):
        return Planted()
    tufts = _tufts(plot, places, to_edge, k, slopes)
    for bed in plot.scenery.flower_beds:
        if tile_of(bed.centre) == plot.tile:
            pairs = zip(tufts, _lawn(plot, bed), strict=True)
            tufts = tuple(np.concatenate(pair) for pair in pairs)
    return Planted(len(tufts[0]), _content(plot, *tufts))


def _verges(plot, roughness):
    """Places along the roads where grass grows, distances to their edge, nearest points of the route and slopes."""
    route, draws = plot.route, plot.draws
    places = plot.candidates(*GRIDS)
    to_axis, k, to_edge = plot.roadside(places)
    kept = (to_edge > SHOULDER) & (to_edge < FARTHEST) & (to_axis - route.half_width[k] > SHOULDER)
    kept &= (to_edge < 10) | (draws.random(len(places)) < 0.55)
    places, k, to_edge = places[kept], k[kept], to_edge[kept]
    colors = plot.read(plot.photo, places)
    town = plot.read(plot.painted.town, places)
    slopes = plot.slope(places)
    steepness = np.hypot(*slopes.T)
    density = np.clip(1.25 - to_edge / 34 + patches(places, 3.4) * 0.3 - steepness * 0.35, 0.15, 1)
    density = density * np.where(to_edge < MOWN, 0.6, 1)
    kept = plot.scenery.with_verge[k] & plot.clear_of(places, hard=0.35, water=0.5, paths=0.2)
    kept &= ~plot.read(plot.painted.built, places) & (town < 0.75)
    kept &= greenish(colors) | ((to_edge < 7) & (town < 0.1))
    kept &= (steepness < 1.25) & ((plot.read(roughness, places) < 0.45) | (to_edge < 9))
    kept &= draws.random(len(places)) < density
    return places[kept], to_edge[kept], k[kept], slopes[kept]


def _tufts(plot, places, to_edge, k, slopes):
    """Places, altitudes, heights, widths and slopes of the tufts."""
    route, draws, n = plot.route, plot.draws, len(places)
    altitudes, road = plot.ground(places), route.altitude[k]
    beside_route = (to_edge < 2) & (route.axis_tree.query(places)[0] < route.half_width[k] + 2)
    altitudes = np.where(beside_route, np.minimum(altitudes, road + 0.1), altitudes)
    slopes[beside_route] *= 0.4
    mountain = np.clip((road - 1300) / 600, 0, 1)
    tall = np.exp(-(((to_edge - 3.2) / 1.7) ** 2)) * (1 - 0.35 * mountain)
    heights = (
        draws.uniform(0.6, 0.95, n) * np.where(to_edge < MOWN, 0.8, 1.0) * (1 - 0.15 * mountain)
        + tall * draws.uniform(0.25, 0.9, n)
        + np.clip(patches(places, 6.0) - 0.45, 0, 1) * draws.uniform(0, 0.6, n)
    )
    widths = np.clip(heights, 0.6, 1.2) * np.where(to_edge > 14, 1.25, 1.0) * draws.uniform(0.9, 1.15, n)
    return places, altitudes, heights, widths, slopes


def _lawn(plot, bed):
    """Lawn of a roundabout; same values as _tufts."""
    draws, n = plot.draws, int(bed.radius * bed.radius * 5)
    angle = draws.uniform(0, 2 * np.pi, n)
    away = np.sqrt(draws.random(n)) * bed.radius * 0.9
    places = bed.centre + np.c_[np.cos(angle), np.sin(angle)] * away[:, None]
    inside = bed.radius - np.hypot(*(places - bed.centre).T)
    places = plot.kept_inside(places)
    heights, widths = draws.uniform(0.4, 0.8, n), draws.uniform(0.8, 1.1, n)
    if bed.lawn is None:
        altitudes = bed.altitude(plot.route.street_height(*places.T), inside)
        return places, altitudes, heights, widths, np.zeros((n, 2))
    on_lawn = shapely.contains_xy(bed.lawn, *places.T)
    places, heights, widths = places[on_lawn], heights[on_lawn] * MOWN_LAWN, widths[on_lawn]
    inside = shapely.distance(bed.heart.exterior, shapely.points(places))
    altitudes = bed.altitude(plot.route.street_height(*places.T), inside)
    return places, altitudes, heights, widths, np.zeros((len(places), 2))


def _content(plot, places, altitudes, heights, widths, slopes):
    """Number of tufts in each square, then 12 numbers per tuft (see instances.py), square by square."""
    turns = plot.draws.uniform(0, 2 * np.pi, len(places))
    cos, sin, zero = np.cos(turns), np.sin(turns), np.zeros(len(places))
    x, z = places[:, 0] - plot.corner[0], -(places[:, 1] - plot.corner[1])
    # the tuft is tilted like the ground: its foot stays on it everywhere on a slope
    along, across = slopes[:, 0] * cos + slopes[:, 1] * sin, slopes[:, 0] * sin - slopes[:, 1] * cos
    first_row = widths * cos, zero, widths * sin, x
    second_row = widths * along, heights, widths * across, altitudes - 0.03
    third_row = -widths * sin, zero, widths * cos, z
    buffer = np.column_stack([*first_row, *second_row, *third_row]).astype("<f4")
    square = (x // SQUARE).astype(int) + SQUARES * (-z // SQUARE).astype(int)
    counts = np.bincount(square, minlength=SQUARES**2).astype("<u4")
    return counts.tobytes() + buffer[np.argsort(square, kind="stable")].tobytes()
