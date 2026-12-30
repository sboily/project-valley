"""Where the route needs guardrails: wherever a car that leaves the road would fall. guardrail_styles.py draws them."""

from collections import Counter

import numpy as np
import shapely
from scipy.ndimage import binary_closing, binary_dilation, binary_opening

from workshop.frame import STEP
from workshop.geometry.guardrail_styles import Line, draw
from workshop.road.street_photos import RAILING, STEEL, styles_along
from workshop.shapes.facets import Edge, ribbon
from workshop.shapes.polylines import runs

BEYOND_EDGE = 0.55  # from the edge of the road (m)
FROM_PAVING = 0.7  # from a street, a lay-by or a pavement (m)
FROM_HOUSE = 0.6  # m
OUTWARDS = np.arange(0, 16.1, 0.5)  # looked for behind the paving, up to this far from the edge of the road (m)
UNEVEN = 1.5  # between the road and a guardrail behind a paving (m)
BEHIND = np.arange(0.5, 14.1, 0.5)  # places where the ground is compared with the foot of the guardrail (m)
BANK = 2.3, 7.5  # what calls for a guardrail: a drop this high, that far behind it (m)
SLOPE = 2.0, 0.45  # or this high, down a slope at least as steep as that
STOPPED = 4.0  # by a house less than this behind (m)
GAP = 7  # guardrails less than twice this apart are joined (points of the route)
FURTHER = 4  # they begin this much before the drop, and end as much after it (points)
SHORTEST = 3  # segments
SIDESTEP, SHORT_END = 1.6, 6  # no more than so many segments (points) beyond a step aside this wide (m)
TURNED_AWAY = (1.3, 0.75, 0.3)  # extra offset of the first and last points, so that nobody runs into the ends (m)
BARRIER = 1.2  # height of the invisible wall that stops the cars (m)


def add_guardrails(route, paving, wooden_rails, tiles, say):
    """wooden_rails: {side: where a log rail already stands}. Notes in the route where the guardrails are."""
    obstacles = _Obstacles(paving)
    tiles_of_route = route.segments_by_tile(tiles)
    route.guardrails, lengths = {}, Counter()
    for side in (-1, 1):
        rail = _Rail(route, side, obstacles, ~route.beside_dam[side] & ~wooden_rails[side])
        route.guardrails[side] = rail.points
        lengths.update(rail.line.styles[rail.segments].tolist())
        for tile, segments in tiles_of_route.items():
            kept = segments[rail.segments[segments]]
            if len(kept):
                draw(tiles[tile], rail.line, kept)
                _add_barrier(tiles[tile]["wall"], rail.line, kept)
    found = ", ".join(f"{count * STEP / 1000:.1f} km {style}" for style, count in lengths.most_common())
    say(f"guardrails: {found}")


class _Obstacles:
    """What a guardrail goes around."""

    def __init__(self, paving):
        ways = shapely.union_all([paving.streets_and_car_parks, paving.pavements])
        self.paved = ways.buffer(FROM_PAVING, quad_segs=2)
        self.driven = paving.streets_and_car_parks.buffer(-0.35)
        self.pavements = paving.pavements
        self.houses = shapely.union_all(paving.buildings).buffer(FROM_HOUSE, quad_segs=1)
        for shape in (self.paved, self.driven, self.pavements, self.houses):
            shapely.prepare(shape)

    def free(self, places):
        return ~shapely.contains_xy(self.paved, *places.T) & ~shapely.contains_xy(self.houses, *places.T)

    def crossed(self, places):
        """For each segment of the line, whether it would close a street or the way into a car park."""
        return shapely.intersects(self.driven, shapely.linestrings(np.stack([places[:-1], places[1:]], 1)))


