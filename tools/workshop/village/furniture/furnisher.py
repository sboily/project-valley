"""Places what the table of an area lists: on the terrain along the road first, then on the paved grounds."""

from dataclasses import dataclass, field

import numpy as np
import shapely

from workshop.shapes.polylines import resample
from workshop.village.along_road import SIDES, RoadLine
from workshop.village.drawing.colours import linear
from workshop.village.drawing.mesh import MeshBuilder, Obstacle, Piece
from workshop.village.drawing.outlines import triangulate
from workshop.village.furniture import banners, old_town
from workshop.village.furniture.canopies import new_canopy
from workshop.village.furniture.catalogue import ROADSIDE_OBJECTS, STREET_OBJECTS
from workshop.village.furniture.fences import fence
from workshop.village.furniture.spot import Box, Spot
from workshop.village.table_reader import VILLAGE_FENCES, points

CLEARANCE = 0.45  # no object closer to a street or a wall (m)
SHIFT = 4.5  # an object too close to them may move by this much (m)
KEPT_ANYWAY = ("shrine", "fountain")  # they stand against a wall
PAVEMENT = 0.13  # height of the kerbs (m)
BETWEEN_LANTERNS = 17.0  # in the streets of an old town (m)
CHANNEL_STEP, CHANNEL_PIECE = 1.5, 12  # distance between its points (m), points of each piece


@dataclass
class Station:
    name: str
    pumps: list = field(default_factory=list)  # (x, y, altitude)


class PavedGround:
    """Streets, forecourts and pavements around an area, and their altitude."""

    def __init__(self, route, surfaces, streets):
        self.route, self.surfaces = route, surfaces
        frame = shapely.Point(0, 0) if streets.is_empty else shapely.box(*streets.bounds).buffer(60)
        self.paved = shapely.intersection(surfaces.everything, frame)
        self.pavements = shapely.intersection(surfaces.pavements, frame)
        self.roads = shapely.intersection(shapely.union_all([surfaces.main_road, surfaces.streets]), frame)
        for surface in (self.paved, self.pavements, self.roads):
            shapely.prepare(surface)

    def on_street(self, places):
        """Exactly on the surface laid."""
        return self.surfaces.laid(places, self.route.street_height(*places.T))

    def altitudes(self, places):
        x, y = np.atleast_2d(places).T
        street = self.route.street_height(x, y)
        on_ground = np.where(shapely.contains_xy(self.paved, x, y), street, self.route.ground(x, y))
        return np.where(shapely.contains_xy(self.pavements, x, y), street + PAVEMENT, on_ground)


