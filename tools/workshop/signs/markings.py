"""Lines painted on the road: edges, lanes, stop lines, zebra crossings. The shader draws the dashes and their gaps."""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.road.street_photos import painted
from workshop.shapes.polylines import distances_along, runs, tangents, to_the_left
from workshop.signs.site import widened

LANE_WIDTH = 3.6  # m
FROM_KERB = 0.4  # from the middle of the line along the edge of the road (m)
MARGIN = 0.05  # of the painted surface around the line, for soft edges (m)


class LineStyle(NamedTuple):
    half_width: float  # m
    dash: float = 0.0  # m
    period: float = 0.0  # 0: solid line (m)


LANE = LineStyle(0.06, 3.0, 13.0)
SOON_SOLID = LineStyle(0.06, 3.0, 4.33)  # warns that the centre line is about to become solid
SOLID_CENTRE = LineStyle(0.06)
DASHED_EDGE = LineStyle(0.08, 3.0, 6.5)
SOLID_EDGE = LineStyle(0.08)
STOP = LineStyle(0.25)
GIVE_WAY = LineStyle(0.25, 0.5, 1.0)
TRAFFIC_LIGHT = LineStyle(0.075, 0.5, 1.0)
ZEBRA = LineStyle(0.25)
PARKING_BAY = LineStyle(0.05)


class RoadPaint:
    def __init__(self, tile_facets, tile):
        self.tile_facets = tile_facets
        self.tile = tile

    def line(self, points, altitude, style, start=0.0):
        """Paints a line along these points. altitude: one, or one per point; start: distance where the dashes begin."""
        points = np.asarray(points, float)
        altitude = np.broadcast_to(altitude, len(points))
        half = style.half_width + MARGIN
        away = to_the_left(tangents(points)) * half
        along = start + distances_along(points)
        left, right = np.c_[points + away, altitude], np.c_[points - away, altitude]
        middle = np.floor((points[:-1] + points[1:]) / 2 / self.tile).astype(int)
        for cell in np.unique(middle, axis=0):
            facets = self.tile_facets.get(tuple(cell))
            if facets is None:
                continue
            i = np.flatnonzero((middle == cell).all(1))
            base = np.floor(along[i].min() / style.period) * style.period if style.period else 0.0
            v0, v1 = along[i] - base, along[i + 1] - base
            u = np.full(len(i), half)
            facets["road_marking"].quads(
                "paint",
                right[i],
                right[i + 1],
                left[i + 1],
                left[i],
                np.stack([np.c_[-u, v0], np.c_[-u, v1], np.c_[u, v1], np.c_[u, v0]], 1),
                (style.half_width / 0.5, style.dash / 20, style.period / 20),
            )

    def shape(self, corners, altitude):
        """Paints a convex shape. corners: counterclockwise; altitude: of each."""
        facets = self.tile_facets.get(tuple(np.floor(np.mean(corners, axis=0) / self.tile).astype(int)))
        if facets is not None:
            faces = [(0, n, n + 1) for n in range(1, len(corners) - 1)]
            facets["road_marking"].triangles("paint", np.c_[corners, altitude], faces, None, (1.0, 0.0, 0.0))


# ---------------------------------------------------------------- the route
class _RouteLines:
    """Lines along the route, at some distance to the left of its axis."""

    def __init__(self, paint, route):
        self.paint = paint
        self.route = route
        self.along = np.arange(len(route.axis)) * route.step

    def draw(self, offset, where, style, meet=None):
        """offset: one, or one per point of the axis; where: mask of the points where the line is painted."""
        route = self.route
        offset = np.broadcast_to(offset, len(route.axis))
        # Two styles on a continuous line share an endpoint. Stay on this stretch and
        # never extend beyond the painted area (for example into a street mouth).
        for stretch in route.stretches():
            for a, b in runs(where[stretch]):
                i, j = stretch.start + a, stretch.start + b
                if meet is not None:
                    if i > stretch.start and meet[i - 1]:
                        i -= 1
                    if j < stretch.stop and meet[j]:
                        j += 1
                if j - i <= 2:
                    continue
                points = route.axis[i:j] + route.left[i:j] * offset[i:j, None]
                self.paint.line(points, route.altitude[i:j], style, self.along[i])


