"""One building from its foot to its chimneys: roof first, then the walls that fit under it."""

from collections.abc import Callable
from dataclasses import dataclass, field
from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.character import Character
from workshop.village.drawing.mesh import MeshBuilder, Obstacle
from workshop.village.drawing.panel import measure
from workshop.village.drawing.sign_sheet import SignSheet
from workshop.village.drawing.wall import Plinth, Profile, RoadClearance, Wall
from workshop.village.houses import church, imagined, openings, projections, town_facades
from workshop.village.houses.alpine.dressing import Dressing
from workshop.village.houses.alpine.front import HEADROOM
from workshop.village.houses.chimneys import draw_chimneys, draw_roof_windows
from workshop.village.houses.facades import dress
from workshop.village.houses.looks import Nature, choose_looks, valley_looks
from workshop.village.houses.passage import MARGIN, cut, draw_vault, dress_gate, find_passages
from workshop.village.houses.roof import read_roof
from workshop.village.houses.roof_cover import RoofCover
from workshop.village.houses.roof_planes import THICKNESS, altitude, main_axis
from workshop.village.houses.shelter import draw_frame
from workshop.village.houses.steeples import draw_steeple, steeple_of
from workshop.village.landmarks.catalogue import LANDMARKS
from workshop.village.survey import Laser, facade_near

SHOPPING_STREETS = ("Grande Rue", "Rue Mercerie", "Place d'Armes", "Rue Porte Méane")  # of the fortified town
SHOPS_WITHIN = 7.0  # of their axis (m)
LARGE_CHURCH = 100  # m²: with tall windows
BESIDE = (1.4, 2.0, 2.6)  # places where the roof of a neighbour is read, out of the reach of ours (m)
ABOVE_ROOF = 0.1  # room between the roof of a neighbour and an opening of a block (m)
THIN = 0.2  # relief of the claddings of a wall seen from far away
SHORTEST_ROW = 8  # of garages (m)
LARGEST_GATE_HOUSE = 160  # m²: a small building with a street under it


@dataclass
class Site:
    """An area and all that its buildings share."""

    houses: list
    laser: Laser
    ground: Callable  # altitude of the terrain of the game at x, y
    road: shapely.LineString  # axis of the route
    signs: SignSheet
    character: Character
    streets: list  # those that may go under a building, in a fortified town
    church_axis: float = 0.0
    tree: shapely.STRtree = field(init=False)
    street_tree: shapely.STRtree = field(init=False)
    passages: list = field(init=False)  # of the streets, under the buildings

    def __post_init__(self):
        self.tree = shapely.STRtree([house.moved_footprint for house in self.houses])
        self.street_tree = shapely.STRtree([shapely.LineString(s.points[:, :2]) for s in self.streets])
        self.passages = find_passages([house.footprint for house in self.houses], self.streets)
        for house in self.houses:
            if house.key == church.CHURCH:
                self.church_axis = main_axis(house.footprint)

    def around(self, index):
        """Footprint of the buildings that touch this one."""
        near = self.tree.query(self.houses[index].footprint.buffer(1))
        return shapely.union_all([self.houses[k].footprint for k in near if k != index])

    def passages_under(self, index):
        footprint = self.houses[index].footprint
        return [passage for passage in self.passages if passage.strip.intersects(footprint)]

    def shopping_street(self, place):
        """Whether a place is in front of the shops of a fortified town."""
        nearest = self.street_tree.query_nearest(shapely.Point(place), max_distance=SHOPS_WITHIN)
        return any(self.streets[k].name in SHOPPING_STREETS for k in nearest)


class Side(NamedTuple):
    """One wall of a building."""

    start: np.ndarray
    end: np.ndarray
    length: float
    outward: np.ndarray
    base: float  # altitude of the ground floor: that of the highest ground along it, or of the survey
    bottom: float  # altitude of its buried part
    profile: Profile
    soil: np.ndarray  # height of the ground above the ground floor, from the start to the end

    @property
    def middle(self):
        return (self.start + self.end) / 2

    def ground_at(self, u, half_width):
        """Highest ground in front of an opening, from the ground floor (m)."""
        places = np.linspace(max(u - half_width, 0), min(u + half_width, self.length), 5)
        return float(np.interp(places, np.linspace(0, self.length, len(self.soil)), self.soil).max())