class Furnisher:
    """near: where this area is, along the road; footprints: of its houses; signs: sheet of the shop signs."""

    def __init__(self, route, surfaces, near, footprints, signs, say=print):
        self.route, self.signs, self.say, self.footprints = route, signs, say, footprints
        self.road = RoadLine(route)
        self.rng = np.random.default_rng(5)
        streets = shapely.intersection(surfaces.streets, near).buffer(0.25)
        houses = shapely.union_all([p for p in footprints if p.distance(self.road.line) < 60]).buffer(0.15)
        self.taken = shapely.union_all([streets, houses])
        self.main_road = shapely.intersection(surfaces.main_road, near)
        self.taken_or_road = shapely.union_all([self.taken, self.main_road])
        self.ground = PavedGround(route, surfaces, streets)
        self.pieces, self.stations = [], []
        self.message_boards = []  # Spots
        self.fence_length = 0.0

    def furnish(self, entries):
        on_terrain = {
            **dict.fromkeys(VILLAGE_FENCES, self._fence_along_road),
            "seat_wall": self._seat_wall,
            "gantry": self._gantry,
            "street_banner": self._street_banner,
            **dict.fromkeys(STREET_OBJECTS, self._street_object),
        }
        on_paved_ground = {
            "line": self._line,
            "edge": self._edge,
            "flat_fill": self._flat_fill,
            "station": self._station,
            "canopy": self._canopy,
            "channel": self._channel,
            "lanterns": self._lanterns,
            **dict.fromkeys(ROADSIDE_OBJECTS, self._roadside_object),
        }
        for place in (on_terrain, on_paved_ground):
            for kind, values in entries:
                if kind in place:
                    place[kind](kind, values)

    def _add(self, centre, mesh):
        self.pieces.append(Piece(centre, mesh.meshes(), mesh.obstacles, np.zeros(2)))

    def _spot(self, centre, heading, base):
        return Spot(MeshBuilder(self.signs), centre, heading, base)

    # ------------------------------------------------ fences
    def _fence(self, kind, posts, altitudes, height):
        """height: of the obstacle, which can be met from both sides."""
        mesh = MeshBuilder(self.signs)
        fence(mesh, posts, altitudes, kind, self.rng)
        for a, b, z in zip(posts[:-1], posts[1:], altitudes[:-1], strict=True):
            mesh.obstacles += [Obstacle(p, q, z - 0.5, z + height) for p, q in ((a, b), (b, a))]
        self._add(posts.mean(0), mesh)

    def _free_parts(self, line, taken, shortest):
        """Parts of a line outside the streets and houses."""
        free = shapely.LineString(line).difference(taken)
        parts = [p for p in getattr(free, "geoms", [free]) if p.geom_type == "LineString" and p.length >= shortest]
        self.fence_length += sum(p.length for p in parts)
        return parts

    def _fence_along_road(self, kind, values):
        side, distance, *ends = values
        ranks, route = self.road.between(points(ends)), self.route
        if len(ranks) < 2:
            return
        for part in self._free_parts(self.road.beside(ranks, SIDES[side], distance), self.taken, 1.6):
            count = max(1, round(part.length / 2.1))
            posts = np.array([part.interpolate(k / count, True).coords[0] for k in range(count + 1)])
            posts = posts[:: SIDES[side]]
            altitudes = route.ground(posts[:, 0], posts[:, 1])
            if kind == "log_rail":  # on the shoulder, at the level of the road
                altitudes = np.maximum(altitudes, route.altitude[route.axis_tree.query(posts)[1]] - 0.04)
            self._fence(kind, posts, altitudes, 0.75 if kind == "log_rail" else 1.3)

    def _seat_wall(self, kind, values):
        posts = points(values)
        self._fence(kind, posts, self.route.ground(posts[:, 0], posts[:, 1]), 0.9)

    def _line(self, _, values):
        kind, *places = values
        self._line_on_paved_ground(kind, points(places))

    def _edge(self, _, values):
        kind, side, distance, *ends = values
        line = self.road.beside(self.road.between(points(ends)), SIDES[side], distance)
        self._line_on_paved_ground(kind, line[:: SIDES[side]])

    def _line_on_paved_ground(self, kind, line):
        for part in self._free_parts(line, self.ground.roads.buffer(0.25), 1.0):
            posts = np.array(part.segmentize(2.5).coords)
            self._fence(kind, posts, self.ground.altitudes(posts), 1.2)

    # ------------------------------------------------ above the road
    def _gantry(self, _, values):
        """Its two feet stay off the streets: it moves back to a place where they do."""
        route, k = self.route, self.road.nearest(values[:2])
        while k > 0 and shapely.distance(self.taken, self._feet(k)).min() < 0.4:
            k -= 1
        axis, left, half_width, base = route.axis[k], route.left[k], route.half_width[k], float(route.altitude[k])
        mesh = MeshBuilder(self.signs)
        banners.gantry(mesh, axis, left, half_width, base)
        for side in (1, -1):
            foot = axis + left * side * (half_width + banners.FEET)
            spot = Spot(mesh, foot, np.degrees(np.arctan2(*left)), base)
            mesh.obstacles += spot.obstacles([Box(0.5, 0.6, 3.0)])
        self._add(axis, mesh)

    def _feet(self, k):
        """Inner and outer edges of the feet of the gantry, on both sides."""
        aside = np.array([1, 1, -1, -1]) * (self.route.half_width[k] + np.array([0.9, 2.5, 0.9, 2.5]))
        return shapely.points(self.route.axis[k] + self.route.left[k] * aside[:, None])

    def _street_banner(self, _, values):
        route, k = self.route, self.road.nearest(values[:2])
        mesh = MeshBuilder(self.signs)
        banners.street_banner(mesh, route.axis[k], route.left[k], float(route.altitude[k]))
        self._add(route.axis[k], mesh)

    # ------------------------------------------------ objects
    def _street_object(self, kind, values):
        """With a fourth number, the object stands at this distance from the edge of the road, and faces it."""
        centre, heading = np.array(values[:2]), values[2]
        if len(values) > 3 and isinstance(values[3], float):
            route, k = self.route, self.road.nearest(centre)
            side = np.sign((centre - route.axis[k]) @ route.left[k])
            centre = route.axis[k] + route.left[k] * side * (route.half_width[k] + values[3])
            heading = np.degrees(np.arctan2(*(-route.left[k] * side)))
        if kind not in KEPT_ANYWAY:
            centre = self._free_place(centre)
            if centre is None:
                self.say(f"   warning: no room for {kind} {values[:2]}")
                return
        spot = self._spot(centre, heading, float(self.route.ground(centre[:1], centre[1:])[0]))
        boxes = STREET_OBJECTS[kind](spot, values[3:], self.rng)
        spot.mesh.obstacles = spot.obstacles(boxes)
        if any(shapely.contains_xy(self.main_road, *np.transpose(spot.corners(box))).any() for box in boxes):
            self.say(f"   warning: {kind} {values[:2]} stands on the main road")
        if kind == "message_board":
            self.message_boards.append(spot)
        self._add(centre, spot.mesh)

    def _free_place(self, wanted):
        """The nearest place that leaves some room around an object, None if there is none close enough."""
        if self.taken.distance(shapely.Point(wanted)) >= CLEARANCE:
            return wanted
        turn = np.linspace(0, 2 * np.pi, 16, endpoint=False)
        around = np.c_[np.cos(turn), np.sin(turn)]
        for distance in np.arange(0.1, SHIFT, 0.1):
            places = wanted + distance * around
            room = shapely.distance(self.taken_or_road, shapely.points(places))
            if room.max() >= CLEARANCE:
                return places[room.argmax()]
        return None

    def _roadside_object(self, kind, values):
        centre, heading = np.array(values[:2]), values[2]
        spot = self._spot(centre, heading, float(self.ground.altitudes(centre)[0]))
        boxes = ROADSIDE_OBJECTS[kind](spot, values[3:], self.rng)
        spot.mesh.obstacles = spot.obstacles(boxes)
        self._add(centre, spot.mesh)
        if any(shapely.contains_xy(self.ground.roads, *np.transpose(spot.corners(box))).any() for box in boxes):
            self.say(f"   warning: {kind} {values[:2]} overlaps the road")

    def _flat_fill(self, _, values):
        colour, *corners = values
        w = triangulate(shapely.Polygon(points(corners)).segmentize(1.5))
        mesh = MeshBuilder(self.signs)
        mesh.triangles("v_lacquer", np.c_[w, self.ground.altitudes(w) + 0.025], w, linear(colour))
        self._add(w.mean(0), mesh)

    # ------------------------------------------------ streets of an old town
    def _streets(self, name):
        return [street.points[:, :2] for street in self.route.streets if street.name == name and not street.level]

    def _channel(self, _, values):
        for line in self._streets(values[0]):
            places = resample(line, CHANNEL_STEP)
            altitudes = self.ground.on_street(places)
            for start in range(0, len(places) - 1, CHANNEL_PIECE):
                part = slice(start, start + CHANNEL_PIECE + 1)
                mesh = MeshBuilder(self.signs)
                old_town.channel(mesh, places[part], altitudes[part])
                self._add(places[part].mean(0), mesh)

    def _lanterns(self, _, values):
        for line in self._streets(values[0]):
            for foot, heading in old_town.facades_along(line, self.footprints, BETWEEN_LANTERNS):
                spot = self._spot(foot, heading, float(self.route.street_height(*foot[:, None])[0]))
                old_town.lantern(spot)
                self._add(foot, spot.mesh)

    # ------------------------------------------------ petrol stations
    def _station(self, _, values):
        self.stations.append(Station(values[0]))

    def _canopy(self, _, values):
        x, y, heading, length, width, style = values
        centre = np.array([x, y])
        around = self.ground.altitudes(centre + self.rng.uniform(-4, 4, (40, 2)))
        canopy = new_canopy(self._spot(centre, heading, float(np.median(around))), length, width, style)
        canopy.draw()
        canopy.mesh.obstacles = canopy.obstacles()
        self._add(centre, canopy.mesh)
        self.stations[-1].pumps += canopy.pumps
