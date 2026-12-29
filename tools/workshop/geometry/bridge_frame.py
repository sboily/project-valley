"""What every bridge has, whatever it is built of: its axis, its parapets, its solid ends that hold back the banks.

Places are given by the distance d from its start, the offset to the left of its axis and the height above its road (m).
"""

from collections.abc import Callable
from copy import copy
from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely

from workshop.shapes.polylines import distances_along, runs, tangents, to_the_left

EDGE = 0.5  # from the edge of the road to the outer face of the bridge (m)
LOWEST_ROOM = 1.7  # height from which the bridge leaves a passage under it, instead of a wall (m)
MOST_FILLED = 0.35  # share of the length that each solid end may take
BURIED = 1.2  # how deep the walls go into the ground (m)
DEEPEST = 60.0  # m
BEFORE_ROAD = 1.2  # from a solid end to a road that passes under the bridge (m)
PICTURE = 3.2  # side of the images of stone and of concrete (m)


@dataclass
class OtherRoads:
    """Roads around a bridge: a parapet must not bar those of its level, nor a pier stand on those below."""

    footprint: shapely.Geometry
    altitude: Callable  # (x, y) -> altitude of the road

    def at_same_level(self, places, altitude):
        return self._where(places, altitude, lambda above: np.abs(above) < 1.8)

    def below(self, places, altitude):
        return self._where(places, altitude, lambda above: above > 1.8)

    def _where(self, places, altitude, condition):
        found = shapely.contains_xy(self.footprint, *places.T)
        if found.any():
            altitude = np.broadcast_to(altitude, len(places))
            found[found] = condition(altitude[found] - self.altitude(*places[found].T))
        return found


class Deck(NamedTuple):
    """What a bridge carries: one value every metre along its axis."""

    axis: np.ndarray  # (n, 2)
    altitude: np.ndarray  # of the road (m)
    half_width: np.ndarray  # of the road (m)
    soil: Callable  # (x, y) -> altitude of the ground
    footway: float = 0.0  # width of the pavement on each side of the road (m)


