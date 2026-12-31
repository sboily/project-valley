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
from workshop.village.drawing.panel import axes
from workshop.village.drawing.sign_sheet import SignSheet
from workshop.village.furniture import landmarks

AREAS = (
    ("monetier", "Le Monêtier", Character.OLD_VILLAGE),
    ("bourg", "Entrance of Le Bourg-d'Oisans", Character.BUSINESS),
    ("stations", "Petrol stations", Character.BUSINESS),
    ("sainte_catherine", "Briançon – Sainte-Catherine", Character.OLD_VILLAGE),
    ("briancon", "Briançon", Character.FORTIFIED_TOWN),
    ("guibertes", "Les Guibertes", Character.VALLEY),
    ("villeneuve", "Villeneuve", Character.VALLEY),
    ("chantemerle", "Chantemerle", Character.VALLEY),
    ("saint_chaffrey", "Saint-Chaffrey", Character.VALLEY),
    ("serre_barbin", "Le Serre-Barbin", Character.VALLEY),
    ("lauzet", "Le Lauzet and Les Boussardes", Character.VALLEY),
    ("casset", "Le Casset", Character.VALLEY),
)
OPEN_ROAD = 26.0  # length of road without a guardrail on each side of the old cabin (m)


class Villages:
    def __init__(self, data):
        self.areas = []
        for area in AREAS:
            self.areas.append(Area(data, *area, self.areas))
        self.texts = set().union(*(area.texts for area in self.areas))  # of all the shop signs

    def around(self, line, distance):
        """Only the areas that come this close to a road (m). Their shop signs keep their places on the shared sheet."""
        others = copy(self)
        others.areas = [area for area in self.areas if shapely.distance(area.extent, line) < distance]
        return others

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
        """{1 (left) or -1 (right): mask of the route} beside the log rails, the forecourts where one drives in,
        and the old cabin of Le Monêtier, that no rail hides."""
        rails = [area.log_rails(route) for area in self.areas]
        forecourts = shapely.union_all([forecourt.outline for forecourt in self.forecourts]).buffer(1.6)
        cabins = [(values[0], values[1]) for area in self.areas for kind, values in area.entries if kind == "old_cabin"]
        open_ground = shapely.union_all([forecourts, shapely.MultiPoint(cabins).buffer(OPEN_ROAD)])
        shapely.prepare(open_ground)
        sides = {}
        for side in (1, -1):
            edge = route.axis + route.left * (side * (route.half_width + 1.0))[:, None]
            sides[side] = np.any([rail[side] for rail in rails], 0) | shapely.contains_xy(open_ground, *edge.T)
        return sides

    @property
    def clearings(self):
        """Outlines of the ground where no plant hides the bus shelters."""
        return [shape for area in self.areas for shape in area.clearings]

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

        tile_facets: {(column, row): {"village": Facets, "wall": Facets}}; tile: size of the tiles (m); sign_sheet: file
        of the sheet, or None when it is already there.
        """
        if not self.areas:
            return
        signs = SignSheet(self.texts, font, sign_sheet)
        for area in self.areas:
            for piece in area.build(route, surfaces, signs, say):
                key = (int(piece.centre[0] // tile), int(piece.centre[1] // tile))
                if key in tile_facets:
                    piece.lay_into(tile_facets[key])

    def stations(self, route, east, north):
        """Pumps of each station, in the frame of the game, with their place on the route, in the order of the route."""
        records = []
        for station in (station for area in self.areas for station in area.stations):
            pumps = np.array(station.pumps)
            k = int(route.axis_tree.query(pumps[:, :2].mean(0))[1])
            places = [[round(float(x - east), 2), round(float(z), 2), round(float(north - y), 2)] for x, y, z in pumps]
            records.append({"name": station.name, "km": round(k * route.step / 1000, 2), "pumps": places})
        return sorted(records, key=lambda record: record["km"])

    def message_boards(self, route, east, north):
        """What the game lights up of the electronic boards: middle of the screen, in the frame of the game, heading in
        degrees from the north, width and height."""
        records = []
        for spot in (spot for area in self.areas for spot in area.message_boards):
            x, y = spot.centre + axes(spot.heading)[1] * landmarks.SCREEN_AHEAD
            level = spot.base + landmarks.SCREEN_LEVEL + landmarks.SCREEN[1] / 2
            place = [round(float(value), 2) for value in (x - east, level, north - y)]
            km = round(int(route.axis_tree.query(spot.centre)[1]) * route.step / 1000, 2)
            records.append({"km": km, "place": place, "heading": round(spot.heading, 1), "size": landmarks.SCREEN})
        return records
