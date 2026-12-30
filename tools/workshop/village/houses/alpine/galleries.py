"""Light constructions that BD TOPO has against the chalets and the blocks of flats: they are their balconies."""

from typing import NamedTuple

import numpy as np
import shapely

LARGEST = 60  # m²
TOUCHING = 0.6  # m
SMALLEST_HOUSE = 1.5  # times the area of the gallery
DEPTHS = (0.9, 2.4)  # of the balconies drawn there (m)
NARROWEST = 1.2  # m


class Span(NamedTuple):
    """Part of a wall that has balconies."""

    start: float
    end: float
    depth: float
    height: float  # of its top above the ground (m)


def attach_galleries(houses, only_to_blocks=False):
    """Takes the light constructions that touch a larger building out of the list, and gives them to this building."""
    light = [
        house
        for house in houses
        if house.topo["construction_legere"] and house.footprint.area < LARGEST and not house.facades
    ]
    others = [house for house in houses if not house.topo["construction_legere"] or house.facades]
    tree = shapely.STRtree([house.footprint for house in others])
    left = []
    for gallery in light:
        shape = gallery.footprint
        near = [others[k] for k in tree.query(shape, "dwithin", TOUCHING)]
        near = [house for house in near if house.footprint.area > SMALLEST_HOUSE * shape.area]
        if only_to_blocks:
            near = [house for house in near if house.block]
        if near:
            owner = max(near, key=lambda house: house.footprint.buffer(TOUCHING).intersection(shape).area)
            owner.galleries.append((shape, gallery.topo["hauteur"] or 0.0))
        else:
            left.append(gallery)
    return sorted([*others, *left], key=lambda house: house.key)


def spans_along(side, galleries):
    """Those in front of a wall."""
    along = (side.end - side.start) / side.length
    foot = [side.start, side.end, side.end + side.outward * 3.5, side.start + side.outward * 3.5]
    strip = shapely.Polygon(foot).buffer(0)
    spans = []
    for shape, height in galleries:
        part = shape.intersection(strip)
        if part.is_empty or part.area < 1:
            continue
        q = shapely.get_coordinates(part) - side.start
        u, d = q @ along, q @ side.outward
        if d.min() < TOUCHING + 0.2 and np.ptp(u) > NARROWEST and d.max() > 0.7:
            spans.append(Span(float(u.min()), float(u.max()), float(np.clip(d.max(), *DEPTHS)), height))
    return spans