class BridgeFrame:
    material = "concrete"

    def __init__(self, facets, deck, others):
        self.facets, self.deck, self.others = facets, deck, others
        self.count = len(deck.axis)
        self.tangent = tangents(deck.axis)
        self.left = to_the_left(self.tangent)
        self.done = distances_along(deck.axis)
        self.length = self.done[-1]
        self.half_width = float(deck.half_width.max())  # offsets are those of the bridge at its widest: see `place`
        self.edge = self.half_width + deck.footway  # of what people walk or drive on
        self.outside = self.edge + EDGE
        across = np.linspace(-self.outside, self.outside, 7)  # a road can pass askew under one side only
        below = [others.below(deck.axis + self.left * offset, deck.altitude) for offset in across]
        self.over_road = np.any(below, axis=0)
        self.room = {side: self._room(side * self.outside) for side in (1, 0, -1)}  # height above the ground
        self.start, self.end = self._opening()
        self.parapets = {side: self._closed_parts(side) for side in (1, -1)}

    def tinted(self, tint):
        """The same bridge, for what will be of this colour."""
        painted = copy(self)
        painted.facets = self.facets.tinted(tint)
        return painted

    # ------------------------------------------------ places
    def _room(self, offset):
        return np.clip(self.deck.altitude - self.deck.soil(*(self.deck.axis + self.left * offset).T), 0.3, DEEPEST)

    def along(self, values, d):
        """Values given every metre, read d metres from the start."""
        return np.interp(d, self.done, values)

    def place(self, d, offset, height):
        """Points of the bridge, one per value of d; Lambert-93."""
        d, offset, height = np.broadcast_arrays(np.asarray(d, float), offset, height)
        offset = self._squeezed(offset, self.along(self.deck.half_width, d))
        x, y = (self.along(self.deck.axis[:, k], d) + self.along(self.left[:, k], d) * offset for k in (0, 1))
        return np.stack([x, y, self.along(self.deck.altitude, d) + height], -1)

    def _squeezed(self, offset, half_width):
        """Real offset where the road is narrower: the bridge follows its edges, without any gap for the wheels."""
        share = np.minimum(np.abs(offset) / self.half_width, 1)
        return offset - np.sign(offset) * share * (self.half_width - half_width)

    def stations(self, start, end):
        """Every metre from one place to another, both included."""
        inside = self.done[(self.done > start + 0.05) & (self.done < end - 0.05)]
        return np.r_[start, inside, end]

    def _opening(self):
        """Where the passage under the bridge starts and ends: between them and the banks, solid walls."""
        room = np.minimum.reduce(list(self.room.values()))
        wanted = min(LOWEST_ROOM, 0.55 * room.max())
        open_part = np.flatnonzero(room > wanted)
        start, end = self.done[open_part[0]], self.done[open_part[-1]]
        most = self.length * MOST_FILLED
        start, end = min(start, most), max(end, self.length - most)
        if self.over_road.any():
            under = self.done[self.over_road]
            start, end = min(start, under[0] - BEFORE_ROAD), max(end, under[-1] + BEFORE_ROAD)
        return max(start, 0.4), min(end, self.length - 0.4)

    def _closed_parts(self, side):
        """Pairs of places between which nothing joins the bridge on that side: there, a parapet."""
        edge = self._squeezed(side * self.edge, self.deck.half_width)
        beside = [self.deck.axis + self.left * (edge + side * away)[:, None] for away in (0.3, 1.0)]
        joined = np.any([self.others.at_same_level(line, self.deck.altitude) for line in beside], axis=0)
        return [(self.done[a], self.done[b - 1]) for a, b in runs(~joined) if b - a > 1]

    # ------------------------------------------------ surfaces
    def sheet(self, material, low, high, uv, towards):
        """Surface stretched between two lines of points, seen from the side `towards` (vectors); uv: of both lines."""
        a, b, c, d = low[:-1], low[1:], high[1:], high[:-1]
        normal = np.cross(b - a, c - a) + np.cross(c - a, d - a)
        turned = (normal * np.broadcast_to(towards, (len(low), 3))[:-1]).sum(1) < 0
        corners, places = np.stack([a, b, c, d], 1), np.stack([uv[0][:-1], uv[0][1:], uv[1][1:], uv[1][:-1]], 1)
        corners[turned], places[turned] = corners[turned][:, ::-1], places[turned][:, ::-1]
        self.facets.quads(material, *np.moveaxis(corners, 1, 0), places)

    def sideways(self, d, side):
        return np.c_[[self.along(self.left[:, k], d) * side for k in (0, 1)]].T @ np.eye(2, 3)

    def wall(self, d, offset, bottom, top, side, material=None):
        """Upright surface that follows the bridge, seen from its left (side = 1) or from its right (-1)."""
        d = np.asarray(d, float)
        bottom, top = np.broadcast_to(bottom, len(d)), np.broadcast_to(top, len(d))
        uv = [np.c_[d, height] / PICTURE for height in (bottom, top)]
        low, high = self.place(d, offset, bottom), self.place(d, offset, top)
        self.sheet(material or self.material, low, high, uv, self.sideways(d, side))

    def flat(self, d, inner, outer, upwards, material=None):
        """Surface between two (offset, height) lines, seen from above or from below."""
        d = np.asarray(d, float)
        lines = [self.place(d, *line) for line in (inner, outer)]
        uv = [np.c_[d, np.broadcast_to(line[0], len(d))] / PICTURE for line in (inner, outer)]
        self.sheet(material or self.material, *lines, uv, (0, 0, 1 if upwards else -1))

    def crosswise(self, d, offsets, bottom, top, forwards, material=None):
        """Upright surface across the bridge, seen from further along it (forwards) or from nearer its start.

        bottom: one height per offset.
        """
        offsets = np.asarray(offsets, float)
        bottom, top = np.broadcast_to(bottom, len(offsets)), np.broadcast_to(top, len(offsets))
        ahead = np.array([self.along(self.tangent[:, k], d) for k in (0, 1)] + [0.0]) * (1 if forwards else -1)
        lines = [self.place(np.full(len(offsets), d), offsets, height) for height in (bottom, top)]
        self.sheet(material or self.material, *lines, [np.c_[offsets, h] / PICTURE for h in (bottom, top)], ahead)

    # ------------------------------------------------ solid ends
    def foot(self, d, side):
        """Height of the foot of a wall, in the ground of that side of the bridge (0: of its axis)."""
        return -(self.along(self.room[side], d) + BURIED)

    def build_ends(self, top, offset):
        """Walls that carry both ends of the bridge up to the height `top`, and face each other under it."""
        offsets = np.array([-1.0, 0.0, 1.0]) * offset
        for start, end, face, forwards in (
            (0.0, self.start, self.start, True),
            (self.end, self.length, self.end, False),
        ):
            for side in (1, -1):
                d = self.stations(start, end)
                self.wall(d, side * offset, self.foot(d, side), top, side)
            ahead = np.clip(face + np.array([0.0, 1.5, 3.0]) * (1 if forwards else -1), 0, self.length)
            deepest = [min(self.foot(d, side) for d in ahead) for side in (-1, 0, 1)]
            self.crosswise(face, offsets, deepest, top, forwards)
        for d, forwards in ((0.0, False), (self.length, True)):  # what shows where the bank is lower than the road
            self.crosswise(d, offsets, [self.foot(d, side) for side in (-1, 0, 1)], -0.1, forwards)
