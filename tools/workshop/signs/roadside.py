"""Signs along the route: speeds, bends, tunnels, car parks, milestones and marker posts."""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.shapes.facets import box
from workshop.shapes.polylines import runs
from workshop.signs import panels
from workshop.signs.site import INWARD, OUTWARD, widened

TRIES = 6  # to leave a side road, a bridge or another sign, each time two points earlier
BETWEEN_SPEED_REMINDERS = 1000  # points
BETWEEN_PRIORITY_SIGNS = 2600  # points
BETWEEN_MARKERS = 14  # points: 42 m
SNOW_POLES = 1650  # altitude from which tall poles replace the marker posts (m)


class Bend(NamedTuple):
    start: int
    end: int
    side: int  # 1: to the left for those who drive outwards, -1: to the right
    radius: float  # smallest (m)


class Roadside:
    """Places signs beside the route, on the right of the drivers."""

    def __init__(self, traits, posts):
        self.traits = traits
        self.posts = posts
        self.plates = posts.plates

    def _free_rank(self, rank, heading, offset, sign=None):
        """Not in the middle of a side road, nor on a structure, nor (if `sign` is given) on top of another one."""
        traits = self.traits
        rank = traits.clamp(rank)
        for _ in range(TRIES):
            on_street = shapely.contains_xy(
                traits.surfaces.streets_and_car_parks, *traits.right_side(rank, heading, offset + 0.3)
            )
            crowded = sign is not None and self.posts.crowded(
                sign, traits.right_side(rank, heading, offset), traits.route.altitude[rank]
            )
            if not (traits.on_structure[rank] or on_street or crowded):
                return rank
            rank = traits.clamp(rank - heading * 2)
        return None

    def plant(self, sign, rank, heading, low=2.0, offset=1.0):
        """Plants a sign near this point of the axis. low: height of its lower edge; offset: from the road (m)."""
        rank = self._free_rank(rank, heading, offset, sign)
        if rank is None:
            return None
        place, altitude = self.traits.right_side(rank, heading, offset), self.traits.route.altitude[rank]
        return self.posts.plant(sign, place, altitude, self.traits.facing(rank, heading), low)

    def hang_below(self, sign, place, rank, heading, low):
        """A plate on the post of a sign already planted there, near this point of the axis."""
        rank = self._free_rank(rank, heading, 1.0)
        if place is not None and rank is not None:
            altitude = self.traits.route.altitude[rank]
            self.plates.hang(sign, place, altitude, self.traits.facing(rank, heading), low)

    def stand_milestone(self, sign, rank):
        """On the ground, on the bank if it rises; not at the foot of a cliff: it would end up on top of the rock."""
        offset = 1.2
        rank = self._free_rank(rank, OUTWARD, offset)
        if rank is None:
            return
        place, altitude = self.traits.right_side(rank, OUTWARD, offset), self.traits.route.altitude[rank]
        ground = float(self.traits.route.ground(place[:1], place[1:])[0])
        if ground <= altitude + 1.6:
            self.plates.hang(sign, place, max(altitude, ground), self.traits.facing(rank, OUTWARD), 0.0)


# ---------------------------------------------------------------- speeds
def announce_speeds(roadside, town_entrances):
    """Where the limit changes, then regularly in the country. town_entrances: heading -> points of the axis; there, the
    sign of the town is enough."""
    traits, cells = roadside.traits, roadside.plates.atlas.cells
    limit = traits.route.speed_limit
    for k in np.flatnonzero(np.diff(limit)):
        if k + 1 in traits.route.starts:
            continue
        for heading, rank in ((OUTWARD, k + 1), (INWARD, k)):
            sign = f"v{limit[rank]}"
            if (heading == INWARD and not traits.two_way[rank]) or sign not in cells:
                continue
            to_town = np.abs(town_entrances[heading] - rank).min() * traits.route.step
            if limit[rank] != 50 or to_town >= 120:
                roadside.plant(sign, rank, heading)
    for k in range(700, traits.count - 200, BETWEEN_SPEED_REMINDERS):
        for heading in traits.headings(k):
            rank = k + 40 * heading
            # A reminder must still apply at its offset post. Avoid repeating a
            # change at the entrance of a tunnel or just beyond a junction.
            lo, hi = sorted((k, rank))
            if np.any(limit[lo : hi + 1] != limit[rank]) or any(lo < s <= hi for s in traits.route.starts):
                continue
            sign = f"v{limit[rank]}"
            if traits.rural[rank] and heading in traits.headings(rank) and sign in cells:
                roadside.plant(sign, rank, heading)


