"""Crown of a broadleaf grown by space colonisation: the branches grow towards points sown in the crown, which vanish
when a branch gets there.

Only needs NumPy: used inside Blender.
"""

import math
from typing import NamedTuple

import numpy as np

from workshop.vegetation.twigs import UP, unit

MASSES = 11  # of foliage: a central one and others around it, uneven, so that the crown is never a ball
TURNS = 260  # at most
FIRST_TURNS = 25  # during which the points attract from far away
PIPE = 2.35  # exponent of the law that gives the radius of a branch from those it carries


class Skeleton(NamedTuple):
    """Points linked to their parents, always listed before them."""

    points: np.ndarray
    parents: np.ndarray  # rank of the parent, -1 at the foot of a stem

    def tips_carried(self):
        """Number of tips that each point carries (a tip carries itself), and which points are tips."""
        n = len(self.points)
        children = np.bincount(self.parents[self.parents >= 0], minlength=n)
        carried = np.where(children == 0, 1.0, 0.0)
        for i in range(n - 1, -1, -1):
            if self.parents[i] >= 0:
                carried[self.parents[i]] += carried[i]
        return carried, children == 0


def sow_crown(draws, count, height, radius, trunk):
    """Points to reach, in a crown that starts at the share `trunk` of the height."""
    angle = np.arange(MASSES) * 2.4 + draws.uniform(0, 1, MASSES)
    up = draws.uniform(-0.55, 0.75, MASSES)
    out = np.sqrt(1 - up * up) * draws.uniform(0.50, 0.74, MASSES)
    centres = np.c_[np.cos(angle) * out, np.sin(angle) * out, up * 0.72]
    centres[0] = 0, 0, 0.55
    mass = draws.integers(0, MASSES, count)
    size = draws.uniform(0.30, 0.50, MASSES)[mass]
    away = unit(draws.normal(size=(count, 3)))
    points = centres[mass] + away * (draws.uniform(0, 1, count) ** 0.45 * size)[:, None]
    points = points[points[:, 2] > -0.80]
    points /= np.r_[[np.percentile(np.hypot(points[:, 0], points[:, 1]), 99)] * 2, 1.0]
    low, high = points[:, 2].min(), points[:, 2].max()
    across = points[:, :2] * radius * 0.95 * (1 - 0.10 * draws.random((len(points), 1)))
    return np.c_[across, trunk * height + (points[:, 2:] - low) / (high - low) * (0.975 - trunk) * height]


def raise_stems(draws, stems, length, radius, step):
    """Skeleton of the trunk, or of the stems of a clump, `length` metres high."""
    points, parents = [], []
    spread, lean = (0.02, 0.10) if stems == 1 else (0.10, 0.55)
    for stem in range(stems):
        angle = 6.283 * stem / stems + draws.uniform(0, 1)
        place = np.array([math.cos(angle) * (spread * radius), math.sin(angle) * (spread * radius), 0.0])
        heading = unit(np.array([math.cos(angle) * lean, math.sin(angle) * lean, 1.0]))
        parent = -1
        for _ in range(max(2, int(length * 1.15 / step))):
            points.append(place)
            parents.append(parent)
            parent = len(points) - 1
            heading = unit(heading + draws.normal(0, 0.07, 3))
            place = place + heading * step
    return Skeleton(np.array(points), np.array(parents))


class Colony:
    """Points to reach, and the point of the skeleton nearest to each."""

    def __init__(self, targets, skeleton):
        self.targets = targets
        self.points, self.parents = skeleton
        self.distance = np.full(len(targets), 1e9)
        self.nearest = np.zeros(len(targets), int)
        self._look_at(0)

    def _look_at(self, first):
        """Takes into account the points of the skeleton from rank `first` on."""
        distances = np.linalg.norm(self.targets[:, None] - self.points[None, first:], axis=2)
        k = distances.argmin(1)
        distance = distances[np.arange(len(k)), k]
        closer = distance < self.distance
        self.distance[closer] = distance[closer]
        self.nearest[closer] = k[closer] + first

    def grow(self, draws, step):
        """Adds branches, one step per turn, until nothing is left to reach."""
        alive, occupied = np.ones(len(self.targets), bool), set()
        for turn in range(TURNS):
            alive &= self.distance > step * 1.7
            heard = np.flatnonzero(alive & (self.distance < step * (60 if turn < FIRST_TURNS else 13)))
            if not len(heard):
                break
            growing, of_target = np.unique(self.nearest[heard], return_inverse=True)
            pull = np.zeros((len(growing), 3))
            np.add.at(pull, of_target, unit(self.targets[heard] - self.points[self.nearest[heard]]))
            heading = unit(unit(pull) + UP * 0.10 + draws.normal(0, 0.16, pull.shape))
            places = self.points[growing] + heading * step
            cells = [tuple(cell) for cell in np.round(places / step * 2).astype(int).tolist()]
            free = np.array([cell not in occupied for cell in cells])
            occupied.update(cells)
            if not free.any():
                alive[heard[self.distance[heard] < step * 3]] = False
                continue
            first = len(self.points)
            self.points = np.vstack([self.points, places[free]])
            self.parents = np.r_[self.parents, growing[free]]
            self._look_at(first)
        return Skeleton(self.points, self.parents)


def branch_radii(carried, tips, thinnest, thickest):
    """Radius at each point: a branch is as thick as those it carries, taken together. See Skeleton.tips_carried."""
    radii = carried ** (1 / PIPE)
    radii = thinnest + radii / radii.max() * thickest
    radii[tips] = thinnest
    return radii
