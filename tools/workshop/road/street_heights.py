"""Altitude of the streets: close to the terrain, without jolts, continuous at the junctions, tied to the main road."""

import copy
from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

from workshop.download.briancon import TOWN
from workshop.road.twin_carriageways import beside_bridge
from workshop.shapes.polylines import search_threads

FIXED = 4000.0  # weight of a point whose altitude is imposed by the main road
SQUARE_STEP = 3.0  # between the points that give its altitude to a square (m)
HEADROOM = 5.7  # of the bridges that span the road (m)
CAR_PARK_REACH = 32.0  # the altitude of a car park is felt that far (m)
AROUND, AROUND_IN_TOWN = 6, 16  # points of the streets that give the altitude of a place; more where walls hide some


# ---------------------------------------------------------------- profile
@dataclass
class _Targets:
    """What each unknown altitude should be, and how much it matters."""

    altitude: np.ndarray
    weight: np.ndarray
    fixed: np.ndarray


def _number_points(streets):
    """Rank of each point of each street among the unknowns (a junction is a single unknown); returns their number."""
    junctions = {}
    count = 0
    for street in streets:
        n = len(street.points)
        ranks = np.empty(n, int)
        for tip, node in ((0, street.start), (n - 1, street.end)):
            if node not in junctions:
                junctions[node] = count
                count += 1
            ranks[tip] = junctions[node]
        ranks[1:-1] = np.arange(count, count + n - 2)
        count += n - 2
        street.ranks = ranks
    return count


def _stiffness(streets, count):
    """Matrix of the sum of the squares of the curvatures and of the slopes."""
    rows, columns, values, row = [], [], [], 0

    def add(ranks, factor):
        rows.append(np.arange(row, row + len(ranks)))
        columns.append(ranks)
        values.append(np.full(len(ranks), factor))

    for street in streets:
        ranks, n = street.ranks, len(street.points)
        if n > 2:
            stiff = 9.0 if street.roundabout else 5.0
            for shift, factor in ((0, stiff), (1, -2 * stiff), (2, stiff)):
                add(ranks[shift : n - 2 + shift], factor)
            row += n - 2
        add(ranks[1:], 0.35)
        add(ranks[:-1], -0.35)
        row += n - 1
    differences = coo_matrix(
        (np.concatenate(values), (np.concatenate(rows), np.concatenate(columns))), shape=(row, count)
    ).tocsr()
    return (differences.T @ differences).tocsc()


def _targets(streets, route, ground, route_nodes, count):
    targets = _Targets(np.zeros(count), np.zeros(count), np.zeros(count, bool))
    for street in streets:
        ranks, points = street.ranks, street.points
        on_ground = ground(points[:, 0], points[:, 1])
        surveyed = np.where(np.isfinite(points[:, 2]), points[:, 2], on_ground)
        on_bridge = street.level > 0
        weight = np.full(len(points), 0.004 if on_bridge else 1.0)
        stronger = weight > targets.weight[ranks]
        targets.altitude[ranks[stronger]] = np.where(on_bridge, surveyed, on_ground)[stronger]
        targets.weight[ranks[stronger]] = weight[stronger]
        distance, k = route.axis_tree.query(points[:, :2])
        near = (distance < route.half_width[k] + 0.6) & (False if on_bridge else route.at_grade[k])
        tips = np.zeros(len(points), bool)
        tips[0], tips[-1] = street.start in route_nodes, street.end in route_nodes
        tied = near | tips | beside_bridge(street, route)[0]
        targets.altitude[ranks[tied]] = route.altitude[k[tied]]
        targets.fixed[ranks[tied]] = True
    targets.weight[targets.fixed] = FIXED
    return targets


def _raise_bridges(streets, route, targets, altitude):
    """Headroom under the bridges that span the road."""
    for street in streets:
        if street.level <= 0:
            continue
        distance, k = route.axis_tree.query(street.points[:, :2])
        above = (
            (distance < route.half_width[k] + 1.5)
            & route.at_grade[k]
            & ~targets.fixed[street.ranks]
            & (np.nan_to_num(street.points[:, 2]) - route.altitude[k] > 2.5)
        )
        lowest = route.altitude[k] + HEADROOM
        if above.any() and (altitude[street.ranks] < lowest)[above].any():
            targets.altitude[street.ranks[above]] = lowest[above]
            targets.weight[street.ranks[above]] = 60.0