# ---------------------------------------------------------------- bends
def _find_bends(traits):
    route = traits.route
    tight = widened(traits.radius < 75, 3) & ~widened(route.in_roundabout, 25)
    tight &= (route.speed_limit > 50) & ~route.in_tunnel
    return [
        Bend(i, j, int(np.sign(traits.curvature[i:j].sum())), traits.radius[i:j].min())
        for i, j in route.runs(tight)
        if (j - i) * route.step > 12
    ]


def _warn_of_bends(roadside, bends, heading):
    """One sign before the first bend of a series. bends: in the order in which they are driven."""
    traits, step = roadside.traits, roadside.traits.route.step
    last_exit = -(10**7) * heading
    for rank, bend in enumerate(bends):
        entry, way_out = (bend.start, bend.end)[::heading]
        if heading == INWARD and not traits.two_way[traits.clamp(entry)]:
            continue
        following = bends[rank + 1] if rank + 1 < len(bends) else None
        series = following is not None and abs((following.start, following.end)[::heading][0] - way_out) * step < 90
        if (entry - last_exit) * heading * step > 150 and bend.radius < 60:
            side = "l" if bend.side * heading > 0 else "r"
            roadside.plant(f"{'bends' if series else 'bend'}_{side}", entry - heading * 32, heading)
        last_exit = way_out


