"""Points of the mesh of the terrain around the route.

A grid that is fine near the road and coarse far away, with extra points on the ridges and in the hollows; then lines of
points along everything the terrain has to meet exactly: edges of the roads, of the streets, of the car parks, of the
water, of the dam.
"""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.download.briancon import TOWN
from workshop.frame import TILE
from workshop.geometry import under_bridges
from workshop.geometry.footprints import nearest
from workshop.shapes.polygons import outline_points


class Grid(NamedTuple):
    step: int  # m
    from_route: float  # used from this distance to the route (m)
    to_route: float
    bump: float = 0  # if not 0: only the points that differ from the average of their neighbours by more than this (m)
    mountains_only: bool = False  # only in the cells surveyed in detail, where the survey is followed more closely


ANYWHERE = 1e9
BESIDE_WALL = 1.4  # no point of the grids is closer to a rampart (m)
GRIDS = (
    Grid(4, 0, 30),
    Grid(8, 30, 130),
    Grid(4, 30, 130, bump=0.16),
    Grid(16, 130, 420),
    Grid(8, 130, 420, bump=0.4),
    Grid(32, 420, ANYWHERE),
    Grid(16, 420, ANYWHERE, bump=1.3),
    Grid(16, 420, ANYWHERE, mountains_only=True),
    Grid(8, 130, ANYWHERE, bump=0.22, mountains_only=True),
    Grid(4, 130, ANYWHERE, bump=0.4, mountains_only=True),
)


class PointList:
    """Places and altitudes added line by line."""

    def __init__(self):
        self.places, self.altitudes = [], []

    def add(self, places, altitudes, kept=slice(None)):
        self.places.append(places[kept])
        self.altitudes.append(altitudes[kept])

    def __len__(self):
        return sum(map(len, self.places))

    def together(self):
        return np.vstack(self.places), np.concatenate(self.altitudes)


def gather_points(relief, route, footprints, streams, mountains):
    """(n, 3) points of the terrain, without doubles, and the number of those imposed by the roads."""
    points = PointList()
    points.add(*_open_ground(relief, route, footprints, mountains))
    _add_ramparts(points, route)
    on_grid = len(points)
    _add_tunnels(points, route)
    _add_route_edges(points, route, footprints)
    _add_street_edges(points, route, footprints)
    _under_town_streets(points, route, footprints)
    for places, altitudes in under_bridges.ends_on_route(relief, route):
        points.add(places, altitudes)
    for places, altitudes in under_bridges.under_streets(relief, route, footprints):
        points.add(places, altitudes)
    under_car_parks = route.car_parks.inner_points()  # there, the terrain stays hidden
    points.add(under_car_parks, route.street_height(*under_car_parks.T) - 0.5)
    along_roads = len(points) - on_grid
    _add_water_edges(points, relief, route, footprints)
    _add_streams(points, relief, footprints, streams)
    places, altitudes = points.together()
    altitudes = under_bridges.below_the_route(route, places, altitudes)
    of_dam = route.dam.relief_points(footprints.water)
    outside = ~shapely.contains_xy(route.dam.zone, *places.T)
    places = np.vstack([places[outside], of_dam])
    altitudes = np.r_[altitudes[outside], route.ground(*of_dam.T)]
    _, unique = np.unique(np.round(places, 2), axis=0, return_index=True)
    return np.c_[places, altitudes][unique], along_roads


def _open_ground(relief, route, footprints, mountains):
    """Points of the grids that hinder nothing, and their altitudes."""
    places = np.unique(np.vstack([_grid_points(g, relief, route, mountains) for g in GRIDS]), axis=0)
    altitudes = route.ground(*places.T)
    kept, distance = footprints.leave_free(places, altitudes)
    kept &= ~footprints.around(footprints.street_decks, places)  # see under_bridges.py
    near = np.flatnonzero(distance < 40)
    kept[near[route.tunnel_relief.around_portals(places[near])]] = False
    if route.ramparts:
        kept &= route.ramparts.ground.distance(places, BESIDE_WALL) > BESIDE_WALL
    return places, altitudes, kept


def _add_ramparts(points, route):
    """The ground steps down inside the thickness of the walls."""
    if route.ramparts:
        for places, altitudes in route.ramparts.terrain_lines(route.ground):
            points.add(places, altitudes)


def _grid_points(grid, relief, route, mountains):
    line = np.arange(0, TILE + 1, grid.step)
    x, y = (a.ravel() for a in np.meshgrid(line, line))
    tiles = [
        (i, j)
        for (i, j), distance in relief.distance_to_route.items()
        if distance < grid.to_route and (not grid.mountains_only or mountains.covers((i, j)))
    ]
    if not tiles:
        return np.zeros((0, 2))
    places = np.unique(np.vstack([np.c_[x + i * TILE, y + j * TILE] for i, j in tiles]), axis=0)
    distance = nearest(route.axis_tree, places)[0]
    places = places[(distance >= grid.from_route) & (distance < grid.to_route)]
    if not grid.bump:
        return places
    ranks = (places / grid.step).round().astype(int)
    places = places[(ranks % 2 != 0).any(1)]  # the others belong to the coarser grid
    x, y = places.T
    around = sum(route.ground(x + a * grid.step, y + b * grid.step) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))
    return places[np.abs(route.ground(x, y) - around / 4) > grid.bump]