def level_streets(streets, route, ground, route_nodes):
    """Computes the profile of all the streets at once: street.altitude.

    ground(x, y): relief adjusted to the main road; route_nodes: nodes of this road.
    """
    count = _number_points(streets)
    targets = _targets(streets, route, ground, route_nodes, count)
    stiffness = _stiffness(streets, count)
    altitude = targets.altitude.copy()
    for turn in range(5):  # least absolute differences: not sensitive to outliers
        weight = targets.weight
        if turn:
            weight = targets.weight / np.maximum(np.abs(altitude - targets.altitude), 0.15) * 0.3
        weight = np.where(targets.fixed, FIXED, weight)
        altitude = spsolve(stiffness + diags(weight, format="csc"), weight * targets.altitude)
        if turn == 2:
            _raise_bridges(streets, route, targets, altitude)
    for street in streets:
        street.altitude = altitude[street.ranks]
        if street.municipality == TOWN and not street.level:
            _join_fork(street)


def _join_fork(street):
    """Keep the two branches on a common grade until a retaining wall can separate them.

    The centre lines already diverge in the survey where the two road surfaces still overlap.
    Match at the node and blend back to the solved profile before the next junction.
    """
    for node, eastward, grade, shared in (
        ((986988.1, 6428623.3), True, 0.055, 10.0),  # République and Général Rostolland
        ((987601.2, 6428954.3), False, -0.07, 3.0),  # Chemin de Ronde
    ):
        for direction in (1, -1):
            line = street.points[::direction, :2]
            if np.linalg.norm(line[0] - node) > 0.5 or (line[1, 0] > line[0, 0]) != eastward:
                continue
            distance = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
            end = min(distance[-1], 3.5 * shared)
            if end <= shared:
                continue
            height = street.altitude[::direction]
            blend = np.clip((end - distance) / (end - shared), 0, 1)
            height += blend**2 * (3 - 2 * blend) * (height[0] + distance * grade - height)


# ---------------------------------------------------------------- bridges
def _part(street, i, j, start, end, level):
    """The street from its point i to its point j, both included."""
    kept = slice(i, j + 1)
    return copy.replace(
        street,
        points=street.points[kept],
        altitude=street.altitude[kept],
        tangent=street.tangent[kept],
        left=street.left[kept],
        start=start,
        end=end,
        level=level,
    )


def lay_ramps_on_ground(streets, ground):
    """The access ramps of the bridges, as long as they stay close to the terrain, become ordinary streets."""
    result = []
    new_node = 2 * 10**7
    for street in streets:
        last = len(street.points) - 1
        if street.level <= 0:
            result.append(street)
            continue
        in_the_air = street.altitude - ground(street.points[:, 0], street.points[:, 1]) > 0.9
        if not in_the_air.any():
            street.level = 0
            result.append(street)
            continue
        first, end = np.flatnonzero(in_the_air)[[0, -1]]
        first, end = max(first - 1, 0), min(end + 1, last)
        if first < 3:  # no ramp of two or three points
            first = 0
        if end > last - 3:
            end = last
        node_before, node_after = new_node, new_node + 1
        new_node += 2
        if first:
            result.append(_part(street, 0, first, street.start, node_before, 0))
        bridge_start = node_before if first else street.start
        bridge_end = node_after if end < last else street.end
        result.append(_part(street, first, end, bridge_start, bridge_end, street.level))
        if end < last:
            result.append(_part(street, end, last, node_after, street.end, 0))
    return result


