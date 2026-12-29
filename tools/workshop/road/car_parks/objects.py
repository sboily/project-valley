"""What stands on the car parks: parked cars, picnic tables, and stone blocks along the mountain lay-bys."""

from collections import defaultdict

import numpy as np
import shapely

from workshop.road.car_parks.model import COUNTS, PICNIC_TABLE

MOST_TABLES = 60
STEEPEST = 8  # tilt beyond which a car is not placed (degrees)
BUMP = 0.13  # of the ground under a car (m)
# bays where the surface, straddling two levels, would cover the car
COVERED = np.array([(960326.0, 6443974.6), (911587.4, 6452827.8), (911590.0, 6452834.8)])


class ObjectTiles:
    """Buffers of the MultiMesh of Godot: a 3x4 matrix and a colour per object, tile by tile."""

    def __init__(self, tile):
        self.tile = tile
        self.objects = defaultdict(list)  # tile -> [(model, 16 numbers)]

    def add(self, model, place, heading, colour, altitude_of):
        """Stands an object on the ground, front towards the heading (0 = east). altitude_of(x, y): that of the ground.

        A car that would straddle a wall or a bank is not placed.
        """
        front = np.array([np.cos(heading), np.sin(heading)])
        left = np.array([-front[1], front[0]])
        around = np.array([place + front * 1.4, place - front * 1.4, place + left * 0.8, place - left * 0.8, place])
        z = altitude_of(around[:, 0], around[:, 1])
        altitude = (z[:4].mean() + z[4]) / 2
        forward = np.array([front[0], front[1], (z[0] - z[1]) / 2.8])
        forward /= np.linalg.norm(forward)
        side = np.array([left[0], left[1], (z[2] - z[3]) / 1.6])
        side -= forward * (side @ forward)
        side /= np.linalg.norm(side)
        up = np.cross(forward, side)
        if model != PICNIC_TABLE:
            covered = (np.hypot(*(place - COVERED).T) < 1).any()
            if covered or up[2] < np.cos(np.radians(STEEPEST)):
                return
            if _highest_bump(place, (front, left), (forward, side), altitude, altitude_of) > BUMP:
                return
        i, j = int(place[0] // self.tile), int(place[1] // self.tile)
        east, south = place[0] - i * self.tile, -(place[1] - j * self.tile)
        axes = np.stack([side, up, forward], 1)  # x: left of the object, y: up, z: front
        matrix = [*axes[0], east, *axes[2], altitude, *-axes[1], south]  # x = east, y = up, z = south
        self.objects[i, j].append((model, [*matrix, *colour, 1.0]))

    def write(self, folder):
        """One .objects file per tile: count of each model, then 16 floats per object."""
        for (i, j), objects in self.objects.items():
            objects.sort(key=lambda item: item[0])
            counts = np.bincount([model for model, _ in objects], minlength=COUNTS).astype("<u4")
            matrices = np.array([matrix for _, matrix in objects], "<f4")
            (folder / f"{i}_{j}.objects").write_bytes(counts.tobytes() + matrices.tobytes())


def _highest_bump(place, plan_axes, axes, altitude, altitude_of):
    """How much the ground sticks out of the plane on which a car stands.

    plan_axes, axes: front and left of the car, flat then tilted.
    """
    u, v = (a.ravel() for a in np.meshgrid(np.linspace(-2.2, 2.2, 9), np.linspace(-0.9, 0.9, 5)))
    (front, left), (forward, side) = plan_axes, axes
    under = place + u[:, None] * front + v[:, None] * left
    rise = u * forward[2] / np.hypot(*forward[:2]), v * side[2] / np.hypot(*side[:2])
    return (altitude_of(*under.T) - altitude - rise[0] - rise[1]).max()


# ---------------------------------------------------------------- lay-bys
class _Edge:
    """Points around a car park, far from the roads and from the other car parks."""

    def __init__(self, car_park, all_car_parks, outside, step):
        """outside: distance to the edge of the car park (m)."""
        ring = shapely.segmentize(car_park.outline.buffer(outside, quad_segs=2).exterior, step)
        points = shapely.get_coordinates(ring)[:-1]
        along = np.roll(points, -1, 0) - np.roll(points, 1, 0)
        along = along / np.maximum(np.hypot(*along.T), 1e-6)[:, None]
        free = ~shapely.contains_xy(all_car_parks, *points.T)
        if not car_park.roads.is_empty:
            free &= shapely.distance(car_park.roads, shapely.points(points)) > 3.2
        self.points, self.along = points[free], along[free]
        self.away = np.c_[self.along[:, 1], -self.along[:, 0]]  # from the car park


def line_with_blocks(car_park, all_car_parks, street_height, ground, rng):
    """Stone blocks around a lay-by, above all where the ground drops: [(x, y, size)]."""
    edge = _Edge(car_park, all_car_parks, 0.9, 2.4)
    points = edge.points
    count = len(points)
    drop = np.zeros(0)
    if count:
        drop = street_height(points[:, 0], points[:, 1]) - ground(*(points + edge.away * 3.5).T)
    share = np.where(drop > 0.9, 0.95, 0.22 + 0.25 * (car_park.gravel > 0.5))
    chosen = rng.random(count) < share
    count = chosen.sum()
    places = points[chosen] + rng.uniform(-0.25, 0.25, (count, 2))
    return [(*place, size) for place, size in zip(places, rng.uniform(0.6, 1.05, count), strict=True)]


def places_of_tables(car_park, all_car_parks, route, street_height, ground, rng):
    """Flat places beside a large lay-by: [(place, heading)]."""
    edge = _Edge(car_park, all_car_parks, 3.2, 3.0)
    points, along, away = edge.points, edge.along, edge.away
    if len(points) <= 4:
        return []

    def slope(direction):
        return np.abs(ground(*(points + direction * 1.5).T) - ground(*(points - direction * 1.5).T))

    altitude = ground(*points.T)
    steepest = np.maximum(slope(away), slope(along)) / 3
    distance, k = route.axis_tree.query(points)
    level = np.abs(altitude - street_height(points[:, 0], points[:, 1])) < 1.2
    possible = np.flatnonzero((steepest < 0.14) & (distance > route.half_width[k] + 7) & level)
    count = 2 if car_park.outline.area > 900 else 1
    return [(points[i], np.arctan2(along[i, 1], along[i, 0])) for i in possible[rng.permutation(len(possible))[:count]]]