def _downhill(sides):
    """Outward direction of the longest of the lowest walls."""
    long = [side for side in sides if side.length > SHORTEST_ROW] or sides
    lowest = min(side.base for side in long)
    return max((side for side in long if side.base < lowest + 0.5), key=lambda side: side.length).outward


class HouseBuilder:
    def __init__(self, site, index):
        self.site, self.house = site, site.houses[index]
        self.footprint = self.house.footprint
        self.nature = Nature.of(self.house, site.character)
        self.passages = site.passages_under(index)
        self.gate = bool(self.passages) and self.footprint.area < LARGEST_GATE_HOUSE  # of the ramparts
        self.neighbours = site.around(index)
        self.rng = np.random.default_rng(self.house.rank * 7919 + 13)
        self.dressing = None  # of the houses of the valley, and of the modern blocks
        if self.house.block or site.character == Character.VALLEY:
            self.rng = np.random.default_rng(int(self.house.key[-10:]))  # does not depend on the other buildings
            if not (self.nature.annex or self.nature.workshop or self.nature.sacred):
                in_town = site.character == Character.FORTIFIED_TOWN
                self.dressing = Dressing(self.house, self.house.written, site.road, in_town, self.rng)
        self.mesh = MeshBuilder(site.signs, in_church=self.nature.sacred)
        self.clearance = RoadClearance(site.road, site.ground, self.house.recess)
        self.roof = self.looks = None
        self.garages_to = None  # direction in which the doors of a row of garages look

    def build(self):
        """The mesh builder, or None when there is nothing to draw."""
        site, house = self.site, self.house
        if landmark := LANDMARKS.get(house.key):
            landmark(self.mesh, site.ground)
            return self.mesh
        if self._is_steeple():
            return self.mesh
        dressing = self.dressing
        overhang = dressing.scheme.overhang if dressing else None
        self.roof = read_roof(site, house, self.neighbours, self.nature.church, self.rng, overhang)
        if self.roof is None:
            return None
        if dressing:
            self.looks = valley_looks(house, dressing, self.rng)
        else:
            self.looks = choose_looks(house, self.nature, self.rng)
        if self.gate:
            self.looks = self.looks.in_stone()
        sides = self._cover()
        if self.nature.shelter:
            draw_frame(self.mesh, self.footprint, self.roof.slopes, site.ground, self.looks.walls.woodwork)
        elif sides:
            entrance = self._entrance(sides)
            if self.nature.garages:
                self.garages_to = _downhill(sides)
            for side in sides:
                self._draw_side(side, side is entrance)
            self._finish()
        return self.mesh

    def _is_steeple(self):
        """Draws the bell tower of a church; True when the building is this tower and nothing else."""
        steeple = steeple_of(self.house)
        if not steeple:
            return False
        draw_steeple(self.mesh, steeple, self.site.ground, main_axis(self.footprint))
        return self.footprint.area < 2 * steeple.width**2

    def _cover(self):
        """The roof. Returns the walls under it, none for a shelter."""
        nature, dressing = self.nature, self.dressing
        cover = RoofCover(self.mesh, self.house, self.roof, self.looks, self.clearance, dressing)
        with_setbacks = not (nature.annex or nature.sacred)
        if dressing:  # the facades set back above a roof have their floors at the same level as the others
            sides = self._sides()
            dressing.measure(sides, self._entrance(sides))
            cover.draw(with_setbacks)
            return sides
        cover.draw(with_setbacks)
        return [] if nature.shelter else self._sides()

    def _finish(self):
        """What goes on the roof and through the building."""
        nature = self.nature
        bare = nature.sacred and self.site.character == Character.VALLEY
        if not bare:
            draw_chimneys(self.mesh, self.house, self.roof, self.looks.walls.colour, nature.annex)
        if self.house.detailed and not nature.annex and not bare:
            draw_roof_windows(self.mesh, self.roof.slopes, self.rng)
        for passage in self.passages:
            if self.footprint.contains(passage.middle):
                draw_vault(self.mesh, passage, self.looks.walls.colour)
        if nature.church:
            church.bell_tower(self.mesh, self.site.ground, self.site.church_axis)

    # ------------------------------------------------ walls
    def _sides(self):
        corners = np.array(self.footprint.exterior.coords)[:-1]
        sides = []
        for start, end in zip(corners, np.roll(corners, -1, 0), strict=True):
            length, _, outward = measure(start, end)
            if length < 0.25:
                continue
            along = start + (end - start) * np.linspace(0, 1, max(2, int(np.ceil(length / 1.5)) + 1))[:, None]
            foot = self.site.ground(*(along + outward * 0.3).T)
            surveyed = facade_near(self.house.facades, (start + end) / 2, 0.6)
            base = float(np.median(foot[[0, -1]]) if surveyed else foot.max())
            bottom = float(min(foot.min(), base)) - 0.9
            profile = self._under_roof(start, end, base, bottom)
            if profile is None:
                continue
            sides.append(Side(start, end, length, outward, base, bottom, profile, foot - base))
            top = base + min(float(np.median(profile.heights)), 6.0)
            self._stop_cars(sides[-1], bottom, top)
        return sides

    def _openings(self, side):
        return [opening for passage in self.passages if (opening := passage.opening(side))]

    def _stop_cars(self, side, bottom, top):
        """Along the whole wall, except where a street goes through."""
        if not self.passages:
            self.mesh.obstacles.append(Obstacle(side.start, side.end, bottom, top))
            return
        open_part = shapely.union_all([passage.clearance for passage in self.passages])
        closed = shapely.LineString([side.start, side.end]).difference(open_part)
        for part in [] if closed.is_empty else shapely.get_parts(closed):
            self.mesh.obstacles.append(Obstacle(*np.array(part.coords)[[0, -1]], bottom, top))

    def _under_roof(self, start, end, base, bottom):
        """Profile of a wall, up to the underside of the slopes above it; None without any."""
        length, along, outward = measure(start, end)
        foot = shapely.LineString([start - outward * 0.07 + along * 0.02, end - outward * 0.07 - along * 0.02])
        spans = []
        for outline, plane in self.roof.slopes:
            common = outline.intersection(foot)
            for part in getattr(common, "geoms", [common]):
                if part.geom_type == "LineString" and part.length > 0.02:
                    ends = np.array(part.coords)[[0, -1]]
                    spans.append(sorted(((p - start) @ along, altitude(plane, *p) - THICKNESS - base) for p in ends))
        if not spans:
            return None
        spans.sort()
        points = [(0.0, spans[0][0][1]), *(p for span in spans for p in span), (length, spans[-1][-1][1])]
        points = np.array([(min(max(u, 0), length), max(v, bottom - base + 1.2)) for u, v in points])
        outline = shapely.Polygon(np.vstack([[0, bottom - base], [length, bottom - base], points[::-1]]))
        return Profile(outline if outline.is_valid else outline.buffer(0), points[:, 0], points[:, 1])

    def _is_open(self, side, u=None):
        """No neighbour in front of the wall, at the place u or in its middle."""
        place = side.middle if u is None else side.start + (side.end - side.start) / side.length * u
        return not self.neighbours.contains(shapely.Point(place + side.outward * 0.7))

    def _rises_above(self, side, u, height):
        """Whether this height of the wall of a block is above the roof of the neighbour that touches it, at u."""
        if not self.house.block:
            return False
        place = side.start + (side.end - side.start) / side.length * u
        roof = max(self.site.laser.surface_at(*(place + side.outward * distance)) for distance in BESIDE)
        return side.base + height > roof + ABOVE_ROOF

    def _entrance(self, sides):
        """Side of the main door: near the road and long."""
        possible = [side for side in sides if side.length > 2 and self._is_open(side)]
        road = self.site.road
        return min(
            possible, key=lambda side: road.distance(shapely.Point(side.middle)) - side.length * 0.3, default=None
        )

    def _draw_side(self, side, is_entrance):
        walls, plinth, profile = self.looks.walls, self.looks.plinth, side.profile
        passages = self._openings(side)

        def open_at(u, height=0.0):
            clear = self._is_open(side, u) or self._rises_above(side, u, height)
            return clear and all(abs(u - p.middle) > p.half + MARGIN for p in passages)

        surveyed = facade_near(self.house.facades, side.middle, 0.6)
        finish = surveyed.finish(walls.colour, walls.material) if surveyed else walls
        detailed = self.house.detailed and (not self.dressing or self.dressing.shows(side))
        wall = Wall(self.mesh, side.start, side.end, side.base, finish, detailed, self.clearance)
        if self.house.block and not detailed:
            wall.relief = THIN
        if surveyed:
            plinth = surveyed.style.plinth or Plinth(plinth.height, finish.colour * 0.75)
            dress(wall, surveyed, profile, side.bottom - side.base)
        elif self.dressing:
            if side.length > 1.6 and open_at(side.length / 2, float(profile.heights.max()) - HEADROOM):
                self.dressing.dress(wall, side, is_entrance, open_at, self.neighbours, self.roof)
                self.dressing.under_eaves(wall, side, self.roof.slopes)
            else:
                self.dressing.cover(wall, profile)
        elif self._is_open(side) and not self.gate:
            self._imagine(wall, side, is_entrance, open_at)
        for opening in passages:
            cut(wall, opening)
            if self.gate:
                dress_gate(wall, opening, profile.height(opening.middle))
        wall.fill(profile.outline, plinth)
        level = np.ptp(profile.heights) < 0.3
        if self.house.detailed and side.length > 5 and self._is_open(side) and level and not self.nature.annex:
            u = 0.25 if self.rng.random() < 0.5 else side.length - 0.25
            projections.downpipe(wall, u, float(profile.heights[0]))

    def _imagine(self, wall, side, is_entrance, open_at):
        nature, profile = self.nature, side.profile
        if nature.sacred:
            if side.length > 4.5:
                self._sacred_facade(wall, profile, is_entrance)
        elif nature.workshop:
            if side.length > 12 and self.house.written.get("doors") == "glazed":
                imagined.glazed_doors(wall, profile, open_at)
            elif side.length > 4:
                imagined.workshop(wall, profile, self.rng, open_at)
        elif side.length > 1.6:
            if nature.garages and side.length > SHORTEST_ROW and side.outward @ self.garages_to > 0.5:
                imagined.garages(wall, profile, open_at)
            elif nature.annex:
                imagined.annex(wall, profile, self.rng, is_entrance)
            else:
                storeys = self.house.topo["nombre_d_etages"]
                if self.site.character == Character.FORTIFIED_TOWN:
                    shops = self.site.shopping_street(side.middle + side.outward)
                    facade = town_facades.TownFacade(wall, profile, storeys, self.rng, open_at)
                    facade.ground_at = side.ground_at
                    facade.draw_in_town(is_entrance, shops)
                else:
                    facade = imagined.HouseFacade(wall, profile, storeys, self.rng, open_at)
                    facade.ground_at = side.ground_at
                    facade.draw(is_entrance)

    def _sacred_facade(self, wall, profile, is_entrance):
        """Church: large splayed windows; chapel: small ones, or only the door."""
        length = wall.length
        count = max(1, int(length // 6))
        middles = [length * (i + 0.5) / count for i in range(count)]
        if self.nature.church:
            for u in middles:
                if profile.height(u) > 8.3:
                    church.splayed_window(wall, u, 4.6, 1.5, 3.2)
        elif is_entrance:
            openings.arched_door(wall, length / 2 - 0.7, 0, 1.4, 2.6)
        elif self.site.character == Character.VALLEY and self.footprint.area > LARGE_CHURCH:
            for u in middles:
                if profile.height(u) > 5.6:
                    openings.window(wall, u - 0.45, 2.9, 0.9, 2.1, framed=True, rise=0.45)
        else:
            for u in middles:
                if profile.height(u) > 3.6:
                    openings.window(wall, u - 0.3, 1.8, 0.6, 1.4, framed=True, rise=0.3)