# ---------------------------------------------------------------- altitude of any point
def square_points(squares, ground):
    """(n, 3): points spread over the squares of an old town, at the altitude of the terrain around each of them."""
    if squares.is_empty:
        return np.zeros((0, 3))
    x0, y0, x1, y1 = squares.bounds
    grid = np.stack(np.meshgrid(np.arange(x0, x1, SQUARE_STEP), np.arange(y0, y1, SQUARE_STEP)), -1).reshape(-1, 2)
    places = grid[shapely.contains_xy(squares.buffer(-1), *grid.T)]
    turn = np.linspace(0, 2 * np.pi, 8, endpoint=False)
    around = (places[:, None] + np.c_[np.cos(turn), np.sin(turn)] * SQUARE_STEP / 2).reshape(-1, 2)
    return np.c_[places, ground(*around.T).reshape(len(places), 8).mean(1)]


class RoadsAround(NamedTuple):
    """What a car park has to join, or to stay apart from, at some places."""

    altitude: np.ndarray
    distance: np.ndarray  # to the edge of the nearest one (m), infinite if there is none


class StreetHeight:
    """Altitude of the road at any point of the junctions, joined to the exact edge of the main road."""

    def __init__(self, streets, route, squares):
        """squares: see square_points; they count as streets."""
        self.route = route
        at_grade = route.at_grade
        on_ground = [street for street in streets if street.level == 0]
        altitudes = [street.altitude for street in on_ground] + [squares[:, 2]]
        places = [street.points[:, :2] for street in on_ground] + [squares[:, :2]]
        half_widths = [np.full(len(street.altitude), street.half_width) for street in on_ground]
        self.altitude = np.concatenate([*altitudes, route.altitude[at_grade]])
        self.tree = cKDTree(np.vstack([*places, route.axis[at_grade]]))
        self.grade = np.zeros_like(self.tree.data)
        self.in_town = np.zeros(len(self.altitude), bool)
        start = 0
        for street in on_ground:
            end = start + len(street.points)
            if street.municipality == TOWN:
                step = np.linalg.norm(np.gradient(street.points[:, :2], axis=0), axis=1)
                slope = np.gradient(street.altitude) / np.maximum(step, 0.1)
                self.grade[start:end] = street.tangent * np.clip(slope, -0.3, 0.3)[:, None]
                self.in_town[start:end] = True
            start = end
        self.streets_only = cKDTree(np.vstack(places))
        self.streets_only_half_width = np.concatenate([*half_widths, np.full(len(squares), SQUARE_STEP / 2)])
        self.car_parks = None
        self.car_park_tree = None
        self.apart = self.route_apart = None  # points of `tree`, and of the main road, above or below the car parks
        self.street_tree = self.streets_only  # streets, then car parks too: see add_car_parks
        self.street_half_width = self.streets_only_half_width

    def __call__(self, x, y):
        points = np.c_[x, y]
        altitude = self._between_streets(points, AROUND)
        ramparts = self.route.ramparts
        if ramparts and (inside := ramparts.near(points)).any():
            altitude[inside] = self._between_streets(points[inside], AROUND_IN_TOWN, ramparts)
        self._join_main_road(points, altitude)
        if self.car_parks is not None:
            self._join_car_parks(points, altitude)
        return altitude

    def _between_streets(self, points, count, ramparts=None):
        """Average of the nearest points of the streets; ramparts: those that a wall hides do not count."""
        distance, k = self.tree.query(points, count, workers=search_threads(points))
        weight = 1 / (distance * distance + 0.4) ** 2
        if ramparts:
            seen = ~ramparts.apart(np.repeat(points, count, 0), self.tree.data[k.ravel()]).reshape(k.shape)
            weight = np.where(seen | ~seen.any(1)[:, None], weight, 0)
        altitude = (self.altitude[k] * weight).sum(1) / weight.sum(1)
        # A weighted average of discrete heights makes a succession of flat steps on a slope.
        # Extend each centreline sample along its tangent first, then blend at junctions.
        town = self.in_town[k[:, 0]] & (distance[:, 0] < 9) & (weight[:, 0] > 0)
        if town.any():
            d, indices = distance[town], k[town]
            delta = points[town, None] - self.tree.data[indices]
            extended = self.altitude[indices] + (self.grade[indices] * delta).sum(2)
            blend = np.exp(-(d**2 - d[:, :1] ** 2) / 11.0)
            blend *= self.in_town[indices] & (weight[town] > 0)
            altitude[town] = (blend * extended).sum(1) / blend.sum(1)
        return altitude

    def _join_main_road(self, points, altitude, car_park=None):
        """car_park: that of each point, if the main road does not count where it passes above or below it."""
        route = self.route
        distance, k = route.axis_tree.query(points, workers=search_threads(points))
        near = route.at_grade[k] & (distance < route.half_width[k] + 5)
        if car_park is not None:
            near &= ~self.route_apart(k, car_park)
        if not near.any():
            return
        k = k[near]
        along = ((points[near] - route.axis[k]) * route.tangent[k]).sum(1) / route.step
        neighbour = route.next_to(k, np.where(along >= 0, 1, -1))
        on_route = route.altitude[k] + (route.altitude[neighbour] - route.altitude[k]) * np.minimum(np.abs(along), 1)
        t = np.clip((distance[near] - route.half_width[k]) / 4.5, 0, 1)
        altitude[near] = on_route + (altitude[near] - on_route) * t * t * (3 - 2 * t)

    def _join_car_parks(self, points, altitude):
        threads = search_threads(points)
        distance = self.car_park_tree.query(points, distance_upper_bound=CAR_PARK_REACH, workers=threads)[0]
        near = np.flatnonzero(distance < CAR_PARK_REACH)
        if not len(near):
            return
        around, route = points[near], self.route
        threads = search_threads(around)
        distance, k = route.axis_tree.query(around, workers=threads)
        from_route = np.where(route.at_grade[k], distance - route.half_width[k], np.inf)
        distance, streets = self.streets_only.query(around, 4, workers=threads)
        from_edges = np.c_[from_route, distance - self.streets_only_half_width[streets]]
        car_park = self.car_parks.nearest(around)
        apart = np.c_[self.route_apart(k, car_park), self.apart(streets, car_park[:, None])]
        level, known = self._at_the_level_of_car_parks(around, altitude[near], car_park)
        altitude[near] = self.car_parks.height(
            around,
            RoadsAround(level, np.where(apart | ~known[:, None], np.inf, from_edges).min(1)),
            RoadsAround(altitude[near], np.where(apart, from_edges, np.inf).min(1)),
        )

    def _at_the_level_of_car_parks(self, points, altitude, car_park):
        """The same altitude of the roads, without those that pass above or below the car park of each point, and
        whether there is any left.
        """
        known = np.ones(len(points), bool)
        distance, k = self.tree.query(points, AROUND, workers=search_threads(points))
        mixed = np.flatnonzero(self.apart(k, car_park[:, None]).any(1))
        if not len(mixed):
            return altitude, known
        altitude, points, car_park = altitude.copy(), points[mixed], car_park[mixed]
        distance, k = self.tree.query(points, 2 * AROUND, workers=search_threads(points))
        weight = np.where(self.apart(k, car_park[:, None]), 0, 1 / (distance * distance + 0.4) ** 2)
        total = weight.sum(1)
        level = np.where(total > 0, (self.altitude[k] * weight).sum(1) / np.maximum(total, 1e-12), altitude[mixed])
        self._join_main_road(points, level, car_park)
        altitude[mixed], known[mixed] = level, total > 0
        return altitude, known

    def add_car_parks(self, car_parks):
        """Car parks count as streets for the terrain, the grass and the trees, with their own altitude."""
        points, half_width = car_parks.points()
        if len(points):
            self.car_park_tree = cKDTree(points)
            self.street_tree = cKDTree(np.vstack([self.streets_only.data, points]))
            self.street_half_width = np.r_[self.streets_only_half_width, half_width]
            self.car_parks = car_parks
            route = self.route
            half_width = np.r_[self.streets_only_half_width, route.half_width[route.at_grade]]
            self.apart = car_parks.roads_apart(self.tree.data, self.altitude, half_width)
            self.route_apart = car_parks.roads_apart(route.axis, route.altitude, route.half_width)
