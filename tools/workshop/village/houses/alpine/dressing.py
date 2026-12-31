"""Dresses the walls of a chalet or of a modern block, once its roof is known."""

import numpy as np
import shapely

from workshop.village.drawing.wall import Plinth
from workshop.village.houses.alpine import timber
from workshop.village.houses.alpine.chalets import HouseFront
from workshop.village.houses.alpine.flats import FlatsFront
from workshop.village.houses.alpine.front import Floors, Place
from workshop.village.houses.alpine.galleries import spans_along
from workshop.village.houses.alpine.scheme import SINGLE, Kind, choose_scheme
from workshop.village.houses.roof_planes import THICKNESS, altitude

IN_SIGHT = 90  # of the road (m)
ALL_AROUND = 40  # of the road: its four walls are looked at (m)
SEEN_FROM = 220  # m
GRAZING = 0.12  # sine of the angle under which nobody sees the relief of a wall
NORTH = 0.35  # part of the outward direction from which a wall has no sun
USUAL_STOREY = 2.75  # m
BARE_KINDS = (Kind.DARK, Kind.DECKS, Kind.PAINTED)  # nothing shows under their roofs
HIDDEN = Place(  # a wall that nobody comes near
    is_open=lambda u, height: True,
    is_free=lambda u, distance: True,
    ground_at=lambda u, half_width: 0.0,
    sunny=False,
    front=False,
    entrance=False,
    roof_at=lambda u, distance: None,
)


class Dressing:
    """house: see survey.House; written: its line of building_styles.txt."""

    def __init__(self, house, written, road, in_town, rng):
        height = house.topo["hauteur"] or 6
        self.house, self.road, self.rng = house, road, rng
        self.scheme = choose_scheme(house, max(1, round(height / USUAL_STOREY)), written, in_town, rng)
        self.floors = None
        self.seen = self.scheme.kind == Kind.PAINTED and "motif" in written  # its balconies are those of the photo

    @property
    def plinth(self):
        """Painted, when there is no stone."""
        colour = self.scheme.walls.colour
        if self.scheme.stone or self.scheme.kind == Kind.DARK or self.rng.random() < 0.5:
            return Plinth(0, colour)
        return Plinth(0.6, colour * 0.75)

    def measure(self, sides, entrance):
        """Height of the floors: the same ones for all the walls, the first one at the foot of the entrance."""
        if not sides:
            return
        long = [side for side in sides if side.length > 3] or sides
        altitude = (entrance or long[0]).base
        eaves = min(side.base + float(np.min(side.profile.heights[[0, -1]])) for side in long) - altitude
        self.floors = Floors.of(altitude, max(eaves, 2.4), self.house.topo["nombre_d_etages"])

    def cover(self, wall, profile):
        """Boards and stone only, on a wall without openings."""
        self._front(wall, profile, self.scheme, HIDDEN).cover()

    def _front(self, wall, profile, scheme, place, rng=None):
        front = HouseFront if scheme.kind in SINGLE else FlatsFront
        floors = self.floors or Floors(wall.base, USUAL_STOREY, 1)
        return front(wall, profile, scheme, floors, place, rng or self.rng)

    def dress(self, wall, side, is_entrance, is_open, neighbours, roof):
        """is_open: (u, height) nothing against the wall there, above this height."""

        def is_free(u, distance):
            place = side.start + (side.end - side.start) / side.length * u + side.outward * distance
            return not neighbours.contains(shapely.Point(place))

        place = Place(
            is_open=lambda u, height: is_open(min(max(u, 0.05), side.length - 0.05), height),
            is_free=is_free,
            ground_at=side.ground_at,
            sunny=bool(side.outward[1] < NORTH),
            front=self._looks_at_road(side),
            entrance=is_entrance,
            roof_at=roof_over(wall, roof.slopes),
            spans=tuple(spans_along(side, self.house.galleries)) if self.house.galleries and not self.seen else None,
            shop_top=max(
                (top - wall.base for p, top in self.house.shop_fronts if np.linalg.norm(side.middle - p) < 0.55),
                default=-np.inf,
            ),
        )
        front = self._front(wall, side.profile, self.scheme, place)
        front.draw()
        along = (side.end - side.start) / side.length
        for dormer in roof.dormers:
            u, distance = (dormer.foot - side.start) @ along, (dormer.foot - side.start) @ side.outward
            if dormer.on_wall and dormer.outward @ side.outward > 0.9 and -1.3 < distance < 0.8 and 0 < u < side.length:
                front.dormer_window(u, dormer)

    def shows(self, side):
        """Whether a wall can be seen up close from the road: the others are drawn without relief."""
        place = shapely.Point(side.middle)
        if self.road.distance(place) < ALL_AROUND:
            return True
        near = shapely.get_coordinates(self.road.intersection(place.buffer(SEEN_FROM)))
        to_road = near - side.middle
        return bool((to_road @ side.outward > GRAZING * np.hypot(*to_road.T)).any())

    def dress_setback(self, wall, profile):
        """Facade above a lower roof."""
        rng = np.random.default_rng(int(abs(wall.start[0] * 10)) % 99991)
        place = HIDDEN._replace(sunny=bool(wall.outward[1] < NORTH))
        self._front(wall, profile, self.scheme._replace(stone=0.0), place, rng).draw()

    def _looks_at_road(self, side):
        near, far = (shapely.Point(side.middle + side.outward * d) for d in (0, 5))
        distance = self.road.distance(near)
        return bool(distance < IN_SIGHT and self.road.distance(far) < distance - 2.5)

    def under_eaves(self, wall, side, slopes):
        """Rafters, purlins and trusses."""
        profile, scheme = side.profile, self.scheme
        if scheme.kind in BARE_KINDS or side.length < 2.5 or not wall.detailed:
            return
        overhang, wood = scheme.overhang, scheme.beams
        roof_at = roof_over(wall, slopes)
        rise = np.ptp(profile.heights)
        if rise > 0.8:
            timber.purlins(wall, profile, overhang, wood, roof_at)
            if scheme.truss and side.length > 6.5:
                timber.truss(wall, profile, overhang, wood, roof_at)
        elif rise < 0.25:
            timber.rafters(wall, profile, overhang, wood, roof_at)


def roof_over(wall, slopes):
    """(u, distance) -> height of the underside of the roof there, in the frame of the wall; None without any."""

    def roof_at(u, distance):
        place = wall.point(u, 0.0, distance)[:2]
        heights = [
            altitude(plane, *place) - THICKNESS - wall.base
            for outline, plane in slopes
            if outline.contains(shapely.Point(place))
        ]
        return float(min(heights)) if heights else None

    return roof_at
