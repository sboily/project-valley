"""The roof of a building, read from the laser model, or made up when the laser shows nothing readable."""

from typing import NamedTuple

import numpy as np
import shapely
from shapely.affinity import translate

from workshop.village.character import Character
from workshop.village.drawing.wall import ROAD_HALF_WIDTH
from workshop.village.houses.church import BELL_TOWER
from workshop.village.houses.dormers import add_dormers, find_dormers
from workshop.village.houses.roof_planes import MOST_PLANES, altitude, fit_planes, main_axis, wall_axes
from workshop.village.houses.roof_slopes import cut_into_slopes
from workshop.village.houses.steeples import steeples_over
from workshop.village.survey import Scan

AREA_PER_PLANE = 35  # m² of the large residences, whose roofs are cut into many slopes
PART_OF_ROOF = 0.06  # that a slope covers at least: the dormers are read afterwards
SMALLEST_PLANE = 48  # large enough on any roof (cells of the laser model)
BEFORE_IT = 0.6  # share of the height of a block under which the laser model is older than it
LOW_ROOF = 4.8  # under this height, a roof does not overhang the road (m)


class Roof(NamedTuple):
    outline: shapely.Polygon  # with the overhang
    slopes: list
    flat: bool
    scan: Scan  # its surface is that of the roof drawn
    cells: np.ndarray  # those of the scan that show the roof
    dormers: list


def _slope(plane):
    return np.hypot(plane[0], plane[1])


def _gable(house, scan, inside, foot):
    """Gable roof across the narrow side, at the height of BD TOPO: recent building, or hidden by trees."""
    area = house.footprint.area
    height = float(np.clip(house.topo["hauteur"] or (3.0 if area < 40 else 6.5), 2.4, 18))
    corners = np.array(house.footprint.minimum_rotated_rectangle.exterior.coords)[:4]
    one, other = corners[1] - corners[0], corners[2] - corners[1]
    narrow = other if np.hypot(*one) >= np.hypot(*other) else one
    half_width = np.hypot(*narrow) / 2
    across = narrow / (2 * half_width)
    centre = corners.mean(0)
    slope = 0.5 if area < 700 else 0.12
    ridge = foot + height + (slope * half_width if area > 60 else 0.3)
    sides = (1, -1)
    planes = [np.r_[-across * slope * side, ridge + slope * side * (across @ centre)] for side in sides]
    offset = (np.c_[scan.x.ravel(), scan.y.ravel()] - centre) @ across
    masks = [inside & (offset * side > 0).reshape(inside.shape) for side in sides]
    scan.surface = np.minimum(*[altitude(plane, scan.x, scan.y) for plane in planes])
    return planes, masks


def _flatten_terraces(planes, masks, scan, inside):
    """Cluttered terrace: flat slab."""
    limit = np.median(scan.surface[inside]) - 1.5
    return [
        np.r_[0.0, 0.0, np.percentile(scan.surface[cells], 25)]
        if _slope(plane) < 0.45 and np.median(scan.surface[cells]) < limit
        else plane
        for plane, cells in zip(planes, masks, strict=True)
    ]


def _overhang(house, flat, is_church):
    if flat:
        return 0.12
    if house.footprint.area < 25:
        return 0.35
    return 0.45 if is_church else 0.8


def _off_the_road(outline, house, road, scan, inside):
    """A low roof does not overhang the road."""
    footprint = house.footprint
    if not shapely.dwithin(road, outline, 6.0):
        return outline
    x, y = house.recess
    near = shapely.intersection(road, footprint.buffer(30).envelope)
    way = translate(near.buffer(ROAD_HALF_WIDTH + 0.12), -x, -y)
    height = scan.surface - scan.ground
    cells = inside & shapely.contains_xy(way.buffer(2.0), scan.x, scan.y)
    if cells.any() and np.nanmedian(height[cells]) < LOW_ROOF and way.intersection(footprint).area < 0.5:
        return outline.difference(way)
    return outline


def read_roof(site, house, neighbours, is_church, rng, overhang=None):
    """None when there is nothing to draw: terrace, slab, cellar.

    neighbours: footprint of the buildings around; overhang: None for the usual one (m).
    """
    footprint = house.footprint
    scan = site.laser.around(footprint.bounds)
    x, y = scan.x, scan.y
    inside = shapely.contains_xy(footprint.buffer(-0.15) if footprint.area > 25 else footprint, x, y)
    if inside.sum() < 4:
        return None
    for steeple in steeples_over(footprint):
        half = steeple.width / 2 + 1.2
        inside &= np.maximum(np.abs(x - steeple.centre[0]), np.abs(y - steeple.centre[1])) > half
    if is_church:
        inside &= np.maximum(np.abs(x - BELL_TOWER[0]), np.abs(y - BELL_TOWER[1])) > 4.6
    height = scan.surface - scan.ground
    usual = np.median(height[inside])
    cells = inside & (height > 1.7)
    modern = house.block or site.character == Character.VALLEY
    axes = wall_axes(footprint) if modern else [main_axis(footprint)]
    planes, masks = [], []
    if modern and usual > 1.5 * (house.topo["hauteur"] or usual) + 2:
        cells = np.zeros_like(cells)  # the laser saw a tree above it
    if house.block and usual < BEFORE_IT * (house.topo["hauteur"] or 0):
        cells = np.zeros_like(cells)  # the laser saw what stood there before it was built
    if cells.sum() > 0.55 * inside.sum() and usual > 1.9:
        if modern:
            most = int(np.clip(footprint.area / AREA_PER_PLANE, MOST_PLANES, 40))
            fewest = np.clip(PART_OF_ROOF * cells.sum(), 12, SMALLEST_PLANE)
            planes, masks = fit_planes(scan, cells, axes, rng, most, fewest)
        else:
            planes, masks = fit_planes(scan, cells, axes, rng)
    if usual < 1.0 and (house.topo["hauteur"] or 9) < 4.5 and not house.facades:
        return None
    drawn = Scan(x, y, scan.surface, scan.ground)
    least_read = 0.3 if modern else 0.5
    if not planes or sum(m.sum() for m in masks) < least_read * inside.sum():
        corners = np.array(footprint.exterior.coords)[:-1]
        planes, masks = _gable(house, drawn, inside, np.median(site.ground(corners[:, 0], corners[:, 1])))
        cells = inside
    if house.facades and house.facades[0].style.terrace:
        planes = _flatten_terraces(planes, masks, drawn, inside)
    flat = all(_slope(plane) < 0.07 for plane in planes)
    if flat or overhang is None:
        overhang = _overhang(house, flat, is_church)
    wide = footprint.buffer(overhang, join_style="mitre", mitre_limit=2)
    covered = [shape.buffer(0.25, join_style="mitre") for shape, top in house.galleries if top > usual - 0.8]
    wide = shapely.union_all([wide, *covered]) if covered and not flat else wide
    outline = _off_the_road(wide.difference(neighbours.buffer(0.02)), house, site.road, scan, inside)
    largest = max(getattr(outline, "geoms", [outline]), key=lambda g: g.intersection(footprint).area)
    outline = shapely.Polygon(largest.exterior).simplify(0.03)
    extend_edges = modern or site.character == Character.BUSINESS
    slopes = cut_into_slopes(outline, drawn, cells, (planes, masks), axes, extend_edges)
    dormers = find_dormers(slopes, drawn, cells, footprint) if modern and cells is not inside else []
    return Roof(outline, add_dormers(slopes, dormers), flat, drawn, cells, dormers)
