"""Ramparts and retaining walls: where they stand (OpenStreetMap), and how high they are (laser survey at 50 cm)."""

import json
from dataclasses import dataclass, field

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d, maximum_filter1d, median_filter
from shapely.ops import substring

from workshop.shapes.polygons import between_lines
from workshop.shapes.polylines import distances_along, runs, to_the_left

STEP = 1.0  # between two points of a wall (m)
STRAIGHT = 0.25  # the line is simplified by this much (m)
FOOT, CREST = 2.6, 1.2  # from the wall, where the survey sees its foot and the ground behind its top (m)
LOWEST = 0.8  # drop, or height above the ground, from which there is a wall to draw (m)
SHORTEST = 3.0  # m
THICKNESS, THIN = 1.0, 0.5  # of the walls that hold the ground, and of the others (m)
BATTER = 0.1  # horizontal / vertical
BARRIER_PIECE = 12  # points: a wall is cut into short pieces, quicker to find
COPING = 0.35  # the wall sticks out of the ground that it holds by this much (m)
PARAPET = 1.0  # the same beside a street (m)
STREET_REACH = 6.0  # a street is beside a wall when it is closer than this (m)
FAR_FROM_STREETS = 6.0  # a wall further than this from all the streets stays where it is (m)
BESIDE_STREET = 0.95  # from the edge of a street to the middle of a wall (m)
FARTHEST_MOVE = 3.0  # m
AT_GATE = 4  # points on both sides of a gate that do not move
# Surveyed retaining walls start at the point of a fork. Leave room for the thickness of the masonry
# between the two carriageways. Metres from the start and end of the OpenStreetMap way.
FORKS = {
    529948564: (7.4, 0),  # Avenue de la République / Rue Général Rostolland
    1301301106: (6.2, 0),  # upper fork on Chemin de Ronde
    1042961674: (0, 5.2),  # lower bend
}
SAME_LEVEL = 1.6  # … and when their altitudes differ by less than this (m)


@dataclass
class Gate:
    """Where a street goes through a wall: between two points of its line."""

    first: int
    last: int
    street: object
    altitude: float = np.nan  # of the street there, once it is known


@dataclass
class Wall:
    """One value per point of the line."""

    key: int  # number in OpenStreetMap
    line: np.ndarray  # (n, 2), Lambert-93, about every STEP metres, corners included
    left: np.ndarray  # unit vectors towards the left, lengthened at the corners so that parallel lines stay parallel
    high: np.ndarray  # 1: the ground is higher on the left; -1: on the right; 0: nothing to hold
    crest: np.ndarray  # altitude of the higher ground (m)
    foot: np.ndarray  # altitude of the lower ground (m)
    top: np.ndarray  # altitude of the top of the wall (m)
    gates: list = field(default_factory=list)

    @property
    def drop(self):
        return self.crest - self.foot

    @property
    def batter(self):
        """Slope of the face on the lower side: the high walls lean back."""
        return BATTER * np.clip(self.drop / 2 - 1, 0, 1)

    @property
    def half_thickness(self):
        return np.where(self.high != 0, THICKNESS, THIN) / 2

    def face(self, side, altitude, out=0.0):
        """Line of one face of the wall (1: left, -1: right) at an altitude, `out` metres in front of it."""
        lean = np.where(self.high == -side, self.batter * np.maximum(np.nan_to_num(self.top) - altitude, 0), 0)
        return self.line + self.left * (side * (self.half_thickness + lean + out))[:, None]


def _mitred_normals(line):
    """Directions of the parallel lines: at a corner, longer than 1."""
    segments = np.diff(line, axis=0)
    segments = to_the_left(segments / np.maximum(np.hypot(*segments.T), 1e-9)[:, None])
    before, after = np.vstack([segments[:1], segments]), np.vstack([segments, segments[-1:]])
    if np.hypot(*(line[0] - line[-1])) < 0.01:  # a closed wall
        before[0], after[-1] = segments[-1], segments[0]
    total = before + after
    share = np.maximum((total * before).sum(1), 0.7)  # sharp corners are not lengthened beyond that
    return total / share[:, None]


def _points(line, gates):
    """Points about every STEP metres, corners and edges of the gates included; ranks of the edges of each gate."""
    line = np.array(shapely.LineString(line).simplify(STRAIGHT).coords)
    known = distances_along(line)
    cuts = np.unique(np.r_[known, np.ravel(gates)]) if len(gates) else known
    wanted = [
        np.linspace(a, b, max(1, round((b - a) / STEP)), endpoint=False)
        for a, b in zip(cuts[:-1], cuts[1:], strict=True)
        if b - a > 1e-6
    ]
    wanted = np.r_[np.concatenate(wanted), known[-1]]
    points = np.c_[np.interp(wanted, known, line[:, 0]), np.interp(wanted, known, line[:, 1])]
    return points, [tuple(np.abs(wanted - edge).argmin() for edge in gate) for gate in gates]


