"""Shoots that grow from given points, piece by piece: what the branches and the twigs of a winter tree are made of.

Only needs NumPy: used inside Blender.
"""

from typing import NamedTuple

import numpy as np

UP = np.array([0, 0, 1.0])
TRUNK, TWIG, SPRIG = 0, 1, 2  # colour of a piece: bark of the trunk, of the twigs, of the thinnest ones


def unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-9)


class Pieces(NamedTuple):
    """Truncated cones, one value each."""

    start: np.ndarray
    end: np.ndarray
    start_radius: np.ndarray
    end_radius: np.ndarray
    color: int | np.ndarray


class Habit(NamedTuple):
    """The way a shoot grows."""

    pieces: int
    curve: float  # push received along its length, upwards or downwards
    noise: float  # change of direction at random, at each piece


class Shoots(NamedTuple):
    """points and directions: (pieces + 1, shoots, 3), at both ends of each piece."""

    points: np.ndarray
    directions: np.ndarray
    radii: list  # of the shoots, at each point

    def pieces(self, color):
        starts, ends = np.concatenate(self.points[:-1]), np.concatenate(self.points[1:])
        return Pieces(starts, ends, np.concatenate(self.radii[:-1]), np.concatenate(self.radii[1:]), color)

    def at(self, rank):
        """Points and directions, for an array of shape (.., shoots) of ranks along the shoots."""
        shoot = np.arange(self.points.shape[1])
        return self.points[rank, shoot].reshape(-1, 3), self.directions[rank, shoot].reshape(-1, 3)


def grow(draws, start, direction, length, habit, radius, tip_radius):
    """start, direction: (n, 3); length, radius: (n,)."""
    points, directions, radii = [start], [direction], [radius]
    place, heading = start, unit(direction)
    for i in range(habit.pieces):
        heading = unit(heading + habit.curve * UP / habit.pieces + draws.normal(0, habit.noise, heading.shape))
        place = place + heading * (length / habit.pieces)[:, None]
        points.append(place)
        directions.append(heading)
        radii.append(radius + (tip_radius - radius) * (i + 1) / habit.pieces)
    return Shoots(np.stack(points), np.stack(directions), radii)


def turned(draws, directions, angle):
    """Directions turned by an angle, to one side at random."""
    side = unit(np.cross(directions, UP) + 1e-4)
    other = np.cross(directions, side)
    around = draws.uniform(0, 6.283, len(directions))
    away = side * np.cos(around)[:, None] + other * np.sin(around)[:, None]
    return unit(directions * np.cos(angle)[:, None] + away * np.sin(angle)[:, None])
