"""Where people leave the pavements: zebra crossings, mouths of the streets, short gaps, streets without a pavement."""

from functools import lru_cache

import numpy as np
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner
from workshop.shapes.polylines import distances_along
from workshop.walkways.ground import CELL, MARGIN, NOTHING, PAVEMENT, ROAD, STREET
from workshop.walkways.network import ACROSS_STREET, ALONG_PAVEMENT, ZEBRA, Walkway

STEP = 1.0  # between two points of a crossing (m)
BESIDE_ZEBRA = 3.0  # from the end of a zebra crossing to the way that leads there, sideways (m)
BEYOND_ZEBRA = 7.0  # the same, straight on (m)
SHORT, LONG = 15.0, 32.0  # crossing of a street, then way along a street without a pavement, at most (m)
TIGHT = 0.7  # between two obstacles that leave someone just enough room (m)
GAP = 5.0  # between two pavements, over the ground (m)
STRAIGHT_ON = 0.8  # cosine between a way and what goes on from it
CORNER = 0.6  # cosine: a way that turns more than this has a corner, from which one may also cross
AROUND_CORNER = 4.0  # m
DETOUR = 3.0  # no crossing where the pavement leads there in less than this many times the distance


class Terrain:
    """What is on the ground anywhere along the route."""

    def __init__(self, tiles):
        self.tiles = {tile.name: tile for tile in tiles}
        self.ground = lru_cache(maxsize=24)(lambda name: self.tiles[name].ground())

    def under(self, places):
        """Kind, altitude (nothing where it is not known), and whether one can stand there."""
        kind = np.zeros(len(places), "u1")
        altitude, free = np.full(len(places), np.nan), np.ones(len(places), bool)
        names = np.floor(places / TILE).astype(int)
        for name in {tuple(name) for name in names.tolist()}:
            if name not in self.tiles:
                continue
            here = np.flatnonzero((names == name).all(1))
            columns, rows = (np.floor((places[here] - tile_corner(name)) / CELL).astype(int) + MARGIN).T
            ground = self.ground(name)
            kind[here], altitude[here] = ground.kind[rows, columns], ground.altitude[rows, columns]
            free[here] = ground.free[rows, columns]
        return kind, altitude, free


class Points:
    """All the points of the ways along the pavements, to join them at any place."""

    def __init__(self, network):
        self.network = network
        self.ways = [way for way in network.ways if way.kind == ALONG_PAVEMENT]
        self.owner = np.repeat(np.arange(len(self.ways)), [len(way.points) for way in self.ways])
        self.first = np.r_[0, np.cumsum([len(way.points) for way in self.ways])]
        self.places = np.vstack([way.points[:, :2] for way in self.ways])
        self.along = np.concatenate([distances_along(way.points) for way in self.ways])
        self.tree = cKDTree(self.places)
        self.nodes = {}  # point -> node made there
        self.links = []

    def node(self, i):
        way, rank = self.ways[self.owner[i]], i - self.first[self.owner[i]]
        if rank == 0:
            return way.start
        if rank == len(way.points) - 1:
            return way.end
        if i not in self.nodes:
            self.nodes[i] = self.network.new_node()
        return self.nodes[i]

    def join(self, i, j, kind, room):
        a, b = self.places[i], self.places[j]
        count = max(2, int(np.ceil(np.hypot(*(b - a)) / STEP)) + 1)
        points = np.c_[np.linspace(a, b, count), np.full(count, room)]
        self.links.append(Walkway(self.node(i), self.node(j), points, kind))

    def close_by_way(self, i, j, distance):
        """The pavement itself goes from one to the other."""
        same = self.owner[i] == self.owner[j]
        return same and abs(self.along[i] - self.along[j]) < DETOUR * distance

    def finish(self):
        """Cuts the ways at the new nodes, and adds the links."""
        cuts = {}
        for i, node in self.nodes.items():
            cuts.setdefault(self.owner[i], []).append((i - self.first[self.owner[i]], node))
        ways = [way for way in self.network.ways if way.kind != ALONG_PAVEMENT]
        for rank, way in enumerate(self.ways):
            stops = [(0, way.start), *sorted(cuts.get(rank, [])), (len(way.points) - 1, way.end)]
            for (first, start), (last, end) in zip(stops[:-1], stops[1:], strict=True):
                ways.append(Walkway(start, end, way.points[first : last + 1]))
        self.network.ways = ways + self.links


