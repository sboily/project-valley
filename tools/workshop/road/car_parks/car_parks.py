"""Car parks and lay-bys around the route: outlines, altitude, bays, markings, kerbs, parked cars, picnic tables.

Outline, surface and orientation of the bays come from OpenStreetMap; when the surface is not given, it is deduced from
the colour of the aerial photo. The number and the exact place of the parked cars are made up.
"""

import copy
from dataclasses import replace

import numpy as np
import shapely

from workshop.road.car_parks.banks import steep_area
from workshop.road.car_parks.bays import arrange_all
from workshop.road.car_parks.ground import GroundPhotos, find_surface, level
from workshop.road.car_parks.model import PICNIC_TABLE
from workshop.road.car_parks.objects import MOST_TABLES, ObjectTiles, line_with_blocks, places_of_tables
from workshop.road.car_parks.outlines import OutlineFinder, read_mapped_car_parks
from workshop.shapes.polygons import (
    SurfaceAltitude,
    grid_of_points,
    outline_points,
    polygons_of,
    triangulate,
)
from workshop.shapes.transitions import soft_step

REACH = 28.0  # beyond the edge of a car park, its altitude no longer counts (m)
TOUCHING = 1.0  # a road is joined to the car park when its edge is closer than this (m)
SAME_LEVEL = 1.2  # a road that differs more than this from a car park, without touching it, is above or below it (m)
WITHOUT_ACCESS = 120.0  # part of a car park, cut from its road by a bank, that is large enough to stay (m²)
MOST_STEEP = 8.0  # surface of a car park that may be steeper than the others are (m²)
STEEP_SHARE = 0.25  # the same, where no flat part would be left of it (share of its surface)
FAR = 99.0  # stands for "no road nearby" (m)
WITHOUT_EDGE = 9.0  # distance to the edge written in the texture when it is further, or when there is none (m)


class RoadsApart:
    """The points of a road that are apart from a car park, pair by pair."""

    def __init__(self, points, car_parks, apart, count):
        self.count = count
        self.pairs = np.sort((points * count + car_parks)[apart])

    def __call__(self, points, car_parks):
        """For each point of the road and each rank of car park, -1 being none of them."""
        pairs = points * self.count + car_parks
        if not len(self.pairs):
            return np.zeros(pairs.shape, bool)
        found = self.pairs[np.minimum(np.searchsorted(self.pairs, pairs), len(self.pairs) - 1)]
        return (found == pairs) & (car_parks >= 0)