def paint_route(paint, traits):
    """Edges, centre line and lanes of the route."""
    route, two_way, lines_there = traits.route, traits.two_way, painted(traits.route)
    lines = _RouteLines(paint, route)
    roundabout, full_width = route.in_roundabout, route.full_width
    for side in (-1, 1):
        edge = (
            ~traits.street_beside[side]
            & ~widened(roundabout, 3)
            & ~route.built_up
            & (route.half_median == 0)
            & lines_there
        )
        open_road = two_way & traits.rural
        offset = side * np.where(route.kerbs, route.half_width - FROM_KERB, full_width / 2 + 0.06)
        lines.draw(offset, edge & open_road, DASHED_EDGE)
        lines.draw(offset, edge & ~open_road, SOLID_EDGE, edge & open_road)
    junction = widened(traits.street_beside[1] | traits.street_beside[-1], 5)
    no_overtaking = widened(traits.radius < 130, 9) & ~junction
    ordinary = ~roundabout & ~widened(roundabout, 5) & (route.half_median == 0) & lines_there
    two_lanes = two_way & (route.lanes == 2) & ordinary
    three_lanes = two_way & (route.lanes == 3) & ordinary
    solid = no_overtaking | widened(roundabout, 27)
    soon_solid = widened(no_overtaking, 27)
    lines.draw(0.0, two_lanes & solid, SOLID_CENTRE, two_lanes & ~solid)
    lines.draw(0.0, two_lanes & ~solid & soon_solid, SOON_SOLID, two_lanes & ~solid & ~soon_solid)
    lines.draw(0.0, two_lanes & ~solid & ~soon_solid, LANE)
    # three lanes: two for those who climb
    slope = np.convolve(np.gradient(route.altitude), np.ones(61) / 61, "same")
    climbing = np.where(slope >= 0, 1, -1)
    lines.draw(climbing * full_width / 6, three_lanes, SOLID_CENTRE)
    lines.draw(-climbing * full_width / 6, three_lanes, LANE)
    for lanes in (2, 3):
        for rank in range(1, lanes):
            where = route.one_way & (route.lanes == lanes) & ordinary
            lines.draw(full_width * (rank / lanes - 0.5), where, LANE)


# ---------------------------------------------------------------- streets and car parks
def paint_streets(paint, street_ends, street_height):
    """Lanes and edges of the streets, between their junctions."""
    for start, end in street_ends:
        street = start.street
        points = street.points[:, :2]
        along = distances_along(points)
        kept = (along >= start.setback + 1) & (along <= along[-1] - end.setback - 1)
        if kept.sum() < 3 or street.roundabout or street.private:
            continue
        altitude = street.altitude if street.level else street_height(points, street.altitude)
        points, left, altitude = points[kept], street.left[kept], altitude[kept]
        if not street.one_way and street.full_width >= 5 and street.importance <= 4:
            paint.line(points, altitude, LANE)
        if street.one_way and street.full_width >= 6.5:
            lanes = max(2, round(street.full_width / LANE_WIDTH))
            for rank in range(1, lanes):
                paint.line(points + left * street.full_width * (rank / lanes - 0.5), altitude, LANE)
        if street.importance <= 3 or street.nature in ("Bretelle", "Type autoroutier", "Route à 2 chaussées"):
            for side in (-1, 1):
                edge = points + left * side * (street.full_width / 2 + 0.02)
                paint.line(edge, altitude if street.level else street_height(edge, altitude), SOLID_EDGE)


def paint_parking_bays(paint, car_parks):
    for car_park in car_parks.car_parks:
        sheet = car_park.outline.buffer(-0.02)
        for a, b in car_park.stripes:
            points = np.linspace(a, b, max(2, int(np.hypot(*(b - a)) / 1.7) + 1))
            # a line may go a little beyond the sheet: there, it stays at the height of its edge
            nearest = shapely.get_coordinates(shapely.shortest_line(sheet, shapely.points(points)))[::2]
            altitude = car_parks.surface_altitude(nearest, car_park.level(nearest))
            paint.line(points, altitude, PARKING_BAY)
