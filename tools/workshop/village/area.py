"""One area surveyed up close: its houses, its furniture, its grounds and its plants."""

import json
import multiprocessing

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.village import grounds
from workshop.village.along_road import SIDES, RoadLine
from workshop.village.character import WITH_BLOCKS, Character
from workshop.village.drawing.mesh import Piece
from workshop.village.drawing.panel import axes
from workshop.village.furniture import banners, street
from workshop.village.furniture.catalogue import SEEN_FROM_ROAD
from workshop.village.furniture.furnisher import Furnisher
from workshop.village.houses.alpine.galleries import attach_galleries
from workshop.village.houses.alpine.scheme import FLATS_AREA, date_houses, is_block
from workshop.village.houses.house import HouseBuilder, Site
from workshop.village.plants import read_plants
from workshop.village.ramparts import masonry
from workshop.village.ramparts.ground import raise_ramparts
from workshop.village.survey import Laser, read_houses
from workshop.village.table_reader import points, read_facades, read_furniture, read_styles

EDGE = 12  # of the laser survey, left out (m)
DETAILED_WITHIN = 130  # of the road (m)
FLATS_DETAILED_WITHIN = 220  # the modern blocks of flats, which show from further away (m)
PROCESSES = 10
AROUND_RAMPARTS = 60  # the streets are all built up to this distance from them (m)
AWAY_FROM_ROUTE = 2.5  # no rampart is closer to the edge of the main road (m)

_site = (
    None  # only in the processes that build the houses: a function of the ground cannot be sent to them, only inherited
)


def _share(site):
    global _site
    _site = site


def _build_house(index):
    mesh = HouseBuilder(_site, index).build()
    return mesh and (mesh.meshes(), mesh.obstacles)