class CarParks:
    def __init__(self, textures, route, to_lambert93, tile):
        """textures: folder; to_lambert93: of the points of OpenStreetMap; tile: side of the tiles (m)."""
        self.route = route
        self.to_lambert93 = to_lambert93
        self.tile = tile
        self.photos = GroundPhotos(textures, tile)
        self.surveyed = []  # [SurveyedGround], to be given before find_outlines
        self.car_parks = []
        self.outline = shapely.MultiPolygon()  # of all the car parks
        self.processed = set()  # those of OpenStreetMap that have been drawn or replaced
        self.blocks = np.zeros((0, 3))  # stone blocks: x, y, size
        self.objects = ObjectTiles(tile)
        self.surface_altitude = None  # see draw

    # ------------------------------------------------------------ outlines
    def find_outlines(self, main_road, streets, buildings):
        """Footprint of all the car parks, once the surfaces of the roads are known."""
        finder = OutlineFinder(self.route, main_road, streets, buildings, self._ground_along_road)
        for rank, ground in enumerate(self.surveyed):
            self.car_parks += finder.surveyed(rank, ground)
        surveyed = shapely.union_all([ground.outline for ground in self.surveyed])
        mapped = read_mapped_car_parks(self.to_lambert93)
        for identifier, (outline, tags) in sorted(mapped.items(), key=lambda item: -item[1][0].area):
            self.car_parks += finder.mapped(identifier, outline, tags, surveyed)
        self.processed = finder.processed
        for car_park in self.car_parks:
            car_park.level = level(car_park.outline, self._ground_along_road)
        self._leave_banks(finder)
        for car_park in self.car_parks:
            find_surface(car_park, self.photos)
        self.outlines_tree = shapely.STRtree([car_park.outline for car_park in self.car_parks])
        self.outline = shapely.union_all([car_park.outline for car_park in self.car_parks])
        return self.outline

    def _leave_banks(self, finder):
        """Cuts the car parks that would be too steep: a bank or a wall crosses them, or parts them from a road."""
        self.outlines_tree = shapely.STRtree([car_park.outline for car_park in self.car_parks])
        altitude = copy.copy(self.route.street_height)
        altitude.add_car_parks(self)
        kept = []
        for car_park in self.car_parks:
            steep = 0.0 if car_park.surveyed else steep_area(car_park.outline, altitude)
            parts = self._flat_parts(car_park, finder) if steep > MOST_STEEP else []
            if not parts and steep < max(MOST_STEEP, STEEP_SHARE * car_park.outline.area):
                parts = [car_park]
            kept += parts
        self.car_parks = kept

    def _flat_parts(self, car_park, finder):
        """One car park per flat part, without those that the bank leaves too small, or steep all the same."""
        found = []
        for part, way_in in finder.between_banks(car_park):
            touches = not car_park.roads.is_empty and shapely.distance(part, car_park.roads) < 0.3
            if car_park.touches_road and not touches and part.area < WITHOUT_ACCESS:
                continue
            at = level(part, self._ground_along_road)
            if steep_area(part, lambda x, y, at=at: at(np.c_[x, y])) <= MOST_STEEP:
                its_own = dict(
                    outline=part, touches_road=touches, roadside=car_park.roadside and touches, way_in=way_in
                )
                found.append(replace(car_park, level=at, **its_own))
        return found

    def _ground_along_road(self, points):
        return self.route.ground_along_road(points[:, 0].copy(), points[:, 1].copy())

    # ------------------------------------------------------------ altitude
    def nearest(self, points):
        """Rank of the car park nearest to each point; -1 beyond their reach."""
        rank = np.full(len(points), -1)
        i, j = self.outlines_tree.query_nearest(shapely.points(points), max_distance=REACH, all_matches=False)
        rank[i] = j
        return rank

    def roads_apart(self, places, altitude, half_width):
        """Which points of a road pass above or below which car parks, without touching them: a bank parts them."""
        i, j = self.outlines_tree.query(shapely.points(places), "dwithin", distance=2 * REACH)
        distance = shapely.distance(self.outlines_tree.geometries[j], shapely.points(places[i]))
        step = np.abs(self._levels(places, i, j) - altitude[i])
        return RoadsApart(i, j, (distance > half_width[i] + TOUCHING) & (step > SAME_LEVEL), len(self.car_parks))

    def height(self, points, roads, others):
        """Altitude around the car parks, without a step where they meet the roads.

        roads: those that are at the level of the car parks; others: all of them, and the distance to those that pass
        above or below.
        """
        if not self.car_parks:
            return others.altitude
        i, j = self.outlines_tree.query(shapely.points(points), "dwithin", distance=REACH)
        if not len(i):
            return others.altitude
        distance = shapely.distance(self.outlines_tree.geometries[j], shapely.points(points[i]))
        count = len(points)
        weight = 1 / (distance + 0.05) ** 2
        total = np.bincount(i, weight, count)
        near = total > 0
        touches_road = np.array([car_park.touches_road for car_park in self.car_parks])[j]
        altitude = np.bincount(i, weight * self._levels(points, i, j), count)[near] / total[near]
        touching = np.bincount(i, weight * touches_road, count)[near] / total[near]
        nearest = np.full(count, 99.0)
        np.minimum.at(nearest, i, distance)
        from_park, from_road = nearest[near], np.clip(roads.distance[near], 0, FAR)
        road = roads.altitude[near]
        share = soft_step(from_road / (4.0 + 4.0 * np.abs(altitude - road) + 3 * from_park)) * touching
        share = share + soft_step(from_road / np.maximum(from_road + from_park, 0.01)) * (1 - touching)
        joined = road + (altitude - road) * share
        from_other = np.maximum(others.distance[near], 0.01)
        result = others.altitude.copy()
        result[near] += (joined - result[near]) * soft_step(1 - from_park / (from_other + from_park))
        return result

    def _levels(self, points, i, j):
        """Altitude of the car park j at the point i, for each pair."""
        altitude = np.empty(len(i))
        order = np.argsort(j, kind="stable")
        bounds = np.searchsorted(j[order], np.arange(len(self.car_parks) + 1))
        for rank in np.unique(j):
            pairs = order[bounds[rank] : bounds[rank + 1]]
            altitude[pairs] = self.car_parks[rank].level(points[i[pairs]])
        return altitude

    # ------------------------------------------------------------ for the terrain
    def points(self):
        """Points and half widths that make the car parks "streets" for the relief, the grass and the trees."""
        points, half_widths = [np.zeros((0, 2))], [np.zeros(0)]
        for car_park in self.car_parks:
            edge = outline_points(car_park.outline, -0.7, 1.0)
            inner = grid_of_points(car_park.outline.bounds, 2.6)
            inner = inner[shapely.contains_xy(car_park.outline.buffer(-2.0), *inner.T)]
            points += [edge, inner]
            half_widths += [np.full(len(edge), 0.75), np.full(len(inner), 1.9)]
        return np.vstack(points), np.concatenate(half_widths)

    def inner_points(self, step=6.0, setback=2.4):
        """Points at least `setback` metres inside, under which the terrain must stay hidden."""
        points = [np.zeros((0, 2))]
        for car_park in self.car_parks:
            inside = car_park.outline.buffer(-setback)
            if not inside.is_empty:
                grid = grid_of_points(inside.bounds, step)
                points.append(grid[shapely.contains_xy(inside, *grid.T)])
        return np.vstack(points)

    # ------------------------------------------------------------ bays and objects
    def arrange(self):
        """Bays, markings and parked cars. Returns the number of bays."""
        arrange_all(self.car_parks)
        return sum(len(car_park.bays) for car_park in self.car_parks)

    def furnish(self, street_height, ground):
        """Places the parked cars, the stone blocks and the picnic tables. Returns the number of tables.

        street_height(x, y), ground(x, y): altitude of the paved surfaces and of the terrain.
        """
        blocks, tables = [], 0
        for car_park in self.car_parks:
            rng = np.random.default_rng((car_park.identifier * 17 + 5) % 2**32)
            area = car_park.outline.area
            if car_park.wild and area > 90:
                blocks += line_with_blocks(car_park, self.outline, street_height, ground, rng)
                if area > 260 and tables < MOST_TABLES:
                    places = places_of_tables(car_park, self.outline, self.route, street_height, ground, rng)
                    for place, heading in places:
                        self.objects.add(PICNIC_TABLE, place, heading, np.ones(3), ground)
                    tables += len(places)
            for car in car_park.cars:
                self.objects.add(car.model, car.place, car.heading, car.colour, street_height)
        self.blocks = np.array(blocks).reshape(-1, 3)
        return tables

    # ------------------------------------------------------------ surfaces
    def kerbs(self, roads):
        """Stone kerbs around the car parks in town, except where one drives in."""
        in_town = [car_park for car_park in self.car_parks if not car_park.wild and car_park.gravel < 0.5]
        if not in_town:
            return shapely.MultiPolygon()
        edges = [
            car_park.outline.buffer(0.2, join_style="mitre", mitre_limit=2).difference(car_park.outline)
            for car_park in in_town
        ]
        around = shapely.union_all([car_park.roads for car_park in self.car_parks if not car_park.roads.is_empty])
        kerbs = shapely.union_all(edges).difference(self.outline).difference(around.buffer(0.45, quad_segs=1))
        surveyed = [car_park.outline.buffer(1.0) for car_park in self.car_parks if car_park.surveyed]
        kerbs = kerbs.difference(shapely.union_all(surveyed).intersection(roads))
        return shapely.MultiPolygon([q for q in polygons_of(kerbs) if q.area > 0.3])

    def draw(self, tile_facets, squares, altitude_of):
        """Sheet of each car park, tile by tile. squares: outline of each tile; altitude_of(points): of the surface.

        Texture: share of gravel (negative: maintained asphalt), distance to the outer edge. Colour: tint of the gravel.
        """
        all_vertices, all_triangles, count = [np.zeros((0, 3))], [np.zeros((0, 3), int)], 0
        for car_park in self.car_parks:
            edge = shapely.LineString(car_park.outline.exterior)
            if not car_park.roads.is_empty:
                edge = edge.difference(car_park.roads.buffer(0.6))
            maintained = car_park.surveyed and not car_park.gravel
            gravel = -0.3 if maintained else car_park.gravel
            for tile in self._tiles_of(car_park.outline):
                if tile not in tile_facets:
                    continue
                pieces = polygons_of(shapely.intersection(car_park.outline, squares[tile]))
                points, triangles = triangulate(shapely.MultiPolygon([q for q in pieces if q.area > 0.02]), 3.0, 3.0)
                if not len(triangles):
                    continue
                to_edge = np.full(len(points), WITHOUT_EDGE)
                if not edge.is_empty:
                    to_edge = np.minimum(shapely.distance(edge, shapely.points(points)), WITHOUT_EDGE)
                vertices = np.c_[points, altitude_of(points)]
                texture = np.c_[np.full(len(points), gravel), to_edge]
                colours = np.tile(car_park.tint, (len(points), 1))
                tile_facets[tile]["parkings"].triangles("parking", vertices, triangles, texture, colours)
                all_vertices.append(vertices)
                all_triangles.append(triangles + count)
                count += len(vertices)
        self.surface_altitude = SurfaceAltitude(np.vstack(all_vertices), np.vstack(all_triangles))

    def _tiles_of(self, outline):
        i0, j0, i1, j1 = (int(limit // self.tile) for limit in outline.bounds)
        return [(i, j) for i in range(i0, i1 + 1) for j in range(j0, j1 + 1)]
