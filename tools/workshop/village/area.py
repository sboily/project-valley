"""One area surveyed up close: its houses, its furniture, its grounds and its plants."""

import multiprocessing

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.village import grounds
from workshop.village.along_road import SIDES, RoadLine
from workshop.village.drawing.mesh import Piece
from workshop.village.furniture import banners, street
from workshop.village.furniture.furnisher import Furnisher
from workshop.village.houses.house import HouseBuilder, Site
from workshop.village.plants import read_plants
from workshop.village.survey import Laser, read_houses
from workshop.village.table_reader import points, read_facades, read_furniture

EDGE = 12  # of the laser survey, left out (m)
DETAILED_WITHIN = 130  # of the road (m)
PROCESSES = 10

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
    """name: of its folder in data/ and of its tables; without this folder, it has furniture only."""

    def __init__(self, data, name, title):
        self.name, self.title = name, title
        self.entries = read_furniture(name)
        self.forecourts = grounds.read_forecourts(self.entries)
        self.stations = []
        self.facades, self.houses, self.left_out = {}, [], []
        self.laser, self.zone = None, shapely.Polygon()
        folder = data / name
        if folder.exists():
            self.laser = Laser(folder / "laser.npz")
            self.zone = self.laser.zone(EDGE)
            self.facades, removed = read_facades(name)
            houses, self.left_out = read_houses(folder, self.facades, removed)
            self.houses = [house for house in houses if self.zone.contains(house.footprint)]

    @property
    def footprints(self):
        return [house.moved_footprint for house in self.houses]

    @property
    def texts(self):
        """Of all the shop signs."""
        facades = [facade for group in self.facades.values() for facade in group]
        texts = {part.text.strip() for facade in facades for part in facade.parts if part.letter == "E"} - {""}
        return texts.union(*({**street.TEXTS, **banners.TEXTS}.get(kind, ()) for kind, _ in self.entries))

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
        tree, narrowed = shapely.STRtree(self.footprints), 0
        for alley in streets:
            places = shapely.points(alley.points[:, :2])
            inside = shapely.within(places, self.zone)
            if alley.level or not inside.any():
                continue
            _, distance = tree.query_nearest(places[inside], return_distance=True, all_matches=False)
            distance = distance[distance > 0.4]
            if len(distance) and (free := max(1.3, float(np.percentile(distance, 8)) - 0.2)) < alley.half_width:
                alley.half_width = free
                narrowed += 1
        return narrowed

    def paved_grounds(self, route, with_squares=True):
        return grounds.paved_grounds(self.entries, RoadLine(route), with_squares)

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
        return read_plants(self.laser, self.footprints + self.left_out, axis, reach, fronts)

    # ------------------------------------------------ meshes
    def build(self, route, surfaces, signs, say=print):
        """All the pieces of the area: the houses, then the furniture."""
        axis = shapely.LineString(route.axis)
        return [
            *(self._build_houses(route, axis, signs, say) if self.houses else ()),
            *self._furnish(route, axis, surfaces, signs, say),
        ]

    def _build_houses(self, route, axis, signs, say):
        shapely.prepare(axis)
        for house in self.houses:
            house.detailed = bool(shapely.distance(house.moved_footprint, axis) < DETAILED_WITHIN)
        site = Site(self.houses, self.laser, route.ground, axis, signs, business_area=self.name != "monetier")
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

    def _furnish(self, route, axis, surfaces, signs, say):
        if self.laser:
            near = self.zone
        else:
            near = shapely.union_all([forecourt.outline for forecourt in self.forecourts]).buffer(60)
        furnisher = Furnisher(route, surfaces, near.intersection(axis.buffer(60)), self.footprints, signs, say)
        furnisher.furnish(self.entries)
        self.stations = furnisher.stations
        pieces, length = furnisher.pieces, furnisher.fence_length
        say(f"{self.title}, street furniture: {len(pieces)} items, {length:.0f} m of fences and low walls")
        return pieces