def _add_tunnels(points, route):
    """Around the portals and along the vaults, unless a street passes there."""
    streets, imposed = route.street_height, route.tunnel_relief.points()
    distance, k = nearest(streets.street_tree, imposed)
    imposed = imposed[distance > streets.street_half_width[k] + 3.0]
    points.add(imposed, route.ground(*imposed.T))


def _add_route_edges(points, route, footprints):
    """The exact edge of the route, and a shoulder 2 m further."""
    for side in (-1, 1):
        for spread, overlap in ((0.0, 0.12), (2.0, 0.5)):
            places = route.axis + route.left * (side * (route.half_width + spread))[:, None]
            distance, k = nearest(route.axis_tree, places)
            kept = route.at_grade & (distance > route.half_width[k] + spread - overlap)
            # under the asphalt that joins the two carriageways of a bridge, the ground stays hidden
            altitudes = route.altitude - np.where(footprints.around(footprints.between_carriageways, places), 0.1, 0)
            if spread:
                # at the water's edge, the bank goes straight down from the road
                kept &= ~footprints.around(footprints.around_paved, places) & ~footprints.around(
                    footprints.shore, places
                )
                ground = np.clip(route.ground(*places.T), altitudes - 0.9, altitudes + 0.9)
                altitudes = ground * 0.5 + (altitudes - 0.06) * 0.5
            points.add(places, altitudes, kept)


def _under_town_streets(points, route, footprints):
    """Keep long terrain triangles from spanning a street between two banks of different heights."""
    sections = []
    for street in route.streets:
        if street.municipality != TOWN or street.level:
            continue
        across = street.half_width * np.array([-0.68, 0, 0.68])
        rows = street.points[:, None, :2] + street.left[:, None] * across[None, :, None]
        sections.extend((rows, (rows[1:] + rows[:-1]) / 2))
    if sections:
        places = np.vstack(sections).reshape(-1, 2)
        places = places[footprints.around(footprints.paved, places)]
        points.add(places, route.street_height(*places.T) - 0.4)


def _add_street_edges(points, route, footprints):
    """Streets, pavements, islands: the relief passes just underneath and meets their edge."""
    for spread, spacing, margin in ((0.0, 4.0, 0.25), (-1.1, 7.0, 0.25), (1.8, 7.0, 1.2)):
        places = outline_points(footprints.paved, spread, spacing)
        places = places[footprints.off_the_route(places, margin)]
        if spread > 0:
            taken = footprints.around(footprints.paved, places) | footprints.around(footprints.shore, places)
            taken |= footprints.around(footprints.around_decks, places)
            if route.ramparts:
                taken |= _beyond_ramparts(places, route)
            places = places[~taken]
        road = route.street_height(*places.T)
        if spread > 0:
            points.add(places, np.clip(route.ground(*places.T), road - 0.8, road + 0.05))
        else:
            # at the end of a bridge, the deck may be a little lower than the paving
            on_deck = footprints.around(footprints.street_decks, places)
            on_deck |= footprints.around(footprints.route_decks, places)
            under_edge = np.where(on_deck, 0.2, 0.06)
            points.add(places, road - (under_edge if spread == 0 else 0.4))


def _beyond_ramparts(places, route):
    """Places separated by a wall from the street that they border, or too close to that wall."""
    ramparts = route.ramparts
    beyond = np.zeros(len(places), bool)
    near = np.flatnonzero(ramparts.near(places))
    street = route.street_height.street_tree
    beyond[near] = ramparts.apart(places[near], street.data[nearest(street, places[near])[1]])
    return beyond | (ramparts.ground.distance(places, BESIDE_WALL) < BESIDE_WALL)


def _add_water_edges(points, relief, route, footprints):
    """Rivers and lakes: the edge of the water, a line under it and a line on the bank."""
    for spread, spacing in ((0.0, 5.0), (-1.5, 8.0), (2.2, 8.0)):
        places = outline_points(footprints.water, spread, spacing)
        places = places[footprints.off_the_route(places, 1.5) & ~footprints.around(footprints.around_paved, places)]
        level = relief(*places.T, "water")
        known = np.isfinite(level)
        places, level = places[known], level[known]
        if spread > 0:
            points.add(places, np.maximum(route.ground(*places.T), level + 0.22))
        else:
            points.add(places, level + (0.06 if spread == 0 else -0.55))


def _add_streams(points, relief, footprints, streams):
    """Streams: bed, edges of the water, banks."""
    for stream in streams:
        width, level = stream.half_width, stream.altitude
        for offset, height in (
            (0 * width, -0.35),
            (width, -0.02),
            (-width, -0.02),
            (width + 0.6, 0.16),
            (-width - 0.6, 0.16),
            (width + 2.1, None),
            (-width - 2.1, None),
        ):
            places = stream.points + stream.left * offset[:, None]
            measured = height is None
            altitudes = np.clip(relief(*places.T), level + 0.22, level + 1.6) if measured else level + height
            free = (
                footprints.off_the_route(places, 2.2)
                & ~footprints.around(footprints.around_paved, places)
                & ~footprints.around(footprints.bank, places)
            )
            points.add(places, altitudes, free)