def _measure(key, line, survey):
    """The wall that the survey sees along a line; survey(x, y, layer): altitudes at 50 cm."""
    left = _mitred_normals(line)
    beside = {side: survey(*(line + left * side * CREST).T, "ground") for side in (1, -1)}
    beyond = {side: survey(*(line + left * side * FOOT).T, "ground") for side in (1, -1)}
    slope = median_filter(beyond[1] - beyond[-1], 9, mode="nearest")
    high = np.sign(slope)
    crest = np.where(high >= 0, beside[1], beside[-1])
    foot = np.where(high >= 0, beyond[-1], beyond[1])
    drop = crest - foot
    # a wall that stands alone, on level ground
    tops = np.max([survey(*(line + left * d).T, "surface") for d in (-0.5, 0.0, 0.5)], 0)
    alone = median_filter(tops - np.maximum(crest, foot), 9, mode="nearest")
    high = np.where(drop > LOWEST, high, 0)
    smooth = gaussian_filter1d(median_filter(crest, 7, mode="nearest"), 1.5, mode="nearest")
    standing = (high == 0) & (alone > LOWEST) & (alone < 5.0)
    top = np.where(high != 0, smooth + COPING, np.where(standing, smooth + np.clip(alone, 0, 3.0), np.nan))
    return Wall(key, line, left, high, crest, foot, top)


def read_walls(folder, survey, away_from, streets):
    """The walls of a town. away_from: shape that they must not touch (the main road); streets: they open the gates."""
    lines = shapely.STRtree([shapely.LineString(street.points[:, :2]) for street in streets])
    walls = []
    for entry in json.loads((folder / "walls.json").read_text()):
        outline = shapely.LineString(entry["line"]).simplify(STRAIGHT)
        if entry["id"] in FORKS:
            start, end = FORKS[entry["id"]]
            if outline.length < start + end + SHORTEST:
                continue
            outline = substring(outline, start, outline.length - end)
        if outline.length < SHORTEST or outline.intersects(away_from):
            continue
        gates, crossing = _gates(outline, lines, streets)
        points, ranks = _points(outline.coords, gates)
        wall = _measure(entry["id"], points, survey)
        wall.line = _off_the_streets(points, ranks, lines, streets)
        wall.left = _mitred_normals(wall.line)
        wall.gates = [Gate(*edges, street) for edges, street in zip(ranks, crossing, strict=True)]
        if np.isfinite(wall.top).any():
            walls.append(wall)
    return walls


def _off_the_streets(line, gates, tree, streets):
    """The line moved a little where the wall would stand on a street that runs beside it."""
    near, k = tree.query(shapely.points(line), "dwithin", FAR_FROM_STREETS)
    shift = np.zeros_like(line)
    if len(near):
        half_width = np.array([street.half_width for street in streets])
        lines = tree.geometries[k]
        closest = shapely.get_coordinates(
            shapely.line_interpolate_point(lines, shapely.line_locate_point(lines, shapely.points(line[near])))
        )
        away = line[near] - closest
        distance = np.maximum(np.hypot(*away.T), 1e-6)
        lacking = half_width[k] + BESIDE_STREET - distance
        for n in np.argsort(lacking):  # the largest one has the last word
            if lacking[n] > 0:
                shift[near[n]] = away[n] / distance[n] * lacking[n]
    ranks = np.arange(len(line))
    for first, last in gates:
        shift[(ranks > first - AT_GATE) & (ranks < last + AT_GATE)] = 0
    size = np.hypot(*shift.T)
    if not size.any() or size.max() > FARTHEST_MOVE:
        return line
    wide = maximum_filter1d(size, 5)
    direction = np.stack([gaussian_filter1d(shift[:, k], 2.0, mode="nearest") for k in (0, 1)], 1)
    direction /= np.maximum(np.hypot(*direction.T), 1e-9)[:, None]
    return line + direction * gaussian_filter1d(wide, 1.0, mode="nearest")[:, None]


def _gates(outline, tree, streets):
    """Distances along the wall between which each street goes through it, and these streets."""
    found, crossing = [], []
    for n in tree.query(outline, "intersects"):
        street = streets[n]
        for place in shapely.get_parts(outline.intersection(tree.geometries[n])):
            if place.geom_type != "Point":
                continue
            along = outline.project(place)
            half = street.half_width + 0.3
            edges = max(along - half, 0.0), min(along + half, outline.length)
            clash = next((k for k, other in enumerate(found) if edges[0] < other[1] and edges[1] > other[0]), None)
            if clash is not None:  # two streets side by side, or two pieces of the same one
                found[clash] = min(edges[0], found[clash][0]), max(edges[1], found[clash][1])
            elif edges[1] - edges[0] > half:
                found.append(edges)
                crossing.append(street)
    return found, crossing


def footprint(walls):
    """What the walls cover, without the gates."""
    shapes = []
    for wall in walls:
        solid = np.isfinite(wall.top[:-1]) & np.isfinite(wall.top[1:])
        for gate in wall.gates:
            solid[gate.first : gate.last] = False
        left, right = (wall.face(side, wall.foot, 0.02) for side in (1, -1))
        shapes += [between_lines(left[a : b + 1], right[a : b + 1]) for a, b in runs(solid)]
    return shapely.union_all(shapes)


def barrier(walls):
    """What nothing goes across: the walls that hold the ground, open at the gates."""
    pieces = []
    for wall in walls:
        closed = wall.high[:-1] * wall.high[1:] != 0
        for gate in wall.gates:
            closed[gate.first : gate.last] = False
        for a, b in runs(closed):
            pieces += [wall.line[k : min(k + BARRIER_PIECE, b) + 1] for k in range(a, b, BARRIER_PIECE)]
    return shapely.MultiLineString(pieces)
