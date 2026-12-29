"""Lays the signs of the atlas in the scenery: plates alone, or on posts that stay off the road."""

import math
from collections import defaultdict

import numpy as np
import shapely

from workshop.shapes.facets import box

WIDE = 1.6  # beyond this width, a sign stands on two posts (m)
POSTS_APART = 0.32  # of each post from the middle, as a share of the width
CELL = 8  # side of the squares in which the neighbours are looked for (m)
STEPS_BACK = (0, 1.3, 2.6, 3.9, 5.2)  # towards the oncoming drivers, when the place is taken (m)


def _unit(vector):
    vector = np.asarray(vector, float)
    return vector / np.hypot(*vector)


def _right_of(facing):
    """What is on the right of those who read a sign that faces them."""
    return np.array([-facing[1], facing[0]])


class Plates:
    def __init__(self, tile_facets, tile, atlas):
        self.tile_facets = tile_facets
        self.tile = tile
        self.atlas = atlas
        self.count = defaultdict(int)  # signs laid, by kind

    def facets_at(self, place):
        """Where the triangles of the signs of this place go; None off the map."""
        return self.tile_facets.get((int(place[0] // self.tile), int(place[1] // self.tile)), {}).get("signs")

    def hang(self, name, place, altitude, facing, low=2.1, forward=0.05):
        """A plate whose lower edge is `low` metres above this altitude, and `forward` metres in front of the place."""
        facets = self.facets_at(place)
        if facets is None:
            return
        cell = self.atlas.cells[name]
        facing = _unit(facing)
        right = _right_of(facing)
        centre = np.asarray(place) + facing * forward
        a, b = centre - right * cell.width / 2, centre + right * cell.width / 2
        bottom = altitude + low
        top = bottom + cell.height
        facets.quads(
            "signs",
            (*a, bottom),
            (*b, bottom),
            (*b, top),
            (*a, top),
            [[cell.left, cell.bottom], [cell.right, cell.bottom], [cell.right, cell.top], [cell.left, cell.top]],
        )
        self.count[name.split("|")[0]] += 1


class SignPosts:
    """Signs and traffic lights on posts: never on the asphalt nor in a building, and not one in front of another."""

    def __init__(self, plates, asphalt, buildings):
        self.plates = plates
        self.asphalt = asphalt
        shapely.prepare(asphalt)
        self.buildings = shapely.STRtree(buildings)
        self.planted = defaultdict(list)  # cell -> [(x, y, width, altitude)]
        self.moved = self.without_room = 0

    def _spread(self, name):
        """Distance of the posts of a sign from its middle; 0 for a single post."""
        width = self.plates.atlas.cells[name].width
        return width * POSTS_APART if width > WIDE else 0.0

    def _on_asphalt(self, place, right, spread):
        posts = (-spread, spread) if spread else (0.0,)
        return any(shapely.contains_xy(self.asphalt, *(place + right * offset)) for offset in posts)

    def _free_place(self, place, facing, reach, spread=0.0):
        """Nearest place off any road and any building, on the right of the drivers if possible; or None."""
        place = np.asarray(place, float)
        facing = _unit(facing)
        right = _right_of(facing)
        if not self._on_asphalt(place, right, spread):
            return place
        angles = np.arange(24) * math.pi / 12
        distances = np.arange(0.5, reach + 0.1, 0.5)
        moves = (distances[:, None, None] * np.stack([np.cos(angles), np.sin(angles)], 1)).reshape(-1, 2)
        cost = np.hypot(*moves.T) + 0.6 * np.abs(moves @ facing) + 1.2 * np.maximum(-(moves @ right), 0)
        for rank in np.argsort(cost):
            candidate = place + moves[rank]
            if self._on_asphalt(candidate, right, spread):
                continue
            if not len(self.buildings.query(shapely.Point(candidate), "dwithin", 0.4)):
                self.moved += 1
                return candidate
        self.without_room += 1
        return None

    def crowded(self, name, place, altitude):
        """True if a sign already planted is too close: the two would cross or hide each other."""
        width = self.plates.atlas.cells[name].width
        i, j = int(place[0] // CELL), int(place[1] // CELL)
        return any(
            math.hypot(place[0] - x, place[1] - y) < (width + other_width) / 2 + 0.3 and abs(altitude - z) < 3
            for a in (i - 1, i, i + 1)
            for b in (j - 1, j, j + 1)
            for x, y, other_width, z in self.planted[a, b]
        )

    def plant(self, name, place, altitude, facing, low=2.1, forward=0.05):
        """Plants a sign as close as possible to this place. Returns where it is, or None if there was no room."""
        spread = self._spread(name)
        place = self._free_place(place, facing, 7.0, spread)
        if place is None:
            return None
        facing = _unit(facing)
        right = _right_of(facing)
        candidates = (place + facing * step for step in STEPS_BACK)
        place = next(
            (q for q in candidates if not self.crowded(name, q, altitude) and not self._on_asphalt(q, right, spread)),
            None,
        )
        if place is not None:
            self.stand(name, place, altitude, facing, low, forward)
        return place

    def stand(self, name, place, altitude, facing, low=2.1, forward=0.05):
        """Stands a sign exactly there, for instance on an island in the middle of the road."""
        facing, spread = _unit(facing), self._spread(name)
        right = _right_of(facing)
        cell = self.plates.atlas.cells[name]
        self.planted[int(place[0] // CELL), int(place[1] // CELL)].append((*place, cell.width, altitude))
        facets = self.plates.facets_at(place)
        if facets is not None:
            self.plates.hang(name, place, altitude, facing, low, forward)
            top = altitude + low + cell.height * (0.95 if spread else 0.55)
            for offset in (-spread, spread) if spread else (0.0,):
                box(facets, "steel", place + right * offset, facing, 0.03, 0.03, altitude - 0.6, top)

    def plant_traffic_light(self, place, altitude, facing, group, phase):
        """group: 0 for the lights of the route, 1 for those of the side streets; phase: offset of the cycle, 0 to 1."""
        place = self._free_place(place, facing, 5.0)
        facets = None if place is None else self.plates.facets_at(place)
        if facets is None:
            return
        facing = _unit(facing)
        right = _right_of(facing)
        box(facets, "light_pole", place, facing, 0.055, 0.055, altitude - 0.5, altitude + 3.5)
        self.plates.count["traffic_light"] += 1
        for low, scale in ((2.35, 1.0), (1.25, 0.5)):  # main light and small repeater at the height of the driver
            centre = place + facing * 0.14
            bottom = altitude + low
            box(facets, "light_pole", centre, facing, 0.10 * scale + 0.02, 0.16 * scale, bottom, bottom + 1.0 * scale)
            for rank in range(3):
                height = bottom + (0.82 - 0.32 * rank) * scale
                radius = 0.115 * scale
                front = centre + facing * (0.10 * scale + 0.03)
                a, b = front - right * radius, front + right * radius
                facets.quads(
                    "lights",
                    (*a, height - radius),
                    (*b, height - radius),
                    (*b, height + radius),
                    (*a, height + radius),
                    [[0, 0], [1, 0], [1, 1], [0, 1]],
                    (rank / 2, group, phase),
                )
