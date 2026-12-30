"""The two borders of a route, between which one skis: those of the run on the map, but never into the trees."""

from dataclasses import dataclass

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d, minimum_filter1d

from workshop.shapes.polylines import resample, runs, smoothed, tangents, to_the_left
from workshop.ski_lifts import ground
from workshop.ski_runs.survey import NORDIC

PACE = 6.0  # between two points of a route (m)
REACHES = (7, 13, 15, 13)  # from the middle of a run to its edge, by level, where the map only has a line (m)
NORDIC_REACH = 3  # the same for a cross-country trail (m)
WIDEST, NARROWEST = 28, 2.0  # m
TREE = 1.8  # what is higher than this stands in the way (m)
BEND = 0.7  # share of the radius of a bend that one may use on its inner side
LEAST = 20  # points of a route worth keeping


@dataclass
class Route:
    """left, right: x, y of the borders, seen by someone going down; heights: altitudes of the ground there; hump: how
    much higher the ground is halfway between them than a straight line would be."""

    kind: str
    level: np.ndarray  # at each point
    groomed: np.ndarray
    again: np.ndarray  # where another route already goes
    left: np.ndarray
    right: np.ndarray
    heights: np.ndarray  # (n, 2)
    hump: np.ndarray

    @property
    def outline(self):
        return shapely.Polygon(np.vstack([self.left, self.right[::-1]]))


def between_borders(pieces, areas):
    """Routes made of these pieces, without the parts that nobody surveyed: they cannot be seen from the road.
    areas: shapely tree of the runs whose outlines are on the map."""
    line = np.vstack([np.c_[p.places, np.tile((p.level, p.groomed, p.again), (len(p.places), 1))] for p in pieces])
    line = line[np.r_[True, np.hypot(*np.diff(line[:, :2], axis=0).T) > 0.01]]
    line = resample(line, PACE)
    middle, level, (groomed, again) = smoothed(line, 1.2), line[:, 2].round().astype(int), line[:, 3:].T > 0.5
    aside = to_the_left(tangents(middle))
    usual = np.full(len(middle), NORDIC_REACH) if pieces[0].kind == NORDIC else np.array(REACHES)[level]
    bend = _bend(middle)
    borders = []
    for side in (1, -1):
        reach = _reach(middle, aside * side, usual, areas)
        reach = np.minimum(reach, BEND / np.maximum(bend * side, 1e-6))
        reach = gaussian_filter1d(minimum_filter1d(reach, 3), 1.5)
        borders.append(middle + aside * side * np.maximum(reach, NARROWEST)[:, None])
    left, right = borders
    heights = np.c_[ground.altitude(left), ground.altitude(right)]
    hump = gaussian_filter1d(np.nan_to_num(ground.altitude((left + right) / 2) - heights.mean(1)), 1.0)
    known = np.isfinite(heights).all(1)
    return [
        Route(pieces[0].kind, level[a:b], groomed[a:b], again[a:b], left[a:b], right[a:b], heights[a:b], hump[a:b])
        for a, b in runs(known)
        if b - a >= LEAST
    ]


def _bend(middle):
    """One over the radius, positive to the left (1/m)."""
    ahead = tangents(middle)
    angle = np.arctan2(ahead[:, 1], ahead[:, 0])
    return gaussian_filter1d(np.gradient(np.unwrap(angle)) / PACE, 1.0)


def _reach(middle, aside, usual, areas):
    """How far one can go sideways from each point."""
    steps = np.arange(1, WIDEST + 1)
    places = middle[:, None] + aside[:, None] * steps[None, :, None]
    blocked = ground.vegetation(places.reshape(-1, 2)).reshape(len(middle), -1) > TREE
    free = np.where(blocked.any(1), blocked.argmax(1), WIDEST)
    # where the map has the outline of the run: up to there
    points, inside = shapely.points(middle), np.zeros(places.shape[:2], bool)
    for n, k in zip(*areas.query(points, "intersects"), strict=True):
        inside[n] |= shapely.contains_xy(areas.geometries[k], *places[n].T)
    drawn = np.where(inside.all(1), WIDEST, (~inside).argmax(1))
    return np.minimum(free, np.where(drawn > 0, drawn, usual)).astype(float)
