"""Outlines of the car parks: those of OpenStreetMap, or drawn by hand, joined to the roads.

The gap between a car park and the road is filled, or crossed by an access.
"""

import json

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download import corridor
from workshop.road.car_parks.banks import find_banks, flat_parts
from workshop.road.car_parks.model import CarPark
from workshop.shapes.polygons import cut_into_squares, largest, polygons_of
from workshop.shapes.polylines import runs

WITHOUT = {"underground", "multi-storey", "rooftop", "garage_boxes", "sheds", "carports"}  # kinds that are not drawn
NOTHING = shapely.MultiPolygon()
SMALLEST = 22.0  # m²
FARTHEST = 250.0  # from the route (m)
NEXT_TO_ROAD = 4.6  # closer than this, the car park goes up to the asphalt (m)
SET_BACK = 2.0  # from this distance to the road, one comes in through a passage (m)
WITH_ACCESS = 15.0  # closer than this, an access is drawn (m)


def read_mapped_car_parks(to_lambert93):
    """{identifier: (outline, tags)} of the open-air car parks of OpenStreetMap."""
    found = {}
    for file in corridor.files_of("surroundings"):
        for element in json.loads(file.read_text(encoding="utf-8"))["elements"]:
            tags = element.get("tags", {})
            if (
                element["type"] == "way"
                and tags.get("amenity") == "parking"
                and element["id"] not in found
                and len(element.get("geometry", [])) > 3
                and tags.get("parking") not in WITHOUT
                and "building" not in tags
            ):
                outline = shapely.Polygon(to_lambert93(element["geometry"])).buffer(0)
                if corridor.in_window(shapely.get_coordinates(outline)).any():
                    found[element["id"]] = outline, tags
    return found


class _Pieces:
    """A large surface, cut up to read quickly what is around a place."""

    def __init__(self, surface):
        self.pieces = np.array(cut_into_squares(surface), object)
        self.tree = shapely.STRtree(self.pieces)

    def within(self, frame):
        return shapely.union_all(shapely.intersection(self.pieces[self.tree.query(frame, "intersects")], frame))


class _Obstacles:
    """What a car park cannot cover."""

    def __init__(self, *surfaces):
        self.surfaces = surfaces

    def cut(self, outline):
        for surface in self.surfaces:
            outline = outline.difference(surface)
        return outline


def _opened(outline, margin):
    """Without what is narrower than twice the margin."""
    return outline.buffer(-margin, join_style="mitre").buffer(margin, join_style="mitre")


def _reach_road(outline, roads, obstacles):
    """Fills the gap between the car park and the road next to it."""
    joined = shapely.union_all([outline, roads.intersection(outline.buffer(9))])
    joined = joined.buffer(2.4, quad_segs=3).buffer(-2.4, quad_segs=3)
    return obstacles.cut(shapely.union_all([outline, joined.intersection(outline.buffer(5.5))]))


def _with_access(outline, roads, obstacles, houses, banks, ground):
    """A car park set back from the road: a 6 m access, where it is short and not steep, and crosses no bank."""
    starts = shapely.get_coordinates(shapely.segmentize(largest(polygons_of(outline)).exterior, 3.0))
    lines = shapely.shortest_line(shapely.points(starts), roads)
    ends = shapely.get_coordinates(lines).reshape(-1, 2, 2)[:, 1]
    length = np.hypot(*(ends - starts).T)
    climb = np.abs(ground(ends) - ground(starts))
    cost = length + 60 * np.maximum(climb / np.maximum(length, 0.1) - 0.1, 0)
    cost[shapely.intersects(lines, banks.buffer(-0.3))] = np.inf
    best = cost.argmin()
    start, end = starts[best], ends[best]
    direction = (end - start) / max(length[best], 0.1)
    axis = shapely.LineString([start - direction * 2.5, end + direction * 1.0])
    if np.isinf(cost[best]) or climb[best] / max(length[best], 0.1) >= 0.2 or houses.intersects(axis):
        return outline
    access = axis.buffer(3.0, cap_style="flat")
    corners = shapely.union_all([outline, access, roads.intersection(access.buffer(6))])
    corners = corners.buffer(3, quad_segs=3).buffer(-3, quad_segs=3).intersection(access.buffer(3.5))
    return obstacles.cut(shapely.union_all([outline, access, corners]))


def _without_ground(route):
    """Surroundings of what is not at ground level: tunnels, bridges and dam."""
    axis = route.axis
    return shapely.union_all(
        [shapely.LineString(axis[max(t.start - 3, 0) : t.end + 3]).buffer(12) for t in route.tunnels]
        + [shapely.LineString(axis[max(i - 2, 0) : j + 2]).buffer(11) for i, j in runs(route.on_bridge)]
        + [route.dam.concrete.buffer(35)]
        + [
            shapely.LineString(street.points[:, :2]).buffer(street.half_width + 2)
            for street in route.streets
            if street.level
        ]
    )


