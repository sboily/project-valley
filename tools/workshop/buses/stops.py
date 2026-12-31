"""The bus stops along the route: where the buses halt on their lane, and where the post of the stop stands."""

from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

from workshop.download.corridor import to_lambert93
from workshop.frame import tile_corner, tile_of
from workshop.paths import ASSETS, MESHES
from workshop.walkways import ground
from workshop.walkways.ground import CELL, MARGIN, ROAD, STREET

TABLE = Path(__file__).with_name("stops.txt")
SPACING = 3.0  # between two points of a lane (m)
OUTWARD, INWARD = 0, 1  # lanes: towards Briançon, towards Grenoble
AHEAD = (3.0, 2.0, 4.0, 1.0, 5.0, 0.0, 6.0, -1.5, 7.5, -3.0, 9.0, -5.0, 11.0)  # from the shelter to the post (m)
FROM_EDGE = (0.75, 1.0, 1.3, 1.7, 2.2, 2.8, 3.5, 4.5, 6.0, 8.0)  # from the edge of the road to the post (m)
BUS_HALF_WIDTH = 1.25  # m
ROOM = 0.2  # between the wheels of a bus and the edge of the road (m)
FURTHEST_ASIDE = 1.0  # a bus does not leave its lane more than this (m)
HANDS_BREADTH = 0.1  # the foot of a post goes this deep into the ground (m)
# The yellow zigzag where nobody may park: from the front of the bus that halts, backwards (m)
ZIGZAG_LENGTH, ZIGZAG_TEETH = 13.5, 3
ZIGZAG_WIDTH = 1.0  # from its middle to its corners (m)


@dataclass
class Stop:
    name: str
    lane: int
    along: float  # place on the lane where the front of the bus stops (m)
    place: tuple = ()  # the same, in the frame of the game: it holds even if the start of the lane is drawn again
    aside: float = 0.0  # how far the bus pulls over (m)
    post: tuple | None = None  # east, north, altitude; None: only a place that the buses pass
    heading: float = 0.0  # where its front looks, in degrees from the north
    zigzag: tuple = ()  # its corners, on the road: east, north, altitude
    codes: tuple = field(default=(), repr=False)


def read_lanes():
    """Points of both lanes of the traffic, in Lambert-93 but for the origin: see road/traffic.py."""
    data = (ASSETS / "traffic.bin").read_bytes()
    counts = np.frombuffer(data, "<i4", 2)
    values = np.frombuffer(data, "<f4", int(counts.sum()) * 4, 8).reshape(-1, 4)
    return values[: counts[0], :3], values[counts[0] :, :3]


class Roadside:
    """Where a post can stand: on the ground, out of the way of the cars and of everything built."""

    def __init__(self):
        self.surfaces = lru_cache(maxsize=4)(ground.read)
        self.relief = lru_cache(maxsize=4)(self._relief)

    @staticmethod
    def _relief(tile):
        """Triangles of the bare ground of a tile, and the tree of their centres."""
        found = [np.zeros((0, 3, 3))]
        with np.load(MESHES / f"{tile[0]}_{tile[1]}.npz") as mesh:
            for key in mesh.files:
                group, _, letter = key.split("|")
                if group == "terrain" and letter == "f":
                    vertices = mesh[key[:-1] + "v"].astype(float) + [*tile_corner(tile), 0]
                    found.append(vertices[mesh[key].reshape(-1, 3)])
        triangles = np.concatenate(found)
        return triangles, cKDTree(triangles[:, :, :2].mean(1))

    def on_road(self, place):
        """Altitude of the road there; None beside it."""
        surfaces, row, column = self._cell(tile_of(place), place)
        altitude = surfaces.altitude[row, column]
        return float(altitude) if surfaces.kind[row, column] in (STREET, ROAD) and np.isfinite(altitude) else None

    def _cell(self, tile, place):
        column, row = (np.floor((place - tile_corner(tile)) / CELL).astype(int) + MARGIN).tolist()
        return self.surfaces(tile), row, column

    def altitude(self, place):
        """Of the ground there; None in the middle of a road or of something built."""
        tile = tile_of(place)
        surfaces, row, column = self._cell(tile, place)
        around = np.s_[row - 1 : row + 2, column - 1 : column + 2]
        if np.isin(surfaces.kind[around], (STREET, ROAD)).any() or not surfaces.free[around].all():
            return None
        if np.isfinite(surfaces.altitude[row, column]):
            return float(surfaces.altitude[row, column])
        triangles, tree = self.relief(tile)
        for k in tree.query(place, k=min(24, len(triangles)))[1]:
            a, b, c = triangles[k]
            sides = np.c_[b[:2] - a[:2], c[:2] - a[:2]]
            if abs(np.linalg.det(sides)) < 1e-9:
                continue
            u, v = np.linalg.solve(sides, place - a[:2])
            if min(u, v, 1 - u - v) > -1e-6:
                return float(a[2] + u * (b[2] - a[2]) + v * (c[2] - a[2]))
        return None


