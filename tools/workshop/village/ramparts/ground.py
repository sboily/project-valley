"""The ground of a walled town: the laser survey at 50 cm, with a clean step at each wall."""

import numpy as np
import shapely
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

from workshop.shapes.polylines import runs
from workshop.village.ramparts.walls import CREST, FOOT, barrier, footprint, read_walls

REACH, BLEND = 20.0, 8.0  # from a wall, the close survey is used up to there, and gives way to the 2 m one before (m)


def raise_ramparts(folder, laser, away_from, streets):
    """The ramparts of a town, open where a street goes through."""
    survey = CloseSurvey(laser)
    return Ramparts(survey, read_walls(folder, survey, away_from, streets))


class CloseSurvey:
    """Altitudes every 50 cm. laser: see village/survey.py."""

    def __init__(self, laser):
        self.laser = laser

    def __call__(self, x, y, layer="ground"):
        places = [(self.laser.north - y) * 2 - 0.5, (x - self.laser.west) * 2 - 0.5]
        return map_coordinates(getattr(self.laser, layer), places, order=1, mode="nearest").astype(float)


class WalledGround:
    """The survey rounds the walls off: beside them, the ground is read where it is flat again."""

    def __init__(self, survey, walls):
        self.survey = survey
        holding = [(wall, wall.high != 0) for wall in walls]
        self.points = np.vstack([wall.line[held] for wall, held in holding])
        left = np.vstack([wall.left[held] for wall, held in holding])
        self.left = left / np.hypot(*left.T)[:, None]
        self.high = np.concatenate([wall.high[held] for wall, held in holding])
        self.tree = cKDTree(self.points)

    def distance(self, places, reach):
        """To the nearest wall that holds the ground, or infinity beyond `reach`."""
        return self.tree.query(places, distance_upper_bound=reach)[0]

    def __call__(self, x, y):
        places = np.c_[x, y].astype(float)
        distance, k = self.tree.query(places, distance_upper_bound=FOOT)
        near = np.flatnonzero(np.isfinite(distance))
        k, away = k[near], places[near] - self.points[k[near]]
        across = (away * self.left[k]).sum(1)
        side = np.where(across >= 0, 1, -1)
        clear = np.where(side == self.high[k], CREST, FOOT)
        # straight away from the wall when standing on it, or beside it between two of its points
        distance = distance[near]
        beyond_the_end = np.abs(across) < distance * 0.6
        direction = np.where(
            beyond_the_end[:, None], away / np.maximum(distance, 1e-6)[:, None], self.left[k] * side[:, None]
        )
        pushed = np.maximum(clear - np.where(beyond_the_end, distance, np.abs(across)), 0)
        places[near] += direction * pushed[:, None]
        return self.survey(*places.T)


class Ramparts:
    """The walls of a town and what they change to the ground around them."""

    def __init__(self, survey, walls):
        self.walls, self.barrier, self.footprint = walls, barrier(walls), footprint(walls)
        self.survey, self.ground = survey, WalledGround(survey, walls)
        self.around = shapely.box(*self.barrier.bounds).buffer(12)
        self.barrier_tree = shapely.STRtree(self.barrier.geoms)
        shapely.prepare(self.around)

    def refine(self, x, y, altitude):
        """Altitudes of the 2 m survey, replaced by those of the close one around the walls."""
        share = np.clip((REACH - self.ground.distance(np.c_[x, y], REACH)) / BLEND, 0, 1)
        inside = np.flatnonzero(share > 0)
        if len(inside):
            altitude = altitude.copy()
            t = share[inside]
            altitude[inside] = altitude[inside] * (1 - t) + self.ground(x[inside], y[inside]) * t
        return altitude

    def near(self, places):
        return shapely.contains_xy(self.around, *places.T)

    def find_gate_altitudes(self):
        """Once the profile of the streets is known."""
        for wall in self.walls:
            for gate in wall.gates:
                middle = wall.line[gate.first : gate.last + 1].mean(0)
                points = gate.street.points[:, :2]
                gate.altitude = float(gate.street.altitude[np.hypot(*(points - middle).T).argmin()])

    def terrain_lines(self, ground):
        """[(places, altitudes)]: the ground at the foot and at the top of each wall, hidden inside it."""
        lines = []
        for wall in self.walls:
            held = wall.high != 0
            for gate in wall.gates:
                if gate.street.level == 0:
                    held[gate.first + 1 : gate.last] = False
            for side in (1, -1):
                inside, outside = (wall.face(side, wall.foot, out) for out in (-0.25, 0.12))
                altitude = ground(*outside.T)
                lines += [(inside[a:b], altitude[a:b]) for a, b in runs(held)]
        return lines

    def apart(self, places, others):
        """Whether a wall stands between each place and the other one."""
        result = np.zeros(len(places), bool)
        half = np.hypot(*(others - places).T) / 2
        close = np.flatnonzero(self.ground.distance((places + others) / 2, half.max(initial=0) + 1) < half + 1)
        lines = shapely.linestrings(np.stack([places[close], others[close]], 1))
        result[close[self.barrier_tree.query(lines, "intersects")[0]]] = True
        return result
