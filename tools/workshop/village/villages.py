"""The areas of the route that were surveyed up close, seen as a single one by the "geometry" command.

What each part of this folder does:
  tables/          made by hand from street and aerial photos: facades, street furniture, forecourts, building styles
  table_reader.py  reads them, and explains how they are written
  survey.py        buildings of BD TOPO and laser model
  area.py          one area, from its files to its meshes
  houses/          a building: roof, dormers, walls, openings, church
  houses/alpine/   chalets, farms and blocks of flats of the valley of Serre Chevalier: balconies, boards, timbers
  furniture/       everything that stands beside the road: benches, fences, petrol stations, signs, yards
  ramparts/        walls of a fortified town, and the ground they hold
  grounds.py       forecourts and squares
  plants.py        trees and hedges
  drawing/         tools shared by all the drawings: facets, walls, colours, sheet of the shop signs
"""

from copy import copy

import numpy as np
import shapely

from workshop.village.area import Area
from workshop.village.character import Character
from workshop.village.drawing.sign_sheet import SignSheet

AREAS = (
    ("monetier", "Le Monêtier", Character.OLD_VILLAGE),
    ("bourg", "Entrance of Le Bourg-d'Oisans", Character.BUSINESS),
    ("stations", "Petrol stations", Character.BUSINESS),
    ("briancon", "Briançon", Character.FORTIFIED_TOWN),
    ("guibertes", "Les Guibertes", Character.VALLEY),
    ("villeneuve", "Villeneuve", Character.VALLEY),
    ("chantemerle", "Chantemerle", Character.VALLEY),
    ("saint_chaffrey", "Saint-Chaffrey", Character.VALLEY),
)


class Villages:
    def __init__(self, data, areas=AREAS):
        self.areas = []
        for area in areas:
            self.areas.append(Area(data, *area, self.areas))

    @property
    def outside_valley(self):
        """The same areas without those of the valley of Serre Chevalier."""
        others = copy(self)
        others.areas = [area for area in self.areas if area.character != Character.VALLEY]
        return others

    @property
    def zone(self):
        """Where BD TOPO and the laser survey replace the buildings and plants of OpenStreetMap."""
        return shapely.union_all([area.zone for area in self.areas])

    @property
    def footprints(self):
        return [footprint for area in self.areas for footprint in area.footprints]

    @property
    def forecourts(self):
        return [forecourt for area in self.areas for forecourt in area.forecourts]

    def make_room(self, axis, left, half_width):
        """Moves the houses off the road; returns how many were moved, and how many left out."""
        counts = [area.make_room(axis, left, half_width) for area in self.areas]
        return sum(moved for moved, _ in counts), sum(left_out for _, left_out in counts)

    def narrow_alleys(self, streets):
        """In the old villages only."""
        return sum(area.narrow_alleys(streets) for area in self.areas if area.character != Character.BUSINESS)

    @property
    def walled_town(self):
        """Where all the streets are built, however far the route is."""
        return shapely.union_all([area.walled_town for area in self.areas])

    @property
    def old_town(self):
        """Where the ground is paved from one facade to the other."""
        return shapely.union_all([area.old_town for area in self.areas])

    @property
    def town_squares(self):
        """In the old town."""
        return shapely.union_all([area.town_squares for area in self.areas])

    def raise_ramparts(self, route, streets, say):
        """The walls of the fortified town, or None without any."""
        for area in self.areas:
            if area.character == Character.FORTIFIED_TOWN and area.laser:
                return area.raise_ramparts(route, streets, say)
        return None

    def paved_grounds(self, route, with_squares=True):
        return shapely.union_all([area.paved_grounds(route, with_squares) for area in self.areas])

    def without_guardrails(self, route):
        """{1 (left) or -1 (right): mask of the route} beside the log rails, and the forecourts where one drives in."""
        rails = [area.log_rails(route) for area in self.areas]
        forecourts = shapely.union_all([forecourt.outline for forecourt in self.forecourts]).buffer(1.6)
        shapely.prepare(forecourts)
        sides = {}
        for side in (1, -1):
            edge = route.axis + route.left * (side * (route.half_width + 1.0))[:, None]
            sides[side] = np.any([rail[side] for rail in rails], 0) | shapely.contains_xy(forecourts, *edge.T)
        return sides

    def plants(self, axis, bridges, reach=300.0, fronts=None):
        """Trees (x, y, height, radius) and hedges (x, y, height).

        bridges: of the streets, that no tree goes through; fronts: grounds without small trees.
        """
        if fronts is not None:
            fronts = shapely.union_all([fronts, *(forecourt.outline for forecourt in self.forecourts)])
        found = [(np.zeros((0, 4)), np.zeros((0, 3))), *(area.plants(axis, reach, fronts) for area in self.areas)]
        trees, hedges = (np.vstack(plants) for plants in zip(*found, strict=True))
        return trees[~shapely.contains_xy(bridges, *trees[:, :2].T)], hedges

    def lay(self, route, surfaces, tile_facets, tile, font, sign_sheet, say=print):
        """Draws the sheet of the shop signs, then shares all the meshes between the tiles.

        tile_facets: {(column, row): {"village": Facets, "wall": Facets}}; tile: size of the tiles (m).
        """
        if not self.areas:
            return
        signs = SignSheet(set().union(*(area.texts for area in self.areas)), font, sign_sheet)
        for area in self.areas:
            for piece in area.build(route, surfaces, signs, say):
                key = (int(piece.centre[0] // tile), int(piece.centre[1] // tile))
                if key in tile_facets:
                    _drop(piece, tile_facets[key])

    def stations(self, route, east, north):
        """Pumps of each station, in the frame of the game, with their place on the route, in the order of the route."""
        records = []
        for station in (station for area in self.areas for station in area.stations):
            pumps = np.array(station.pumps)
            k = int(route.axis_tree.query(pumps[:, :2].mean(0))[1])
            places = [[round(float(x - east), 2), round(float(z), 2), round(float(north - y), 2)] for x, y, z in pumps]
            records.append({"name": station.name, "km": round(k * route.step / 1000, 2), "pumps": places})
        return sorted(records, key=lambda record: record["km"])


def _drop(piece, tile_facets):
    """Adds a piece to the facets of its tile."""
    shift = np.r_[piece.shift, 0.0]
    for material, mesh in piece.meshes.items():
        tile_facets["village"].triangles(material, mesh.vertices + shift, mesh.triangles, mesh.uv, mesh.colours)
    for obstacle in piece.obstacles:
        a, b = (np.asarray(end) + piece.shift for end in (obstacle.start, obstacle.end))
        low, high = obstacle.bottom, obstacle.top
        tile_facets["wall"].quads("steel", np.r_[a, low], np.r_[b, low], np.r_[b, high], np.r_[a, high])
