"""The route seen from above, and the tiles that border it: what all the other downloads are arranged around.

Everything is in Lambert-93 (metres, x towards the east, y towards the north). A tile (i, j) covers the square of TILE
metres whose south-west corner is (i, j) * TILE.

The route is made of legs, added one after the other. Each has its own files in data/, named after it: adding a leg
downloads nothing again for the others, and does not change them.
"""

import json
from dataclasses import dataclass
from functools import cache
from typing import NamedTuple

import numpy as np
from pyproj import Transformer
from scipy.spatial import cKDTree

from workshop.download import client
from workshop.download.files import whole_file
from workshop.paths import DATA

START = (5.7245, 45.1885)  # of the route, in the centre of Grenoble (longitude, latitude)
ROUTER = "https://router.project-osrm.org/route/v1/driving/"
AXIS_STEP = 10.0  # between two points of the axis (m)
TILE = 512  # side of a near tile (m)
NEAR = 700  # half width of the detailed relief along the road (m)
LAUTARET = 7500  # rank of the point of the axis after La Grave, where the climb to the col du Lautaret begins


class Area(NamedTuple):
    """A rectangle in Lambert-93 (m)."""

    west: float
    south: float
    east: float
    north: float

    def rounded(self):
        return Area(*(int(round(value)) for value in self))


class Leg(NamedTuple):
    name: str
    end: tuple  # (longitude, latitude)
    in_sight: Area  # what can be seen from it, made of whole squares of the distant relief


LEGS = (
    Leg("monetier", (6.5241, 44.9689), Area(893000, 6421000, 981000, 6469000)),  # on the way out of Le Monêtier
    Leg("briancon", (6.64654, 44.90203), Area(965000, 6413000, 1005000, 6469000)),  # just after the Champ de Mars
)
SQUARE = 8000  # side of the squares of the distant relief (m)


class Region(NamedTuple):
    """The smallest rectangle that holds everything in sight, cut into squares."""

    west: int
    south: int
    east: int
    north: int
    step: int

    def squares(self):
        """South-west corners."""
        columns, rows = range(self.west, self.east, self.step), range(self.south, self.north, self.step)
        return [(x, y) for x in columns for y in rows]


def _region():
    west, south, east, north = zip(*(leg.in_sight for leg in LEGS), strict=True)
    return Region(min(west), min(south), max(east), max(north), SQUARE)


REGION = _region()


def squares_in_sight():
    """Those of the region that are worth drawing."""
    return [
        (x, y)
        for x, y in REGION.squares()
        if any(a.west <= x < a.east and a.south <= y < a.north for a in (leg.in_sight for leg in LEGS))
    ]


# ---------------------------------------------------------------- files of a leg
def file_of(kind, leg, piece=None):
    """File of data/ for one kind of data, whole or piece by piece."""
    return DATA / (f"{kind}_{leg.name}.json" if piece is None else f"{kind}_{leg.name}_{piece:02d}.json")


def files_of(kind):
    """Those of all the legs, in the order of the route. Neighbouring files overlap."""
    return [
        file
        for leg in LEGS
        for file in (file_of(kind, leg), *sorted(DATA.glob(f"{kind}_{leg.name}_*.json")))
        if file.exists()
    ]


@cache
def _projection(source, target):
    return Transformer.from_crs(source, target, always_xy=True)


def to_lambert93(longitudes, latitudes):
    return np.c_[_projection(4326, 2154).transform(longitudes, latitudes)]


def to_degrees(x, y):
    """Longitudes and latitudes of points in Lambert-93."""
    return _projection(2154, 4326).transform(x, y)


def distances_along(line):
    """Distance from the start of a line to each of its points."""
    return np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]


def points_at(distances, line):
    """The points of a line at these distances from its start."""
    known = distances_along(line)
    return np.c_[np.interp(distances, known, line[:, 0]), np.interp(distances, known, line[:, 1])]


@dataclass(frozen=True)
class Itinerary:
    degrees: np.ndarray  # longitude and latitude of each point
    plan: np.ndarray  # the same points in Lambert-93
    distances: np.ndarray  # from the start, measured on the map (m)
    announced_length: float  # as given by OSRM (m)

    @property
    def length(self):
        return self.distances[-1]

    def degrees_at(self, distances):
        """Longitudes and latitudes at these distances from the start."""
        return [np.interp(distances, self.distances, self.degrees[:, k]) for k in (0, 1)]


def _computed(leg):
    """The road from the end of the previous leg to that of this one, computed by OSRM."""
    file = file_of("itinerary", leg)
    if not file.exists():
        rank = LEGS.index(leg)
        start = LEGS[rank - 1].end if rank else START
        ends = ";".join(f"{longitude},{latitude}" for longitude, latitude in (start, leg.end))
        options = dict(overview="full", geometries="geojson", steps="true", annotations="nodes")
        with whole_file(file) as out:
            out.write(client.get(ROUTER + ends, options).content)
    return json.loads(file.read_text())["routes"][0]


def itinerary(legs=LEGS):
    """The whole route, or that of some legs that follow one another."""
    routes = [_computed(leg) for leg in legs]
    lines = [np.array(route["geometry"]["coordinates"]) for route in routes]
    degrees = np.vstack([lines[0], *(line[1:] for line in lines[1:])])  # each leg starts where the previous one ends
    plan = to_lambert93(degrees[:, 0], degrees[:, 1])
    return Itinerary(degrees, plan, distances_along(plan), sum(route["distance"] for route in routes))


def axis(legs=LEGS):
    """A point every AXIS_STEP metres along the route."""
    route = itinerary(legs)
    return points_at(np.arange(0, route.length, AXIS_STEP), route.plan)


def tiles():
    """Tiles that touch the band around the road; value: their smallest distance to the road."""
    line = axis()
    tree = cKDTree(line)
    first_column, first_row = np.floor((line.min(0) - NEAR) / TILE).astype(int)
    last_column, last_row = np.ceil((line.max(0) + NEAR) / TILE).astype(int)
    side = np.linspace(0, TILE, 17)
    x, y = (grid.ravel() for grid in np.meshgrid(side, side))
    found = {}
    for i in range(first_column, last_column):
        for j in range(first_row, last_row):
            distance = tree.query(np.c_[x + i * TILE, y + j * TILE])[0].min()
            if distance < NEAR:
                found[(i, j)] = float(distance)
    return found
