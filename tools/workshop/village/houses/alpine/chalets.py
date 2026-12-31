"""Facades of the single houses of the valley: old farms, villas, chalets."""

import numpy as np

from workshop.village.houses import openings, projections
from workshop.village.houses.alpine import timber
from workshop.village.houses.alpine.front import HEADROOM, Front
from workshop.village.houses.alpine.scheme import Kind

BARN_DOOR = 2.2  # width (m)
HIGH = 1.2  # above the ground: a floor from which one would fall (m)
GALLERIES = 0.4  # share of the old houses that have some


class HouseFront(Front):
    """Windows in rows, not all alike; balconies along the gable or the sunny side; garage, barn door."""

    def __init__(self, wall, profile, scheme, floors, place, rng):
        super().__init__(wall, profile, scheme, floors, place, rng)
        self.is_old = scheme.kind == Kind.FARM
        spacing = rng.uniform(2.7, 3.6) if self.is_old else rng.uniform(2.6, 3.3)
        count = max(1, round((wall.length - 0.4) / spacing))
        self.middles = (np.arange(count) + 0.5) * wall.length / count
        self.spacing = wall.length / count
        self.balconies = {}  # floor -> (from, to)

    def draw(self):
        self.cover()
        self._place_balconies()
        for level in self.levels():
            if level == 0 and self.place.entrance:
                self._ground_floor()
                continue
            for u in self.middles:
                self._opening(u, level)
            if level in self.balconies and self.floor(level) >= self.place.shop_top:
                self._balcony(level)
        self._attic()

    # ------------------------------------------------ balconies
    def _place_balconies(self):
        if self.place.spans is not None:
            self._surveyed_balconies()
            return
        wall, draws = self.wall, self.rng.random(3)
        looked_at = self.place.sunny or self.place.front
        share = GALLERIES if self.is_old else 0.85 if self.is_gable else 0.5
        if wall.length < 4.5 or not looked_at or draws[0] > share or not self.scheme.balconies:
            return
        length = wall.length
        whole = draws[1] < (0.75 if self.is_gable else 0.45)
        u0, u1 = (
            (0.15, length - 0.15) if whole else (length * 0.5, length - 0.3) if draws[2] < 0.5 else (0.3, length * 0.5)
        )
        for level in self.levels():
            v = self.floor(level)
            if v - self.place.ground_at(length / 2, length / 2 - 0.2) < HIGH:
                continue
            a, b = self._under_gable(u0, u1, v)
            if b - a > 1.8:
                self.balconies[level] = (a, b)

    def _surveyed_balconies(self):
        """Where BD TOPO has them: the widest one of each floor."""
        for level in self.levels():
            v = self.floor(level)
            found = []
            for start, end, _, height in self.place.spans:
                u0, u1 = max(start, 0.1), min(end, self.wall.length - 0.1)
                above_ground = v - self.place.ground_at((u0 + u1) / 2, (u1 - u0) / 2)
                if above_ground >= HIGH and above_ground < height + 0.5:
                    found.append(self._under_gable(u0, u1, v))
            widest = max(found, key=lambda ends: ends[1] - ends[0], default=(0, 0))
            if widest[1] - widest[0] > 1.0:
                self.balconies[level] = widest

    def _under_gable(self, u0, u1, v):
        """Part of the balcony where one can stand."""
        places = np.linspace(u0, u1, 25)
        high = [u for u in places if self.profile.height(u) > v + HEADROOM - 0.3 and self.place.is_open(u, v)]
        return (high[0], high[-1]) if high else (0, 0)

    def _balcony(self, level):
        scheme, v, (u0, u1) = self.scheme, self.floor(level), self.balconies[level]
        depths = [span.depth for span in self.place.spans or () if span.start < u1 and span.end > u0]
        depth = self.reach(u0, u1, v, max(depths, default=scheme.depth))
        if depth < 0.45:
            return
        timber.balcony(self.wall, (u0, u1), v, depth, scheme)
        if not scheme.posts or u1 - u0 < 3:
            return
        ground = self.place.ground_at((u0 + u1) / 2, 1.0) - 0.8
        below = level - 1 in self.balconies
        places = np.linspace(u0 + 0.12, u1 - 0.12, max(2, round((u1 - u0) / 3.6) + 1))
        timber.posts(self.wall, places, (v - self.storey if below else ground, v - 0.1), depth, scheme.wood)
        if level + 1 not in self.balconies:
            timber.posts_to_roof(self.wall, places, v, depth, scheme.wood, self.place.roof_at)

    # ------------------------------------------------ openings
    def _opening(self, u, level):
        u0, u1 = self.balconies.get(level, (0, 0))
        draw = self.rng.random()
        if u0 < u - 0.6 and u + 0.6 < u1 and draw < 0.62:
            width = 0.95 if self.is_old else 1.5 if self.spacing > 2.4 else 1.1
            if self.french_window(u, level, width):
                return
        if level < 0 and draw < 0.4 and self.spacing > 2.7 and self.garage(u, level):
            return
        if self.is_old:
            self._old_window(u, level, draw)
        elif draw > 0.93:
            return
        elif draw < 0.14:
            self.window(u, level, 0.65, 0.85)
        elif level == 0 and self.place.sunny and draw < 0.4 and self.spacing > 2.5:
            self.french_window(u, level, 1.9)
        else:
            self.window(u, level, 1.1 if self.spacing > 2.4 else 0.85, 1.2)

    def _old_window(self, u, level, draw):
        """Small, not quite in line; blind walls here and there."""
        if draw > (0.72 if level == 0 else 0.88):
            return
        u += self.rng.uniform(-0.25, 0.25)
        width = 0.62 if draw < 0.2 else 0.85
        self.window(u, level, width, 0.75 if draw < 0.2 else 1.12)

    def _ground_floor(self):
        """The door, then a garage or the arched door of a barn."""
        rng, count = self.rng, len(self.middles)
        door = int(rng.integers(count))
        other = (door + 1 + int(rng.integers(count - 1))) % count if count > 1 else -1
        for k, u in enumerate(self.middles):
            if k == door and self.door(u):
                if rng.random() < 0.35:
                    projections.canopy(self.wall, u - 1.0, self.first + 2.45, 2.0, 1.1, 0.4)
            elif k == other and self._large_door(u):
                continue
            else:
                self._opening(u, 0)

    def _large_door(self, u):
        if self.spacing < 2.9 or self.rng.random() > 0.5:
            return False
        if not self.is_old:
            return self.garage(u, 0)
        v = max(self.first, self.place.ground_at(u, BARN_DOOR / 2))
        half = BARN_DOOR / 2
        if v > self.first + 0.5 or not self.fits(u - half, u + half, v, v + 2.3, step=0.3):
            return False
        openings.arched_door(self.wall, u - half, v, BARN_DOOR, 2.3)
        return True

    def _attic(self):
        """At the top of a gable: panes under the roof of the modern ones, a small window in the others."""
        wall, profile = self.wall, self.profile
        if not self.is_gable or wall.length < 5:
            return
        peak = float(np.clip(profile.places[int(np.argmax(profile.heights))], 0.5, wall.length - 0.5))
        if self.scheme.kind == Kind.CHALET and self.rng.random() < 0.3 and self._glazed_gable(peak):
            return
        v = self.floor(max(self.levels(), default=-1) + 1)
        if v - self.first > 2 and self.fits(peak - 0.35, peak + 0.35, v, v + 0.95):
            openings.window(wall, peak - 0.3, v + 0.15, 0.6, 0.7)

    def _glazed_gable(self, peak):
        v, half = self.floor(max(self.levels(), default=0) + 1) + 0.1, 1.7
        height = self.profile.height
        if v < 2.5 or not self.fits(peak - half, peak + half, v, v + 0.5):
            return False
        top = [height(u) - 0.4 for u in (peak + half, peak, peak - half)]
        corners = [[peak - half, v], [peak + half, v], [peak + half, top[0]], [peak, top[1]], [peak - half, top[2]]]
        openings.glazing(self.wall, np.array(corners))
        return True