class _Rail:
    """The guardrails of one side of the route (1: left).

    line: where they stand; segments: between which points of the route and the next; points: those they touch.
    """

    def __init__(self, route, side, obstacles, free):
        self.route = route
        self.outwards = route.left * side
        edge = route.half_width + BEYOND_EDGE
        offset, possible = self._around(obstacles, edge)
        altitude = route.altitude.copy()
        aside = offset > edge
        altitude[aside] = route.soil(*self._places(offset)[aside].T)
        possible &= free & (np.abs(altitude - route.altitude) < UNEVEN)
        on_ground = route.at_grade & ~route.in_tunnel
        wanted = on_ground & possible & self._falling(offset, altitude, obstacles)
        wanted = binary_closing(np.pad(wanted, GAP), iterations=GAP)[GAP:-GAP]
        buried = route.soil(*self._places(offset).T) > altitude + 0.6
        wanted |= binary_dilation(wanted, iterations=FURTHER) & ~buried
        wanted &= possible & (on_ground | (route.on_bridge & binary_dilation(on_ground)))
        self.segments = np.r_[wanted[:-1] & wanted[1:] & ~obstacles.crossed(self._places(offset)), False]
        self.segments = binary_opening(np.pad(self.segments, SHORTEST), np.ones(SHORTEST))[SHORTEST:-SHORTEST]
        for stretch in route.stretches():
            self.segments[stretch][:3] = self.segments[stretch][-4:] = False
        self._trim(np.abs(np.diff(offset, append=offset[-1])) > SIDESTEP)
        self.points = self.segments | np.r_[False, self.segments[:-1]]
        places = self._places(offset + self._turned_away(on_ground))
        styles = styles_along(side, route)
        walked = shapely.contains_xy(obstacles.pavements, *self._places(offset - FROM_PAVING - 0.6).T)
        styles[(styles == STEEL) & binary_opening(binary_closing(walked, np.ones(5)), np.ones(5))] = RAILING
        styles = np.where(self.segments, styles, "")
        self.line = Line(places, altitude, self.outwards, route.tangent, styles)

    def _places(self, offset):
        return self.route.axis + self.outwards * np.broadcast_to(offset, len(self.route.axis))[:, None]

    def _around(self, obstacles, edge):
        """Distance from the axis to the first place free of any paving, and whether there is one."""
        route = self.route
        offset, found = edge.copy(), np.zeros(len(edge), bool)
        for further in OUTWARDS:
            waiting = np.flatnonzero(~found)
            places = self._places(edge + further)[waiting]
            distance, k = route.axis_tree.query(places)  # not on another carriageway of the route either
            free = obstacles.free(places) & (distance > route.half_width[k] + 0.35)
            offset[waiting[free]] += further
            found[waiting[free]] = True
        return offset, found

    def _trim(self, sidesteps):
        """Takes away the short ends that would only go around the corner of a street."""
        for a, b in runs(self.segments):
            steps = np.flatnonzero(sidesteps[a:b]) + a
            start = max((k + 1 for k in steps if k - a < SHORT_END), default=a)
            end = min((k for k in steps if b - 1 - k < SHORT_END), default=b)
            self.segments[a:b] = False
            if end - start >= SHORTEST:
                self.segments[start:end] = True

    def _falling(self, offset, altitude, obstacles):
        """Points from which a car would fall, unless a house stops it."""
        drops = np.stack([altitude - self.route.soil(*self._places(offset + away).T) for away in BEHIND], 1)
        high, away = BANK
        bank = drops[:, away >= BEHIND].max(1) > high
        steepest = ((drops[:, 6:] - drops[:, :-6]) / 3.0).max(1)
        high, slope = SLOPE
        house = [
            shapely.contains_xy(obstacles.houses, *self._places(offset + d).T) for d in np.arange(1.0, STOPPED + 0.1)
        ]
        return (bank | ((drops.max(1) > high) & (steepest > slope))) & ~np.any(house, 0)

    def _turned_away(self, on_ground):
        """Extra offset of the ends, except those that touch a bridge or a tunnel."""
        away = np.zeros(len(on_ground))
        for a, b in runs(self.points):
            if b - a > 6:
                for end, inwards in ((a, 1), (b - 1, -1)):
                    if on_ground[end - inwards] and on_ground[end]:
                        away[end + inwards * np.arange(len(TURNED_AWAY))] = TURNED_AWAY
        return away


def _add_barrier(facets, line, segments):
    """Two walls back to back that only the physics engine sees."""
    v = np.arange(len(line.places)) * STEP / 4
    for away, facing in ((0.0, 1), (0.35, -1)):
        top, bottom = line.at(away, BARRIER), line.at(away, -0.6)
        left, right = (top, bottom) if line.side * facing > 0 else (bottom, top)
        ribbon(facets, "steel", Edge(left, 0.0), Edge(right, 1.0), v, segments)