class OutlineFinder:
    """Finds the outlines one after the other: each one gives way to those already found."""

    def __init__(self, route, main_road, streets, buildings, ground):
        """main_road, streets: their surfaces; ground(points): altitude of the relief along the route."""
        self.route = route
        self.ground = ground
        self.roads = _Pieces(shapely.union_all([main_road, streets]))
        self.main_road = _Pieces(main_road)
        self.buildings = np.array(buildings, object)
        self.buildings_tree = shapely.STRtree(buildings)
        self.houses = cKDTree(np.array([building.centroid.coords[0] for building in buildings]))
        self.closed = _without_ground(route)
        self.axis = route.plan(every=2)
        shapely.prepare(self.closed)
        shapely.prepare(self.axis)
        self.taken = []
        self.processed = set()  # identifiers of the car parks of OpenStreetMap that have been drawn or replaced

    def _buildings_near(self, zone):
        return self.buildings[self.buildings_tree.query(zone, "intersects")]

    def surveyed(self, rank, ground):
        """Car parks of a ground drawn by hand, whose outline is kept as it is."""
        frame = ground.outline.envelope.buffer(25)
        roads = self.roads.within(frame)
        outline = ground.outline.difference(roads).difference(shapely.union_all(self._buildings_near(frame)))
        if self.taken:
            outline = outline.difference(shapely.union_all(self.taken))
        found = []
        for polygon in polygons_of(_opened(outline, 0.15)):
            if polygon.area < 6:
                continue
            nearest = self.route.axis_tree.query(np.array(polygon.representative_point().coords[0]))[1]
            found.append(
                CarPark(
                    identifier=-1 - rank,
                    outline=polygon,
                    tags={},
                    roads=roads,
                    touches_road=shapely.distance(polygon, roads) < 0.3,
                    roadside=True,
                    built_up=True,
                    slow=True,
                    rank=int(nearest),
                    road_altitude=float(self.route.altitude[nearest]),
                    surveyed=ground,
                )
            )
            self.taken.append(polygon)
        return found

    def _too_far(self, outline):
        """Far from the route, or where there is no ground to park on."""
        if shapely.distance(self.axis, outline) > FARTHEST:
            return True
        return self.closed.intersects(outline) and shapely.intersection(self.closed, outline).area > 0.25 * outline.area

    def _join_roads(self, mapped, roads, frame, zone, banks=NOTHING):
        """The outline of the map, cut by what surrounds it, then joined to the roads: its polygons."""
        houses = shapely.union_all([b.buffer(0.7, join_style="mitre") for b in self._buildings_near(zone)])
        neighbours = shapely.union_all([q for q in self.taken if q.intersects(frame)])
        obstacles = _Obstacles(roads, houses, shapely.intersection(self.closed, frame), neighbours, *polygons_of(banks))
        outline = obstacles.cut(mapped)
        if outline.is_empty:
            return []
        gap = 99.0 if roads.is_empty else shapely.distance(outline, roads)
        joined = _reach_road(outline, roads, obstacles) if gap < NEXT_TO_ROAD else outline
        parted = banks and shapely.distance(largest(polygons_of(_opened(joined, 0.7))) or outline, roads) > 0.3
        if gap < WITH_ACCESS and (gap >= NEXT_TO_ROAD or parted):
            joined = _with_access(outline, roads, obstacles, houses, banks, self.ground)
        return [q for q in polygons_of(_opened(joined, 0.7).simplify(0.12)) if q.area > 20]

    def between_banks(self, car_park):
        """The flat parts of a car park, joined to the roads where no bank parts them: [(polygon, way in or None)]."""
        zone = car_park.outline.buffer(20)
        frame = zone.envelope.buffer(5)
        banks, found = find_banks(frame.bounds, self.ground), []
        if not banks.intersects(car_park.outline):
            return [(car_park.outline, None)]
        self.taken = [q for q in self.taken if not q.covers(car_park.outline)]
        for part in flat_parts(car_park.outline, banks):
            joined = largest(self._join_roads(part, car_park.roads, frame, zone, banks))
            if joined:
                set_back = shapely.distance(part, car_park.roads) > SET_BACK
                found.append((joined, joined.difference(part.buffer(0.3)) if set_back else None))
                self.taken.append(joined.buffer(0.3))
        return found

    def mapped(self, identifier, mapped, tags, surveyed):
        """Car parks of an outline of OpenStreetMap. surveyed: surface of the grounds drawn by hand, that replace it."""
        if mapped.is_empty or mapped.area < SMALLEST:
            return []
        if mapped.intersection(surveyed).area > 0.3 * mapped.area:
            self.processed.add(identifier)
            return []
        if self._too_far(mapped):
            return []
        route = self.route
        centre = np.array(mapped.representative_point().coords[0])
        nearest = route.axis_tree.query(centre)[1]
        zone = mapped.buffer(20)
        frame = zone.envelope.buffer(5)
        roads, main_road = self.roads.within(frame), self.main_road.within(frame)
        polygons = self._join_roads(mapped, roads, frame, zone)
        if not polygons:
            return []
        self.taken += [polygon.buffer(0.3) for polygon in polygons]
        self.processed.add(identifier)
        built_up = len(self.houses.query_ball_point(centre, 70)) >= 3
        return [
            CarPark(
                identifier=identifier,
                outline=polygon,
                tags=tags,
                roads=roads,
                touches_road=not roads.is_empty and shapely.distance(polygon, roads) < 0.3,
                roadside=not main_road.is_empty and shapely.distance(polygon, main_road) < 0.3,
                built_up=built_up,
                slow=bool(route.speed[nearest] <= 50),
                rank=int(nearest),
                road_altitude=float(route.altitude[nearest]),
            )
            for polygon in polygons
        ]
