"""What the facades of the valley share: floors at the same level all around a building, and openings that fit."""

from collections.abc import Callable
from typing import NamedTuple

import numpy as np

from workshop.village.drawing.colours import STONE, linear
from workshop.village.houses import openings
from workshop.village.houses.alpine.scheme import Kind

LINTEL = 2.12  # height of the top of the openings above their floor (m)
HEADROOM = 2.35  # under the roof, for somebody to stand there (m)
STONES = [linear(code) for code in ("9a8f7e", "a79b87", "8c8578", "b3a68f")]
FRIEZE_FROM = 6.0  # height of the walls that have boards under the roof (m)
ROLLER = linear("d8d4ca")


class Floors(NamedTuple):
    """Those of a building."""

    altitude: float  # of the ground floor
    storey: float  # height of each one (m)
    count: int  # from the ground floor to the eaves

    @classmethod
    def of(cls, altitude, eaves, written):
        """eaves: height of the walls (m); written: storeys in BD TOPO, 0 or None when unknown."""
        count = max(1, round(eaves / 2.75))
        if written and abs(written - count) == 1 and 2.45 < eaves / written < 3.2:
            count = written
        return cls(altitude, float(np.clip(eaves / count, 2.5, 3.05)), count)


class Place(NamedTuple):
    """What surrounds a wall."""

    is_open: Callable  # (u, height) no neighbour against the wall there, above this height
    is_free: Callable  # (u, distance) nor in front of it at this distance
    ground_at: Callable  # (u, half width) highest ground in front of an opening, in the frame of the wall
    sunny: bool
    front: bool  # it looks at the road
    entrance: bool
    roof_at: Callable  # (u, distance) height of the underside of the roof out there, or None without any
    spans: tuple | None = None  # where the balconies are, see galleries.py; None when nobody knows
    shop_top: float = -np.inf  # keep balcony floors above the sign of a shop