def cross_at_zebras(points, terrain, zebras):
    """zebras: (n, 5), see tile.Tile. Returns how many lead somewhere."""
    count = 0
    for x, y, east, north, half in zebras:
        place, across = np.array([x, y]), np.array([east, north])
        near = np.array(points.tree.query_ball_point(place, half + BEYOND_ZEBRA + 1), int)
        if not len(near):
            continue
        gap = points.places[near] - place
        along, aside = gap @ across, np.abs(gap @ [-north, east])
        ends = []
        for side in (1, -1):
            beyond = along * side - half
            good = (aside < BESIDE_ZEBRA) & (beyond > -0.6) & (beyond < BEYOND_ZEBRA)
            if good.any():
                ends.append(near[good][(beyond + 0.8 * aside)[good].argmin()])
        if len(ends) == 2:
            on_road = terrain.under(np.linspace(*points.places[ends], 24))[0] == ROAD
            points.join(*ends, ZEBRA if on_road.any() else ACROSS_STREET, 1.0)
            count += 1
    return count


def _leaving_points(points):
    """Dead ends and corners of the pavements: point, and directions in which one arrives there."""
    degrees = points.network.degrees()
    for way, first in zip(points.ways, points.first, strict=False):
        line = way.points[:, :2]
        if len(line) > 1:
            for node, end, before in ((way.start, 0, 1), (way.end, len(line) - 1, len(line) - 2)):
                if degrees[node] == 1:
                    before = end + (before - end) * min(2, len(line) - 1)
                    yield first + end, [_unit(line[end] - line[before])]
        reach = int(AROUND_CORNER / 2)
        if len(line) > 2 * reach:
            before, after = line[reach:-reach] - line[: -2 * reach], line[2 * reach :] - line[reach:-reach]
            turn = (_unit(before) * _unit(after)).sum(1)
            for k in np.flatnonzero(turn < CORNER):
                if turn[k] == turn[max(k - 2, 0) : k + 3].min():
                    yield first + k + reach, [_unit(before[k]), _unit(-after[k])]


def _unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-9)


def go_on(points, terrain):
    """From each dead end or corner, straight on to the next pavement. Returns the number of links."""
    leaving = list(_leaving_points(points))
    done = set()
    for i, directions in leaving:
        near = np.array(points.tree.query_ball_point(points.places[i], LONG), int)
        gap = points.places[near] - points.places[i]
        distance = np.hypot(*gap.T)
        for direction in directions:
            good = np.flatnonzero((distance > 0.8) & (gap @ direction > STRAIGHT_ON * distance))
            for k in good[distance[good].argsort()][:12]:
                j = near[k]
                if points.close_by_way(i, j, distance[k]):
                    continue
                if _can_go(terrain, points.places[i], points.places[j], distance[k]):
                    pair = tuple(sorted((points.node(i), points.node(j))))
                    if pair not in done and pair[0] != pair[1]:
                        done.add(pair)
                        points.join(i, j, ACROSS_STREET, 0.5)
                    break
    return len(done)


def _can_go(terrain, start, end, distance):
    count = int(distance / CELL) + 2
    kind, _, free = terrain.under(np.linspace(start, end, count))
    if (kind == ROAD).any() or (~free).mean() * distance > TIGHT:
        return False
    bare = (kind == NOTHING).mean() * distance
    in_street = (kind == STREET).mean() * distance
    if (kind == PAVEMENT).mean() > 0.9 and distance > SHORT:
        return False
    return bare < (GAP if distance < SHORT else 0.6) and in_street < LONG