class Area:
    """name: of its folder in data/ and of its tables; without this folder, it has furniture only.

    neighbours: areas already read, which may touch this one.
    """

    def __init__(self, data, name, title, character, neighbours=()):
        self.name, self.title, self.character = name, title, character
        self.folder = data / name
        self.ramparts = None
        self.entries = read_furniture(name)
        self.forecourts = grounds.read_forecourts(self.entries)
        self.stations, self.message_boards = [], []
        self.facades, self.houses, self.left_out = {}, [], []
        self.balconies = []  # light constructions drawn with the block that they touch
        self.laser, self.zone = None, shapely.Polygon()
        if self.folder.exists():
            self.laser = Laser(self.folder / "laser.npz")
            self.zone = self.laser.zone(EDGE)
            self.facades, removed, cuts = read_facades(name)
            houses, self.left_out = read_houses(self.folder, self.facades, removed, cuts)
            self.houses = [house for house in houses if self.zone.contains(house.footprint)]
            if character == Character.VALLEY:
                self._adopt([house for house in houses if not self.zone.contains(house.footprint)], neighbours)
                self.houses = attach_galleries(self.houses)
                self._describe()
            else:
                self._describe()
            if character in WITH_BLOCKS:
                self._find_blocks()

    def _adopt(self, across, neighbours):
        """Adds the houses that stand across the edge, unless they belong to another area; leaves out the canopies."""
        surveyed = self.laser.zone(1)
        taken = shapely.union_all([house.footprint.buffer(-0.5) for area in neighbours for house in area.buildings])
        shapely.prepare(taken)
        self.houses += [
            house
            for house in across
            if house.footprint.intersects(self.zone)
            and surveyed.contains(house.footprint)
            and not taken.intersects(house.footprint)
        ]
        forecourts = shapely.union_all([yard.outline for area in neighbours for yard in area.forecourts])
        self.houses = [house for house in self.houses if not house.footprint.buffer(-1.0).intersects(forecourts)]

    def _describe(self):
        """Year of all the houses, and what is written about them."""
        styles = read_styles()
        for rank, house in enumerate(self.houses):
            house.rank, house.written = rank, styles.get(house.key[-10:], {})
        date_houses(self.houses)

    def _find_blocks(self):
        """Modern blocks around the old streets: they take the light constructions that touch them as balconies."""
        old_town = self.old_town
        for house in self.houses:
            house.block = is_block(house) and not old_town.intersects(house.footprint)
        every, self.houses = self.houses, attach_galleries(self.houses, only_to_blocks=True)
        kept = {house.rank for house in self.houses}
        self.balconies = [house for house in every if house.rank not in kept]

    @property
    def extent(self):
        """All the ground that this area describes."""
        return shapely.union_all([self.zone, *(forecourt.outline for forecourt in self.forecourts)])

    @property
    def buildings(self):
        """All that BD TOPO has there: the houses, and the balconies of the blocks."""
        return sorted([*self.houses, *self.balconies], key=lambda house: house.rank)

    @property
    def footprints(self):
        return [building.moved_footprint for building in self.buildings]

    @property
    def texts(self):
        """Of all the shop signs."""
        facades = [facade for group in self.facades.values() for facade in group]
        texts = {part.text.strip() for facade in facades for part in facade.parts if part.letter == "E"} - {""}
        return texts.union(*({**street.TEXTS, **banners.TEXTS}.get(kind, ()) for kind, _ in self.entries))

    # ------------------------------------------------ ramparts
    @property
    def walled_town(self):
        if self.character != Character.FORTIFIED_TOWN or not self.laser:
            return shapely.Polygon()
        walls = json.loads((self.folder / "walls.json").read_text())
        lines = [shapely.LineString(wall["line"]) for wall in walls if wall["tags"]["barrier"] == "city_wall"]
        return shapely.union_all(lines).convex_hull.buffer(AROUND_RAMPARTS).intersection(self.zone)

    @property
    def old_town(self):
        return grounds.old_town(self.entries)

    @property
    def town_squares(self):
        built = [house.footprint.buffer(0.02) for house in self.houses]
        return grounds.town_squares(self.entries).difference(shapely.union_all(built))

    def raise_ramparts(self, route, streets, say):
        road = route.plan().intersection(self.zone.buffer(50))
        away = road.buffer(float(route.half_width.max()) + AWAY_FROM_ROUTE)
        self.ramparts = raise_ramparts(self.folder, self.laser, away, streets)
        walls = self.ramparts.walls
        length, gates = (sum(map(len, lists)) for lists in ([w.line for w in walls], [w.gates for w in walls]))
        say(f"{self.title}: {len(walls)} ramparts and retaining walls, {length} m, {gates} gates")
        return self.ramparts

    # ------------------------------------------------ before the streets and the relief
    def make_room(self, axis, left, half_width):
        """Moves by a few decimetres the walls that the road of the game, a little wider than the real one, would cut.

        Returns the number of houses moved, and of those left out because they stand too far on the road.
        """
        tree = cKDTree(axis)
        moved, kept = 0, []
        for house in self.houses:
            edge = np.array(house.footprint.segmentize(1.0).exterior.coords)
            distance, k = tree.query(edge)
            excess = half_width[k] + 0.3 - np.abs(np.einsum("ij,ij->i", edge - axis[k], left[k]))
            excess[distance > 12] = -9
            i = int(excess.argmax())
            if excess[i] > 2.5:
                continue
            kept.append(house)
            if excess[i] > 0:
                centre, k = np.array(house.footprint.centroid.coords[0]), k[i]
                house.recess = left[k] * np.sign((centre - axis[k]) @ left[k]) * excess[i]
                moved += 1
        left_out = len(self.houses) - len(kept)
        self.houses = kept
        return moved, left_out

    def narrow_alleys(self, streets):
        """Alleys brought back to the free width between the houses; returns their number."""
        if self.name in ("briancon", "sainte_catherine"):
            self._clear_alley_corners(streets)
        tree, narrowed = shapely.STRtree(self.footprints), 0
        for alley in streets:
            places = shapely.points(alley.points[:, :2])
            inside = shapely.within(places, self.zone)
            if alley.level or not inside.any():
                continue
            _, distance = tree.query_nearest(places[inside], return_distance=True, all_matches=False)
            distance = distance[distance > 0.4]
            free = float(np.percentile(distance, 8)) if len(distance) else np.inf
            if self.name in ("briancon", "sainte_catherine") and not alley.private and alley.half_width < 3:
                # The narrowest corner sets the width, even on a long street. A through passage
                # is cut into the building later, so do not narrow its approaches to zero.
                line = shapely.LineString(alley.points[:, :2])
                near = tree.query(line, "dwithin", alley.half_width)
                clear = shapely.distance(tree.geometries[near], line)
                clear = clear[(clear > 0.05) & (clear < alley.half_width - 0.45)]
                if len(clear):
                    free = min(free, clear.min())
            width = max(1.3, free - 0.2)
            if width < alley.half_width:
                alley.half_width = width
                narrowed += 1
        return narrowed

    def _clear_alley_corners(self, streets):
        """A corner can be closer to a bend than either sample of the centre line.

        Keep the car's mirrors clear on either side. Move the entire house, including its
        shop and collision walls. Leave covered passages and buildings on the main road alone.
        """
        roads = shapely.STRtree([shapely.LineString(s.points[:, :2]) for s in streets if not s.private and not s.level])
        # The long commercial block by Le Prorel overlooks both legs of a tight bend.
        # Clear both the front overhang and the inside rear wheel, keeping the shop with its wall.
        corner = shapely.Point(986472.5, 6428694.6)
        for house in self.houses:
            if house.recess.any() or house.facades:
                continue
            footprint = house.footprint
            if footprint.area > 500 and footprint.distance(corner) < 0.3:
                house.recess += np.array([0.88, -0.78])
                footprint = house.moved_footprint
            for _ in range(3):
                road = roads.geometries[roads.nearest(footprint)]
                distance = road.distance(footprint)
                if distance < 0.05 or distance >= 1.17:
                    break
                a, b = shapely.get_coordinates(shapely.shortest_line(road, footprint))
                move = (1.18 / distance - 1) * (b - a)
                if np.linalg.norm(house.recess + move) > 1.2:
                    break
                house.recess += move
                footprint = house.moved_footprint

    def paved_grounds(self, route, with_squares=True):
        return grounds.paved_grounds(self.entries, RoadLine(route), with_squares)

    @property
    def clearings(self):
        """Ground around the bus shelters and what must be seen from the road."""
        shapes = []
        for kind, (east, north, *rest) in (entry for entry in self.entries if entry.kind in SEEN_FROM_ROAD):
            aside, behind, ahead = SEEN_FROM_ROAD[kind]
            along, outward = axes(rest[0])
            corners = ((-aside, -behind), (aside, -behind), (aside, ahead), (-aside, ahead))
            shapes.append(shapely.Polygon([(east, north) + along * u + outward * d for u, d in corners]))
        return shapes

    def log_rails(self, route):
        """{side: points of the route where a log rail replaces the metal guardrail}"""
        road = RoadLine(route)
        lined = {side: np.zeros(len(route.axis), bool) for side in SIDES.values()}
        for kind, values in self.entries:
            if kind == "log_rail":
                side, _, *ends = values
                ranks = road.between(points(ends))
                lined[SIDES[side]][max(ranks[0] - 1, 0) : ranks[-1] + 2] = True
        return lined

    def plants(self, axis, reach, fronts):
        """Trees (x, y, height, radius) and hedges (x, y, height)."""
        if self.laser is None:
            return np.zeros((0, 4)), np.zeros((0, 3))
        axis = axis.intersection(self.zone.buffer(400))
        trees, hedges = read_plants(self.laser, self.footprints + self.left_out, axis, reach, fronts)
        # in the old town, the echoes come from blinds, lamps and terraces; elsewhere, from bus shelters
        no_plant = shapely.union_all([self.old_town, *self.clearings])
        return tuple(plants[~shapely.contains_xy(no_plant, *plants[:, :2].T)] for plants in (trees, hedges))

    # ------------------------------------------------ meshes
    def build(self, route, surfaces, signs, say=print):
        """All the pieces of the area: the houses, then the furniture."""
        axis = route.plan()
        return [
            *(self._build_houses(route, axis, signs, say) if self.houses else ()),
            *(masonry.build(self.ramparts, route) if self.ramparts else ()),
            *self._furnish(route, axis, surfaces, signs, say),
        ]

    def _build_houses(self, route, axis, signs, say):
        old_town = self.old_town
        shapely.prepare(axis)
        shapely.prepare(old_town)
        for house in self.houses:
            house.detailed = bool(shapely.distance(house.moved_footprint, axis) < DETAILED_WITHIN)
            house.in_old_town = bool(shapely.intersects(house.footprint, old_town))
            house.detailed |= house.in_old_town
            if (house.block or self.character == Character.VALLEY) and house.footprint.area > FLATS_AREA:
                house.detailed = bool(shapely.distance(house.moved_footprint, axis) < FLATS_DETAILED_WITHIN)
        streets = self._streets(route) if self.name in ("briancon", "sainte_catherine") else []
        if streets:
            # Beyond the itinerary the player can still drive right up to a facade.
            frontages = shapely.STRtree([shapely.LineString(s.points[:, :2]) for s in streets if not s.private])
            for house in self.houses:
                house.detailed |= bool(len(frontages.query(house.moved_footprint, "dwithin", distance=18)))
        site = Site(self.houses, self.laser, route.soil, axis, signs, self.character, streets)
        with multiprocessing.get_context("fork").Pool(PROCESSES, _share, (site,)) as pool:
            built = pool.map(_build_house, range(len(self.houses)), chunksize=6)
        pieces = [
            Piece(np.array(house.footprint.centroid.coords[0]), *result, house.recess)
            for house, result in zip(self.houses, built, strict=True)
            if result
        ]
        triangles = sum(len(mesh.triangles) for piece in pieces for mesh in piece.meshes.values())
        say(
            f"{self.title} : {len(self.houses)} buildings, "
            f"of which {sum(house.detailed for house in self.houses)} detailed "
            f"and {sum(bool(house.facades) for house in self.houses)} surveyed, {triangles / 1e3:.0f} k triangles"
        )
        return pieces

    def _streets(self, route):
        """Those of the area that a car can take."""
        return [s for s in route.streets if shapely.intersects(self.zone, shapely.LineString(s.points[:, :2]))]

    def _furnish(self, route, axis, surfaces, signs, say):
        if self.laser:
            near = self.zone
        else:
            near = shapely.union_all([forecourt.outline for forecourt in self.forecourts]).buffer(60)
        furnisher = Furnisher(route, surfaces, near.intersection(axis.buffer(60)), self.footprints, signs, say)
        furnisher.furnish(self.entries)
        self.stations, self.message_boards = furnisher.stations, furnisher.message_boards
        pieces, length = furnisher.pieces, furnisher.fence_length
        say(f"{self.title}, street furniture: {len(pieces)} items, {length:.0f} m of fences and low walls")
        return pieces