class Front:
    """One wall."""

    def __init__(self, wall, profile, scheme, floors, place, rng):
        self.wall, self.profile, self.scheme, self.place, self.rng = wall, profile, scheme, place, rng
        self.storey = floors.storey
        self.first = floors.altitude - wall.base
        ends = np.linspace(0.1, wall.length - 0.1, 9)
        self.eave = min(profile.height(ends[0]), profile.height(ends[-1]))
        self.top = max(profile.height(u) for u in ends)
        self.lowest = min(place.ground_at(u, 0.3) for u in ends)
        self.is_gable = self.top > self.eave + 1.0
        self.taken = []  # (left, right, bottom, top) of the openings

    def floor(self, level):
        return self.first + level * self.storey

    def levels(self):
        """Numbers of the floors that show, 0 for the ground floor."""
        low = int(np.ceil((self.lowest - 0.4 - self.first) / self.storey))
        high = int(np.floor((self.top - HEADROOM - self.first) / self.storey))
        return range(max(low, -3), high + 1)

    def under_roof(self, u0, u1):
        height = self.profile.height
        return min(height(max(u0, 0.0)), height((u0 + u1) / 2), height(min(u1, self.wall.length)))

    def fits(self, u0, u1, low, high, step=0.12):
        """Whether an opening holds there: in the wall, under the roof, above the ground, with nothing against it."""
        if u0 < 0.05 or u1 > self.wall.length - 0.05 or self.under_roof(u0, u1) < high + 0.12:
            return False
        middle, half = (u0 + u1) / 2, (u1 - u0) / 2
        return self.place.ground_at(middle, half) < low + step and all(
            self.place.is_open(u, low) for u in (u0, middle, u1)
        )

    # ------------------------------------------------ covering
    def cover(self):
        """Boards and stone base, before the openings."""
        wall, scheme, outline = self.wall, self.scheme, self.profile.outline
        low = self.floor(scheme.clad) - 0.16
        if low < self.top - 0.4:
            wall.clad(0, low, wall.length, 60, "v_wood", scheme.wood, outline, joined=True)
        if scheme.kind == Kind.PLAIN and not self.is_gable and self.eave > FRIEZE_FROM:
            wall.clad(0, self.eave - 0.75, wall.length, 60, "v_wood", scheme.wood, outline, joined=True)
        if scheme.stone:
            top = min(scheme.stone + min(self.first, 0), self.top - 0.5)
            colour = STONES[int(wall.seed * 7) % len(STONES)] if scheme.walls.material != "v_stone" else STONE
            if top > -0.6:
                wall.clad(0, -60, wall.length, 60 + min(top, low), "v_stone", colour, outline, joined=True)

    # ------------------------------------------------ openings
    def dormer_window(self, u, dormer):
        """In the part of the wall that goes up into a dormer, unless a floor already has its windows there."""
        opening = dormer.opening(self.wall.base + self.eave - 1.2)
        if not opening:
            return
        width, bottom, height = opening
        v = bottom - self.wall.base
        low, high = v - 0.35, v + height + 0.1
        taken = any(a < u + width / 2 and b > u - width / 2 and c < high and d > low for a, b, c, d in self.taken)
        if not taken and self.fits(u - width / 2, u + width / 2, low, v + height - 0.1):
            openings.window(self.wall, u - width / 2, v, width, height)

    def window(self, middle, level, width=1.1, height=1.2, sill=None):
        """False when it does not fit."""
        v = self.floor(level) + (LINTEL - height if sill is None else sill)
        u0, u1 = middle - width / 2, middle + width / 2
        if not self.fits(u0, u1, v - 0.3, v + height):
            return False
        self.taken.append((u0, u1, v, v + height))
        wall, draw = self.wall, self.rng.random()
        with_shutters = self.rng.random() < self.scheme.shutters
        room = self.fits(u0 - width / 2 - 0.08, u1 + width / 2 + 0.08, v - 0.3, v + height)
        on_boards = v > self.floor(self.scheme.clad) - 0.2  # closed shutters would not show there
        if with_shutters and draw < 0.2 and not on_boards:
            openings.closed_shutters(wall, u0, v, width, height)
            return True
        is_dark = self.scheme.kind == Kind.DARK
        if is_dark:
            wall.sill = self.scheme.wood
        openings.window(wall, u0, v, width, height, with_shutters and room and width < 1.7)
        if not (with_shutters or is_dark) and draw < 0.35 and wall.detailed:
            self._roller_blind(u0, v, width, height, draw)
        return True

    def _roller_blind(self, u, v, width, height, draw):
        """Half lowered."""
        low = v + height * (0.25 + draw * 1.6)
        self.wall.face("v_plaster", (u + 0.03, u + width - 0.03), (low, v + height), -0.1, ROLLER)

    def french_window(self, middle, level, width=1.7):
        v = self.floor(level) + 0.03
        if not self.fits(middle - width / 2, middle + width / 2, v, v + LINTEL, step=0.2):
            return False
        self.taken.append((middle - width / 2, middle + width / 2, v, v + LINTEL))
        openings.french_window(self.wall, middle - width / 2, v, width, LINTEL - 0.03)
        return True

    def door(self, middle, width=1.0):
        """On the ground, wherever it is in front of the wall."""
        v = max(self.place.ground_at(middle, width / 2 + 0.1), self.first)
        if self.under_roof(middle - width / 2, middle + width / 2) < v + 2.3 or not self.place.is_open(middle, v):
            return False
        openings.door(self.wall, middle - width / 2, v, width, 2.1, glazed=self.rng.random() < 0.4)
        return True

    def garage(self, middle, level, width=2.5):
        v = max(self.floor(level), self.place.ground_at(middle, width / 2))
        half = width / 2
        if v > self.floor(level) + 0.4 or not self.fits(middle - half, middle + half, v, v + 2.1, step=0.3):
            return False
        openings.garage(self.wall, middle - half, v, width, 2.1)
        return True

    def reach(self, u0, u1, v, wanted):
        """Depth that a balcony may have there."""
        while wanted > 0.6 and not all(self.place.is_free(u, wanted + 0.4) for u in (u0, (u0 + u1) / 2, u1)):
            wanted -= 0.3
        return self.wall.reach(u0, u1, wanted, v - 0.4)
