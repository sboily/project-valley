"""Vaulted passages of the streets that go under the buildings: gate houses, arcades."""

from dataclasses import dataclass

import numpy as np
import shapely
from shapely.affinity import translate

from workshop.shapes.polylines import distances_along, tangents, to_the_left
from workshop.village.drawing.colours import LIGHT_STONE
from workshop.village.drawing.mesh import Obstacle
from workshop.village.drawing.outlines import arch

SHORTEST = 1.2  # under the buildings (m)
WIDTHS = 1.3, 1.75  # least and greatest half widths (m)
HIGHEST, LOWEST = 3.7, 2.4  # m
OVER = 0.5  # least height of wall above the arch (m)
MARGIN = 0.35  # on both sides, where nothing else is drawn on the wall (m)
STEP = 1.5  # between two sections of the vault (m)
BEYOND = 0.4  # the walls are open a little further than both ends (m)
MOST_SLANTED = 0.4  # sine of the angle between a street and the walls that it goes through


@dataclass
class Opening:
    """In a wall, for a passage."""

    middle: float  # along the wall (m)
    half: float  # m
    altitude: float  # of the street
    height: float  # of the arch (m)


@dataclass
class Passage:
    line: np.ndarray  # (n, 3): axis of the street under the buildings, with its altitude
    half_width: float

    def __post_init__(self):
        way = tangents(self.line)
        axis = np.vstack([self.line[0, :2] - way[0] * BEYOND, self.line[:, :2], self.line[-1, :2] + way[-1] * BEYOND])
        self.axis = shapely.LineString(axis)
        self.strip = self.axis.buffer(self.half_width, cap_style="flat", join_style="mitre")
        # A flat end cuts diagonally across the mouth of a skew arch (Chemin de la Tour).
        # Extend only the collision opening, leaving the search for neighbouring houses unchanged.
        self.clearance = self.axis.buffer(self.half_width, cap_style="square", join_style="mitre")

    @property
    def middle(self):
        return shapely.Point(self.line[len(self.line) // 2, :2])

    def opening(self, side):
        """Where the street goes through a wall, or None."""
        crossing = self.axis.intersection(shapely.LineString([side.start, side.end]))
        if crossing.geom_type != "Point":
            return None
        rank = np.hypot(*(self.line[:, :2] - crossing.coords[0]).T).argmin()
        way, along = tangents(self.line)[rank], (side.end - side.start) / side.length
        across = abs(way[0] * along[1] - way[1] * along[0])
        if across < MOST_SLANTED:
            return None
        middle, half = float((np.array(crossing.coords[0]) - side.start) @ along), self.half_width / across
        if side.length < 2 * half + 0.4:  # the whole wall is above the street
            middle, half = side.length / 2, side.length / 2
        middle = float(
            np.clip(middle, min(half + 0.2, side.length / 2), max(side.length - half - 0.2, side.length / 2))
        )
        altitude = self.line[rank, 2]
        height = min(HIGHEST, side.profile.height(middle) + side.base - altitude - OVER)
        return Opening(middle, half, altitude, height) if height > LOWEST else None


def find_passages(footprints, streets):
    """The streets that go through a block of buildings from one side to the other."""
    lines = [shapely.LineString(street.points[:, :2]) for street in streets]
    footprints = np.array(footprints, object)
    crossed = np.unique(shapely.STRtree(footprints).query(lines, "intersects")[1]) if lines else []
    blocks = shapely.union_all([footprint.buffer(0.05, join_style="mitre") for footprint in footprints[crossed]])
    found = []
    for street, axis in zip(streets, lines, strict=True):
        for part in shapely.get_parts(axis.intersection(blocks)):
            if part.geom_type != "LineString" or part.length < SHORTEST:
                continue
            line = np.array(shapely.segmentize(part, STEP).coords)
            if shapely.distance(shapely.points(line[[0, -1]]), shapely.boundary(blocks)).max() > 0.05:
                continue  # it stops inside
            along = [axis.project(shapely.Point(place)) for place in line]
            altitude = np.interp(along, distances_along(street.points), street.altitude)
            found.append(Passage(np.c_[line, altitude], float(np.clip(street.half_width, *WIDTHS))))
    return found


def cut(wall, opening):
    """The arch in a wall."""
    u, half, base = opening.middle, opening.half, opening.altitude - wall.base
    if half > wall.length / 2 - 0.1:
        wall.holes.append(shapely.box(0, base - 0.4, wall.length, base + opening.height))
        return
    outline = arch(u - half, base - 0.4, 2 * half, opening.height + 0.4, min(half, opening.height * 0.4))
    wall.holes.append(shapely.Polygon(outline))
    wall.surround(outline, 0.35, 0.06, LIGHT_STONE, "v_stone")


def dress_gate(wall, opening, top):
    """Front of a gate house: two pilasters, an entablature above the arch, a coat of arms; top: height of the wall."""
    u, stone = opening.middle, LIGHT_STONE * 0.9
    level = opening.altitude - wall.base + opening.height + 0.45
    if opening.half > wall.length / 2 - 1.1 or level > top - 0.3:
        return
    for side in (-1, 1):
        middle = u + side * (opening.half + 0.75)
        wall.box("v_stone", (middle - 0.28, middle + 0.28), (-0.5, level), (0, 0.16), stone, sides="flr")
        wall.box("v_plaster", (middle - 0.36, middle + 0.36), (level - 0.25, level), (0, 0.24), stone)
    ends = u - opening.half - 1.15, u + opening.half + 1.15
    wall.box("v_plaster", ends, (level, level + 0.34), (0, 0.3), stone)
    if top > level + 1.7:
        wall.box("v_plaster", (u - 0.55, u + 0.55), (level + 0.5, level + 1.55), (0, 0.12), stone, sides="flrt")
        shield = shapely.Polygon([(-0.3, 0.9), (-0.3, 0.45), (0, 0.12), (0.3, 0.45), (0.3, 0.9)])
        wall.polygon("v_stone", translate(shield, u, level + 0.52), 0.16, stone * 0.8)
    wall.box("v_plaster", (0, wall.length), (top - 0.3, top), (0, 0.22), stone, sides="fb")


def draw_vault(mesh, passage, colour):
    """Walls and vault, seen from the street, and what stops the cars."""
    line, half = passage.line, passage.half_width
    left = to_the_left(tangents(line))
    section = arch(-half, -0.4, 2 * half, HIGHEST + 0.4, min(half, HIGHEST * 0.4))
    section = np.roll(section, -1, 0)  # from the bottom right, over the top, to the bottom left
    rings = [np.c_[line[i, :2] - left[i] * section[:, :1], line[i, 2] + section[:, 1]] for i in range(len(line))]
    done, around = distances_along(line), distances_along(section)
    for i in range(len(line) - 1):
        for k in range(len(section) - 1):
            corners = [rings[i][k + 1], rings[i][k], rings[i + 1][k], rings[i + 1][k + 1]]
            uv = [(done[a], around[b]) for a, b in ((i, k + 1), (i, k), (i + 1, k), (i + 1, k + 1))]
            mesh.quad("v_plaster", corners, uv, colour * 0.6)
        for side in (1, -1):
            a, b = (line[j, :2] + left[j] * side * half for j in (i, i + 1))
            ends = (a, b) if side > 0 else (b, a)
            mesh.obstacles.append(Obstacle(*ends, line[i, 2] - 0.5, line[i, 2] + HIGHEST))
