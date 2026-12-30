"""Plausible facades, made up when the real ones cannot be seen from the road.

open_at(u) tells whether nothing hides the wall there. The order of the random draws matters: it makes the village.
"""

import numpy as np

from workshop.village.houses import openings, projections


def _lowest_eave(wall, profile):
    return min(profile.height(0.3), profile.height(wall.length - 0.3))


def annex(wall, profile, rng, entrance):
    """Shed, garage: one opening at most."""
    length, top = wall.length, _lowest_eave(wall, profile)
    if entrance:
        if length > 3.2 and rng.random() < 0.5:
            if top > 1.9:
                openings.garage(wall, length / 2 - 1.2, 0, 2.4, min(2.1, top - 0.25))
        elif top > 1.6:
            openings.door(wall, length * 0.5 - 0.45, 0, 0.9, min(2.0, top - 0.15))
    elif length > 3.5 and top > 2 and rng.random() < 0.4:
        openings.window(wall, length / 2 - 0.4, 1.1, 0.8, 0.7)


def garages(wall, profile, open_at):
    """Row of garage doors, one every 2.9 m."""
    top, bay = min(2.1, _lowest_eave(wall, profile) - 0.25), 2.9
    count = int((wall.length - 0.4) // bay)
    margin = (wall.length - count * bay) / 2
    for u in margin + np.arange(count) * bay:
        if top > 1.7 and open_at(u + 0.3) and open_at(u + bay - 0.3):
            openings.garage(wall, u + 0.25, 0, bay - 0.5, top)


def glazed_doors(wall, profile, open_at):
    """Those of a fire station, one every 4.6 m."""
    bay = 4.6
    count = int((wall.length - 0.6) // bay)
    margin = (wall.length - count * bay) / 2
    for u in margin + np.arange(count) * bay:
        if open_at(u + 0.3) and open_at(u + bay - 0.3):
            openings.garage(wall, u + 0.4, 0, bay - 0.8, min(3.6, _lowest_eave(wall, profile) - 0.5), glazed=True)


def workshop(wall, profile, rng, open_at):
    """Business premises: sectional doors, shop windows or high windows, one every 4.6 m."""
    length, top, bay = wall.length, _lowest_eave(wall, profile), 4.6
    count = int((length - 1) // bay)
    margin = (length - count * bay) / 2
    kind = rng.choice(3, p=[0.4, 0.25, 0.35])
    for i in range(count):
        u = margin + i * bay
        if not (open_at(u + 0.3) and open_at(u + bay - 0.3)):
            continue
        k = rng.random()
        if kind == 0 and k < 0.6 and top > 3.4:
            openings.garage(wall, u + 0.5, 0, 3.6, min(3.6, top - 0.6))
        elif kind == 1 and k < 0.8 and top > 2.8:
            openings.shop_window(wall, u + 0.35, 0.3, 3.9, min(2.3, top - 0.7))
        elif k < 0.65 and top > 2.6:
            openings.window(wall, u + 1.0, min(top - 1.3, 3.0), 2.4, 0.8)


class HouseFacade:
    """Windows in regular rows, a door, sometimes a garage, a balcony or a boarded gable."""

    WINDOW_HEIGHT = 1.3
    MOST_STOREYS = 6
    LOWEST_DOOR = -1.0  # from the ground floor (m)

    @staticmethod
    def ground_at(_u, _half_width):
        """Highest ground in front of an opening, from the ground floor (m): never above it. Given by each wall."""
        return 0.0

    def __init__(self, wall, profile, storeys, rng, open_at):
        """storeys: their number in BD TOPO, 0 or None when it is unknown."""
        self.wall, self.profile, self.rng, self.open_at = wall, profile, rng, open_at
        length = wall.length
        self.eave = _lowest_eave(wall, profile)
        self.top = max(profile.height(u) for u in np.linspace(0.2, length - 0.2, 7))
        self.storey = 2.75
        if storeys and self.eave / max(storeys, 1) > 2.2:
            self.storey = float(np.clip(self.eave / max(storeys, 1), 2.45, 3.1))
        count = max(1, int((length - 0.9) // rng.uniform(2.6, 3.3)) or 1)
        self.middles = (np.arange(count) + 0.5) * length / count
        self.spacing = length / count
        self.window_width = rng.choice([0.85, 0.95, 1.05])
        self.has_gable = self.top > self.eave + 1.2
        self.boarded = self.has_gable and rng.random() < 0.4
        self.shutter_draw = rng.random()  # low: many closed ones; high: none at all
        self.ground_floor_draws = rng.random(count)

    def draw(self, entrance):
        wall, height = self.wall, self.profile.height
        if self.boarded:
            v = max(self.storey * max(1, round(self.eave / self.storey)) - 0.2, 2.4)
            wall.clad(0, v, wall.length, 20, "v_wood", wall.woodwork, self.profile.outline)
        if self.has_gable and wall.length > 6 and self.rng.random() < 0.5 and self.eave > 4.6:
            self._balcony_under_gable()
        door = self.rng.integers(len(self.middles)) if entrance else -1
        lowest = min(self.ground_at(u, 0.6) for u in self.middles)
        if lowest < -self.storey:  # the ground falls away: windows of a basement at that end
            self._row(-1, -1, False)
        level = 0
        while level * self.storey + 2.3 < self.top and level < self.MOST_STOREYS:
            self._row(level, door, entrance)
            level += 1
        middle, attic = wall.length / 2, level * self.storey
        tall = self.top > self.eave + 2.4 and height(middle) > attic + 1.6
        if tall and self.open_at(middle) and not self.boarded:
            openings.window(wall, middle - 0.35, attic + 0.4, 0.7, 0.8)

    def _balcony_under_gable(self):
        """It replaces the windows of the upper storeys."""
        length, height = self.wall.length, self.profile.height
        v = self.storey * int(self.eave // self.storey)
        u, width = length * 0.15, length * 0.7
        ends = (u, u + width)
        if not (all(self.open_at(x) for x in ends) and all(height(x) > v + 1.7 for x in ends)):
            return
        projections.balcony(self.wall, u, v, width)
        for x in (length * 0.5 - 1.5, length * 0.5 + 0.55):
            if height(x) > v + 2.3 and height(x + 1) > v + 2.3:
                openings.door(self.wall, x, v, 0.95, 2.0, glazed=True)
        self.top = min(self.top, v + 0.6)

    def _row(self, level, door, entrance):
        v = level * self.storey + (0.95 if level else 0.9)
        for j, u in enumerate(self.middles):
            sides = max(u - 0.8, 0.05), min(u + 0.8, self.wall.length - 0.05)
            under_roof = v + self.WINDOW_HEIGHT + 0.25
            if not self.open_at(u) or min(self.profile.height(x) for x in sides) < under_roof:
                continue
            if self.ground_at(u, 0.6) > v - 0.5:
                continue
            if level == 0 and self._ground_floor(j, u, door, entrance):
                continue
            self._window(u, v)

    def _ground_floor(self, j, u, door, entrance):
        """Door, garage or blind wall; False when a window goes there."""
        v = max(self.ground_at(u, 0.7), self.LOWEST_DOOR)
        if j == door:
            if self.rng.random() < 0.3:
                openings.arched_door(self.wall, u - 0.55, v, 1.1, 2.2)
            else:
                openings.door(self.wall, u - 0.5, v, 1.0, 2.1)
            return True
        if self.ground_floor_draws[j] < 0.16 and self.spacing > 2.9 and entrance:
            openings.garage(self.wall, u - 1.2, v, 2.4, 2.1)
            return True
        return self.ground_floor_draws[j] > 0.82

    def _window(self, u, v):
        width = self.window_width
        place = (u - width / 2, v, width, self.WINDOW_HEIGHT)
        if self.rng.random() < (0.5 if self.shutter_draw < 0.3 else 0.12):
            openings.closed_shutters(self.wall, *place)
        else:
            shutters = self.shutter_draw < 0.85 and self.spacing > 2 * width + 0.3
            openings.window(self.wall, *place, shutters=shutters)