class Lane:
    def __init__(self, points, rank, route):
        self.rank, self.route, self.points = rank, route, points
        self.places = np.c_[route.origin_east + points[:, 0], route.origin_north - points[:, 2]]
        self.tree = cKDTree(self.places)
        self.axis = cKDTree(route.plan)

    def along(self, place):
        return float(self.tree.query(place)[1]) * SPACING

    def stop_at(self, name, codes, place, roadside):
        """The stop whose shelter, or whose post, stands near this place."""
        k = int(self.tree.query(place)[1])
        forward, right = self._directions(k)
        for beyond in FROM_EDGE:
            for ahead in AHEAD:
                on_lane = self.places[k] + forward * ahead
                to_axis, i = self.axis.query(on_lane)
                room = self.route.half_width[i] - to_axis
                post = on_lane + right * (room + beyond)
                altitude = roadside.altitude(post)
                if altitude is not None:
                    aside = float(np.clip(room - BUS_HALF_WIDTH - ROOM, 0, FURTHEST_ASIDE))
                    heading = float(np.degrees(np.arctan2(*-forward)) % 360)  # it looks at those who arrive
                    post = (*post.tolist(), altitude - HANDS_BREADTH)
                    along = k * SPACING + ahead
                    zigzag = self._zigzag(along, roadside)
                    return Stop(name, self.rank, along, self.place(along), aside, post, heading, zigzag, codes)
        print(f"   warning: no room for the post of {name}, lane {self.rank}")
        return self.passed(name, codes, k * SPACING)

    def passed(self, name, codes, along):
        """A stop that only tells when the buses pass there."""
        return Stop(name, self.rank, along, self.place(along), codes=codes)

    def place(self, along):
        k = min(int(along / SPACING), len(self.points) - 2)
        share = along / SPACING - k
        return tuple((self.points[k] * (1 - share) + self.points[k + 1] * share).tolist())

    def _directions(self, k):
        """Forwards and to the right at this point of the lane."""
        forward = self.places[min(k + 2, len(self.places) - 1)] - self.places[max(k - 2, 0)]
        forward /= np.hypot(*forward)
        return forward, np.array([forward[1], -forward[0]])

    def _zigzag(self, along, roadside):
        """Corners of the yellow line, along the edge of the road; none where it would leave the road."""
        found = []
        for step in range(2 * ZIGZAG_TEETH + 1):
            x = max(along + 0.5 - ZIGZAG_LENGTH * step / (2 * ZIGZAG_TEETH), 0.0)
            k = int(x / SPACING)
            forward, right = self._directions(k)
            on_lane = self.places[k] + forward * (x - k * SPACING)
            to_axis, i = self.axis.query(on_lane)
            edge = self.route.half_width[i] - to_axis - 0.25
            place = on_lane + right * (edge if step % 2 == 0 else edge - 2 * ZIGZAG_WIDTH)
            altitude = roadside.on_road(place)
            if altitude is None:
                return ()
            found.append((*place.tolist(), altitude))
        return tuple(found)


def read_stops(route, networks):
    """networks: those whose timetables give the place of the stops that the table does not."""
    lanes = [Lane(points, rank, route) for rank, points in enumerate(read_lanes())]
    roadside, stops = Roadside(), []
    for line in TABLE.read_text(encoding="utf8").splitlines():
        if line.startswith("#") or not line.strip():
            continue
        name, altigo, zou, *sides = (cell.strip() for cell in line.split("|"))
        codes = (*altigo.split(), *zou.split())
        known = [_place(networks, code) for code in codes]
        for lane, side in zip(lanes, sides, strict=True):
            if side == "-":
                continue
            if side == "pass":
                stops.append(lane.passed(name, codes, lane.along(known[0])))
                continue
            place = _nearest(lane, known) if side == "near" else np.array(side.split(","), float)
            stops.append(lane.stop_at(name, codes, place, roadside))
    return stops


def _place(networks, code):
    network = next((network for network in networks if code in network.stops), None)
    return np.ravel(to_lambert93(*network.place(code))) if network else None


def _nearest(lane, places):
    """The place on the side of this lane, among those of both directions."""
    return min(places, key=lambda place: lane.tree.query(place)[0])