def _line_with_chevrons(roadside, bend):
    """On the outside of a tight bend, readable in both directions."""
    traits, posts = roadside.traits, roadside.posts
    route = traits.route
    step = max(4, int((bend.end - bend.start) // 6))
    for first in range(bend.start + 1, bend.end, step):
        for heading in traits.headings(first):  # one post per sign, one direction then the other: they do not cross
            k = traits.clamp(first + (step // 2 if heading == INWARD else 0))
            outside = -route.left[k] * bend.side
            place = route.axis[k] + outside * (route.half_width[k] + 1.15)
            sign = "chevron_" + ("l" if bend.side * heading > 0 else "r")
            if (
                route.in_tunnel[k]
                or route.axis_tree.query(place)[0] < route.half_width[k] + 0.8
                or shapely.contains_xy(traits.surfaces.streets_and_car_parks, *place)
                or posts.crowded(sign, place, route.altitude[k])
            ):
                continue
            facing = -outside - route.tangent[k] * heading * 0.9
            posts.plant(sign, place, route.altitude[k], facing, 0.75, 0.04)


def announce_bends(roadside):
    bends = _find_bends(roadside.traits)
    _warn_of_bends(roadside, bends, OUTWARD)
    _warn_of_bends(roadside, bends[::-1], INWARD)
    for bend in bends:
        if bend.radius <= 42:
            _line_with_chevrons(roadside, bend)


# ---------------------------------------------------------------- the others
def stand_marker_posts(roadside):
    """Roadside marker posts, every 42 m, and snow poles at altitude."""
    traits, route = roadside.traits, roadside.traits.route
    for k in range(20, traits.count - 20, BETWEEN_MARKERS):
        if not traits.rural[k] or traits.on_structure[k] or traits.radius[k] < 75:
            continue
        for side in (-1, 1):
            place = route.axis[k] + route.left[k] * side * (route.half_width[k] + 0.95)
            if (
                traits.street_beside[side][max(0, k - 2) : k + 3].any()
                or route.guardrails[side][k]
                or shapely.contains_xy(traits.surfaces.streets_and_car_parks, *place)
            ):
                continue
            facets = roadside.plates.facets_at(place)
            if facets is not None:
                _stand_marker(facets, place, route.tangent[k], route.altitude[k], tall_only=k % 28 != 6)


def _stand_marker(facets, place, tangent, altitude, tall_only):
    """tall_only: the ordinary posts are half as many as the snow poles."""
    if altitude > SNOW_POLES:
        box(facets, "delineator", place, tangent, 0.03, 0.03, altitude - 0.4, altitude + 2.2)
        box(facets, "red", place, tangent, 0.034, 0.034, altitude + 1.5, altitude + 1.85)
    elif not tall_only:
        box(facets, "delineator", place, tangent, 0.055, 0.045, altitude - 0.4, altitude + 0.95)
        box(facets, "dark", place, tangent, 0.06, 0.05, altitude + 0.68, altitude + 0.82)


def stand_milestones(roadside):
    traits, route = roadside.traits, roadside.traits.route
    for stretch in route.stretches():
        for kilometre in range(1, int(traits.kilometre(stretch.stop - stretch.start))):
            k = stretch.start + int(kilometre * 1000 / route.step)
            road = route.numbers[k]
            if road and not route.in_tunnel[k] and road[0] in "DN":
                roadside.stand_milestone(panels.milestone(roadside.plates.atlas, road, kilometre), k)


def name_passes(roadside, places):
    """At the top of a branch: name and altitude of the pass, for those who arrive from each side."""
    traits, route = roadside.traits, roadside.traits.route
    for place in places:
        rank = traits.clamp(int(round(place["km"] * 1000 / route.step)))
        if place["type"] == "col" and rank >= route.starts[-1] > 0:
            sign = panels.mountain_pass(
                roadside.plates.atlas, place["name"], place.get("altitude", int(route.altitude[rank]))
            )
            for heading in traits.headings(rank):
                before = rank - 6 * heading
                if traits.clamp(before) == before:  # nobody arrives from the other side of a pass where the road ends
                    roadside.plant(sign, before, heading, 1.6, 2.2)


def announce_tunnels(roadside):
    traits, route = roadside.traits, roadside.traits.route
    for start, end in runs(route.in_tunnel):
        if (end - start) * route.step >= 60:
            roadside.plant("tunnel", start - 24, OUTWARD)
            if traits.two_way[traits.clamp(end)]:
                roadside.plant("tunnel", end + 24, INWARD)


def recall_priority(roadside):
    """Priority road, regularly in the country."""
    traits = roadside.traits
    for k in range(1300, traits.count - 300, BETWEEN_PRIORITY_SIGNS):
        if traits.rural[k] and traits.two_way[k]:
            for heading in (OUTWARD, INWARD):
                roadside.plant("priority_road", k, heading)


def announce_car_parks(roadside, car_parks):
    """Sign at the entrance of the car parks along the road, first in the direction that runs along them."""
    traits, route = roadside.traits, roadside.traits.route
    announced = {OUTWARD: [], INWARD: []}
    for car_park in car_parks.car_parks:
        area, smallest = car_park.outline.area, 260 if car_park.wild else 380
        if car_park.surveyed or area < smallest:
            continue
        if shapely.distance(car_park.outline, shapely.Point(route.axis[car_park.rank])) > 40:
            continue
        edge = shapely.get_coordinates(shapely.segmentize(car_park.outline.exterior, 3.0))
        distance, k = route.axis_tree.query(edge)
        beside = k[distance - route.half_width[k] < 14]
        if not len(beside):
            continue
        middle = np.array(car_park.outline.centroid.coords[0]) - route.axis[beside].mean(0)
        side = 1 if middle @ route.left[int(np.median(beside))] > 0 else -1
        entrances = (beside.min(), beside.max()) if side < 0 else (beside.max(), beside.min())
        for heading, rank in zip((-side, side), entrances, strict=True):
            near = any(abs(rank - other) * route.step < 160 for other in announced[heading])
            one_way = heading == INWARD and not traits.two_way[rank]
            if not (one_way or near or (heading == side and area < 900)):
                announced[heading].append(rank)
                roadside.plant("parking", rank - heading * 3, heading)
