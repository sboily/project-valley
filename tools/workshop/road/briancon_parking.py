"""Parallel parking in Briançon. Add the asphalt before drawing the footways,
then place the vehicles and markings on that same surface.
"""

from dataclasses import dataclass

import numpy as np
import shapely

from workshop.download.briancon import TOWN
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.road.car_parks.bays import COLOURS
from workshop.shapes.polylines import distances_along, tangents, to_the_left

START = np.array([986833.3, 6428531.0])  # Rue Centrale, Place de l'Europe
BAY = 6.0  # m
# North and south ends, and offset to the railway boundary (m). Leave the
# level crossing, the garden gate and the station forecourt open.
WALLS = ((6428235, 6428149, 7.42), (6428131, 6427929, 7.65), (6427923, 6427835, 5.32))


@dataclass
class Row:
    axis: np.ndarray
    left: np.ndarray
    first: float  # from the start of the street
    offset: float  # right of the axis
    cars: tuple

    def point(self, distance, across):
        along = distances_along(self.axis)
        line = self.axis - across * self.left
        return np.array([np.interp(distance, along, column) for column in line.T])

    def strip(self):
        """Asphalt with two short tapers at the ends of the parking lane."""
        near = self.first - 1
        far = self.first + BAY * len(self.cars) + 1
        edge = [self.point(near - 3, 1.0)]
        edge += [self.point(s, self.offset + 1.17) for s in np.linspace(near, far, 22)]
        edge.append(self.point(far + 3, 1.0))
        return shapely.Polygon(edge)

    def furnish(self, route, paving):
        bays = []
        for i, model in enumerate(self.cars):
            start = self.first + i * BAY
            a, b = [self.point(s, self.offset) for s in (start, start + BAY)]
            heights = paving.laid(np.array([a, b]), np.full(2, np.nan))
            if not np.isfinite(heights).all():
                raise ValueError(f"No paving under parking bay at {a}")
            bays.append(
                [
                    [round(x - ORIGIN_EAST, 3), round(z, 3), round(ORIGIN_NORTH - y, 3)]
                    for (x, y), z in zip((a, b), heights, strict=True)
                ]
            )
            if model is not None:
                colour = COLOURS[(i * 3 + 1) % len(COLOURS)]
                route.car_parks.objects.add(model, (a + b) / 2, np.arctan2(*(b - a)[::-1]), colour, route.street_height)
        return bays


def centre(route):
    for s in route.streets:
        if s.municipality == TOWN and s.name == "Rue Centrale" and np.linalg.norm(s.points[0, :2] - START) < 1:
            return Row(s.points[:, :2], s.left, 24.0, 2.95, (1, 4, None, 3, 0, None, 5, 2, 1, None, 4, 0))
    return None


def boundaries(road):
    """Same sample points for the road grade, outside of the pavement and masonry."""
    along = distances_along(road.axis)
    for north, south, offset in WALLS:
        start, end = np.interp([-north, -south], -road.axis[:, 1], along)
        samples = np.linspace(start, end, round((end - start) / 5.0) + 1)
        axis = np.array([road.point(s, 0) for s in samples])
        points = np.array([road.point(s, offset) for s in samples])
        yield axis, points


def footways(central, rows, buildings, paved):
    """Pave Rue Centrale up to the shops and keep the path behind the station bays.
    The normal urban strip measured from the axis ends partway through these footways.
    """
    bands = []
    if central:
        bands.append(shapely.LineString(central.axis).buffer(7.25, cap_style="flat"))
    if rows:
        for axis, points in boundaries(rows[0]):
            bands.append(shapely.Polygon(np.vstack([axis, points[::-1]])))
    band = shapely.union_all(bands)
    built = shapely.union_all([b.buffer(0.03) for b in buildings if b.intersects(band)])
    return band.difference(built).difference(paved)


def station(route):
    """Avenue du Général de Gaulle runs south from the roundabout to the station.
    Use IGN northings for the breaks at Rue Bermond Gonnet, the bus stops and crossings.
    """
    parts = [
        s.points[:, :2]
        for s in route.streets
        if s.municipality == TOWN
        and s.name == "Avenue du Général de Gaulle"
        and not s.roundabout
        and 6427790 < s.points[:, 1].mean() < 6428240
    ]
    if not parts:
        return []
    axis = np.unique(np.vstack(parts), axis=0)
    axis = axis[axis[:, 1].argsort()[::-1]]
    left = to_the_left(tangents(axis))
    distances = distances_along(axis)
    rows = []
    for northing, cars in (
        (6428222, (4, 2, None, 1, 0, 5, None, 3, 1, 0, None)),
        (6428108, (2, None, 4, 0)),
        (6428061, (None, 5, 3, 0, None, 1, 4, None, 0, 2, 3, None, 5, 0, 4, 1, None, 3, 2)),
    ):
        first = np.interp(-northing, -axis[:, 1], distances)
        rows.append(Row(axis, left, first, 4.12, cars))
    return rows
