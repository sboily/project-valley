"""Walls of the buildings: windows wherever the ground leaves room for them, plain wall below, a door on the road side.

The storeys are level all around a building while the ground is not: on a slope, the lowest windows of the uphill side
belong to a higher storey than those of the downhill side.
"""

from typing import NamedTuple

import numpy as np

from workshop.shapes.facets import box

STOREY = 3.0  # m
BAY = 3.2  # width of a wall that carries one window (m)
NARROWEST = 1.9  # of the walls that carry windows (m)
PICTURE = 12.8, 12.0  # what the image of a facade shows: four bays and four storeys (m)
AROUND_WINDOW = 0.9  # the ground is looked at as far as this on each side of the middle of a window (m)
BEFORE_WALL = 0.3  # and at this distance from the wall (m)
STRETCH = 1.5  # the plain parts of the image may be stretched as much as this near the road
DOOR_WIDTH, DOOR_HEIGHT = 0.98, 2.08  # m
OVER_DOOR = 1.55  # from the threshold to the floor of the first window above a door (m)
DOOR_TINTS = ((0.34, 0.22, 0.13), (0.46, 0.32, 0.2), (0.16, 0.25, 0.2), (0.2, 0.27, 0.36), (0.62, 0.6, 0.56))
STONE = np.array([0.82, 0.79, 0.73])


class Part(NamedTuple):
    """Rectangle of the image of a facade, in metres from its lower left corner."""

    left: float
    right: float
    bottom: float
    top: float

    def uv(self, across, up):
        """Texture coordinates of places given by shares, 0 to 1, of its width and of its height."""
        x, y = self.left + (self.right - self.left) * across, self.bottom + (self.top - self.bottom) * up
        return np.stack([x / PICTURE[0], y / PICTURE[1]], -1)


class Facade(NamedTuple):
    """What can be taken from an image, see workshop/blender/facades.py."""

    plain: Part  # wall without any window
    gable: Part  # the same, high up
    sunk: float  # how deep the ground may be above a floor without reaching its windows (m)


FACADES = {
    "facade_house": Facade(Part(0, 12.8, 0.04, 0.8), Part(0, 12.8, 3.04, 3.8), 0.45),
    "facade_chalet": Facade(Part(0, 12.8, 0.04, 0.84), Part(0, 12.8, 3.06, 3.84), 0.45),
    "facade_old": Facade(Part(2.4, 4.0, 0.04, 2.7), Part(2.4, 4.0, 3.04, 5.7), 0.2),
    "facade_modern": Facade(Part(3.3, 6.3, 0.14, 0.78), Part(3.3, 6.3, 3.14, 3.78), 0.1),
}
UNIT = np.array([[0, 0], [1, 0], [1, 1], [0, 1]])  # corners of a quadrilateral, as shares


class Walls:
    """Walls of one building, up to the same altitude."""

    def __init__(self, building, corners, top, material):
        self.building, self.top, self.material = building, top, material
        self.facade = FACADES[material]
        self.start = corners
        way = np.roll(corners, -1, 0) - corners
        self.length = np.hypot(*way.T)
        self.along = way / np.maximum(self.length, 1e-6)[:, None]
        self.outwards = np.c_[self.along[:, 1], -self.along[:, 0]]
        bays = np.where(self.length < NARROWEST, 0, np.maximum(1, np.round(self.length / BAY))).astype(int)
        self.wall = np.repeat(np.arange(len(corners)), bays)  # of each bay
        self.rank = np.arange(len(self.wall)) - np.repeat(np.cumsum(bays) - bays, bays)
        self.width = (self.length / np.maximum(bays, 1))[self.wall]
        self.soil = self._soil()
        self.base, self.storeys = self._levels()
        self.storey = (top - self.base) / self.storeys
        self.lowest = self._first_storey(self.base, self.storey)  # with a window, in each bay
        self.door = None  # its bay

    def _soil(self):
        """Highest ground in front of each window."""
        if not len(self.wall):
            return np.zeros(0)
        middle = (self.rank + 0.5) * self.width
        places = [self._place(self.wall, middle + away, BEFORE_WALL) for away in (-AROUND_WINDOW, 0, AROUND_WINDOW)]
        return self.building.soil(*np.vstack(places).T).reshape(3, -1).max(0)

    def _place(self, wall, along, before):
        return self.start[wall] + self.along[wall] * np.reshape(along, (-1, 1)) + self.outwards[wall] * before

    def _first_storey(self, base, storey):
        return np.ceil(np.maximum(self.soil - self.facade.sunk - base, 0) / storey - 1e-6).astype(int)

    def _levels(self):
        """Altitude of the lowest floor and number of storeys: those that leave the least wall without windows."""
        choices = []
        lowest = self.soil.min(initial=self.building.ground)
        for base in lowest + np.arange(0, STOREY, 0.5):
            storeys = max(1, round((self.top - base) / STOREY))
            storey = (self.top - base) / storeys
            if storey < 0.8 * STOREY and choices:
                continue
            first = self._first_storey(base, storey)
            plain = np.where(first < storeys, base + first * storey - self.soil, self.top - self.soil + STOREY)
            cost = np.maximum(plain, 0).mean() if len(plain) else 0.0
            choices.append((cost + 0.2 * abs(storey - STOREY), base, storeys))
        return min(choices)[1:]

    def _place_door(self):
        """In the bay nearest to the road; the windows start higher there."""
        wide = self.length[self.wall] > 3.4
        if self.building.front is None or not wide.any():
            return
        middle = (self.rank + 0.5) * self.width
        away = np.hypot(*(self._place(self.wall, middle, 2.0) - self.building.front).T)
        self.door = bay = int(np.argmin(np.where(wide, away, np.inf)))
        self.lowest[bay] = max(
            self.lowest[bay], int(np.ceil((self.soil[bay] + OVER_DOOR - self.base) / self.storey - 1e-6))
        )

    # ------------------------------------------------ drawing
    def draw(self, facets, tint, shifts):
        """shifts: first bay of the image shown by each wall (0 to 3)."""
        if not self.building.plain:
            self._place_door()
        for wall, length in enumerate(self.length):
            bays = np.flatnonzero(self.wall == wall)
            if not len(bays):
                self._fill(facets, wall, (0.0, length), self.top, tint)
                continue
            width, lowest = self.width[bays[0]], np.minimum(self.lowest[bays], self.storeys)
            for run in np.split(np.arange(len(bays)), np.flatnonzero(np.diff(lowest)) + 1):
                first, last, storey = run[0], run[-1] + 1, lowest[run[0]]
                ends, floor = (first * width, last * width), self.base + storey * self.storey
                self._fill(facets, wall, ends, floor, tint)
                if storey < self.storeys:
                    left, right = BAY * (shifts[wall] + first), BAY * (shifts[wall] + last)
                    windows = Part(left, right, STOREY * storey, STOREY * self.storeys)
                    self._quads(facets, wall, UNIT[None], windows.uv(*UNIT.T)[None], (*ends, floor, self.top), tint)

    def _quads(self, facets, wall, cells, uv, frame, tint):
        """cells: (n, 4, 2), corners given by shares of the frame: from and to along the wall, bottom and top."""
        left, right, bottom, top = frame
        along, up = left + (right - left) * cells[..., 0], bottom + (top - bottom) * cells[..., 1]
        corners = np.concatenate([self.start[wall] + self.along[wall] * along[..., None], up[..., None]], -1)
        facets.quads(self.material, *np.moveaxis(corners, 1, 0), uv, tint)

    def _fill(self, facets, wall, ends, top, tint):
        """Wall without windows from its buried foot up to the altitude `top`: the plain part of the image, repeated in
        a mirror so as to show no seam."""
        bottom, plain = self.building.foot, self.facade.plain
        size = np.array([ends[1] - ends[0], top - bottom])
        if size.min() < 0.02:
            return
        part = np.array([plain.right - plain.left, plain.top - plain.bottom])
        shares = size / part
        count = np.maximum(1, np.ceil(shares / STRETCH)).astype(int)
        if self.building.plain:
            count[:] = 1
        cell = np.stack(np.meshgrid(*(np.arange(n) for n in count)), -1).reshape(-1, 1, 2)
        mirrored = np.where(cell % 2, 1 - UNIT, UNIT)
        uv = plain.uv(*np.moveaxis(mirrored * np.minimum(shares / count, 1), -1, 0))
        self._quads(facets, wall, (cell + UNIT) / count, uv, (*ends, bottom, top), tint)

    def add_door(self, facets, draws):
        """Leaf, lintel and step of the door."""
        if self.door is None:
            return
        wall, middle = self.wall[self.door], (self.rank[self.door] + 0.5) * self.width[self.door]
        along, floor = self.along[wall], self._threshold(wall, middle)
        if floor + DOOR_HEIGHT + 0.2 > self.top:
            return

        leaf = np.array(DOOR_TINTS[draws.integers(len(DOOR_TINTS))])
        half, head, jamb = DOOR_WIDTH / 2, floor + DOOR_HEIGHT, DOOR_WIDTH / 2 + 0.08
        # tint, place along the wall and before it, half length, half width, bottom, top
        for tint, shift, before, *size in (
            (leaf, 0.0, 0.0, half, 0.05, floor, head),
            (STONE, 0.0, 0.0, half + 0.16, 0.09, head, head + 0.18),
            (STONE, -jamb, 0.0, 0.08, 0.09, floor, head),
            (STONE, jamb, 0.0, 0.08, 0.09, floor, head),
            (STONE, 0.0, 0.3, half + 0.2, 0.3, floor - 1.0, floor),
        ):
            box(facets.tinted(tint), "kerb", self._place([wall], middle + shift, before)[0], along, *size)

    def _threshold(self, wall, middle):
        """A little above the ground in front of the door."""
        places = [self._place([wall], middle + away, 0.6)[0] for away in (-0.5, 0, 0.5)]
        return float(self.building.soil(*np.array(places).T).max()) + 0.12

    def draw_gables(self, facets, roof, corners, tint):
        """What closes the walls between the eaves and the roof; corners: the outline, with the ends of the ridge."""
        following = np.roll(corners, -1, 0)
        a, b = (np.maximum(roof.altitude(places), roof.eaves) for places in (corners, following))
        for start, end, left, right in zip(corners, following, a, b, strict=True):
            tallest = max(left, right) - roof.eaves
            if tallest < 0.02:
                continue
            low = np.array([[*start, roof.eaves], [*end, roof.eaves]])
            across = min(np.hypot(*(end - start)) / (self.facade.gable.right - self.facade.gable.left), 1)
            up = np.array([0, 0, right - roof.eaves, left - roof.eaves]) / roof.rise
            uv = self.facade.gable.uv(np.array([0, across, across, 0]), up)
            facets.quads(self.material, low[0], low[1], [*end, right], [*start, left], uv, tint)
