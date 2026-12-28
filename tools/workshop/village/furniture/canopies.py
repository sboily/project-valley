"""Canopies of the petrol stations, by the style that their line in the table of furniture gives.

"red" and "white": the large canopy of petrol_station.py. The stations of the Serre Chevalier valley have their own:
"hexagon" (Le Monêtier-les-Bains), "timber" (Villeneuve) and "posts" (Le Moulin Baron).
"""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import BLACK, CONCRETE, GREY, RED, STAINLESS, WHITE, linear
from workshop.village.drawing.outlines import triangulate
from workshop.village.drawing.panel import Panel
from workshop.village.drawing.sign_sheet import stick_image
from workshop.village.furniture.petrol_station import HEADROOM, STYLES, LargeCanopy, Shelter, draw_island, draw_pump
from workshop.village.furniture.spot import Box, Spot

ON_ISLAND = 0.17  # height of what stands on an island (m)
NAVY = linear("1c4fa3")  # the background of the image "station"
BRICK = linear("b0402c")
ORANGE = linear("d8571c")
TIMBER, PLANKS = linear("5a3822"), linear("94693f")
TILES = linear("8f8778")


class Island(NamedTuple):
    """Island of a canopy, in its frame: metres along the road, and across it, from its middle."""

    along: float
    across: float
    length: float
    pumps: tuple  # how far each one is from the middle of the island
    pillars: tuple  # the same
    crosswise: bool = False  # at right angles to the road
    has_bin: bool = True


class SmallCanopy(Shelter):
    """A roof on pillars, over one or two islands."""

    islands = ()
    colour = RED  # of the pumps and of the hoops

    def draw(self):
        self._roof()
        for island in self.islands:
            self._island(island)

    def _roof(self):
        raise NotImplementedError

    def _pillar(self, place):
        raise NotImplementedError

    def _on(self, island, distance):
        """A place on an island, at a distance from its middle."""
        aside = (0, distance) if island.crosswise else (distance, 0)
        return self._at(island.along + aside[0], island.across + aside[1])

    def _island(self, island):
        mesh, z = self.mesh, self.spot.base
        direction = self.outward if island.crosswise else self.along
        draw_island(mesh, self._on(island, 0), direction, z, island.length, colour=self.colour)
        for distance in island.pillars:
            self._pillar(self._on(island, distance))
        for distance in island.pumps:
            place = self._on(island, distance)
            draw_pump(mesh, place, direction, z + ON_ISLAND, self.colour)
            self.pumps.append((*place, z))
        if island.has_bin:
            place = self._on(island, island.length / 2 - 0.95)
            mesh.block("v_lacquer", place, direction, (0.2, 0.2), (z + ON_ISLAND, z + 1.15), WHITE * 0.9)

    def obstacles(self):
        walls = []
        for island in self.islands:
            heading = self.spot.heading + (90 if island.crosswise else 0)
            spot = Spot(self.mesh, self._on(island, 0), heading, self.spot.base)
            walls += spot.obstacles([Box(island.length / 2, 0.5, 2.2)])
        return walls

    # ------------------------------------------------ roofs
    def _outline(self, corners):
        """Polygon from corners given along and across the canopy."""
        return shapely.Polygon([self._at(*corner) for corner in corners])

    def _ceiling(self, material, outline, height, colour):
        w = triangulate(outline)[::-1]  # seen from below
        self.mesh.triangles(material, np.c_[w, np.full(len(w), self.spot.base + height)], w, colour)

    def _sides(self, outline):
        """A panel for each side of a flat roof, seen from outside."""
        corners = np.array(shapely.geometry.polygon.orient(outline).exterior.coords)
        return [Panel(self.mesh, a, b, self.spot.base) for a, b in zip(corners[:-1], corners[1:], strict=True)]

    def _faces_road(self, side):
        return side.outward @ self.outward > 0.3


class Hexagon(SmallCanopy):
    """Blue hexagon that leans over the forecourt from two red pillars, on the side of the road."""

    colour = NAVY
    islands = (Island(-0.3, 2.45, 8.6, (-2.2, -3.4), (-0.2, 3.1), has_bin=False),)

    def _roof(self):
        turn, radius = np.radians(60 * np.arange(6)), self.length / 2
        outline = self._outline(radius * np.c_[np.cos(turn), np.sin(turn)])
        base = self.spot.base
        self.mesh.slab("v_plaster", outline.buffer(-0.12), (base + HEADROOM + 0.6, base + HEADROOM + 0.72), GREY)
        self._ceiling("v_lacquer", outline, HEADROOM, WHITE)
        for side in self._sides(outline):
            side.box("v_lacquer", (0, side.length), (HEADROOM, HEADROOM + 1.0), (-0.12, 0), NAVY, sides="fkt")
            if self._faces_road(side):
                stick_image(side, "station", side.length / 2 - 1.8, HEADROOM + 0.2, 3.6, 0.6, 0.02)
        self._ceiling_lamps([(a, b) for a in (-1.8, 1.8) for b in (-1.5, 1.2)])

    def _pillar(self, place):
        z = self.spot.base
        self.mesh.block("v_plaster", place, self.along, (0.2, 0.2), (z + 0.1, z + HEADROOM + 0.05), BRICK)


class Posts(SmallCanopy):
    """Flat white roof edged with red, on four thin posts, over a single pump."""

    islands = (Island(0.3, 0, 3.8, (-0.8,), ()),)

    def _roof(self):
        along, across, base = self.length / 2, self.width / 2, self.spot.base
        outline = self._outline([(-along, -across), (along, -across), (along, across), (-along, across)])
        roof = outline.buffer(-0.1, join_style="mitre")
        self.mesh.slab("v_metal", roof, (base + HEADROOM + 0.5, base + HEADROOM + 0.6), linear("d5d4cf"))
        self._ceiling("v_ribbed", outline, HEADROOM + 0.18, WHITE * 0.9)
        for side in self._sides(outline):
            levels = HEADROOM, HEADROOM + 0.85
            side.box("v_lacquer", (0, side.length), levels, (-0.1, 0), WHITE, sides="fkt")
            for low, high in ((0.02, 0.27), (0.33, 0.38)):
                side.face("v_lacquer", (0, side.length), (HEADROOM + low, HEADROOM + high), 0.01, RED)
            if self._faces_road(side) or abs(side.outward @ self.along) > 0.9:
                stick_image(side, "fuel_red", side.length / 2 - 1.27, HEADROOM + 0.42, 2.55, 0.4, 0.015)
        for a in (-1, 0, 1):  # beams under the sheets
            half = (0.07, across - 0.12)
            levels = base + HEADROOM, base + HEADROOM + 0.17
            self.mesh.block("v_lacquer", self._at(a * (along - 0.5), 0), self.along, half, levels, GREY, underside=True)
        for a in (-1, 1):
            for b in (-1, 1):
                self._pillar(self._at(a * (along - 0.5), b * (across - 0.45)))
        self._ceiling_lamps([(a, b) for a in (-2.2, 2.2) for b in (-1.9, 1.9)])
        self._terminal()

    def _pillar(self, place):
        z = self.spot.base
        self.mesh.block("v_lacquer", place, self.along, (0.1, 0.1), (z - 0.2, z + HEADROOM + 0.05), GREY * 0.35)
        self.mesh.block("v_plaster", place, self.along, (0.2, 0.2), (z - 0.2, z + 0.12), CONCRETE)

    def _terminal(self):
        """Where one pays by card, next to the pump."""
        z = self.spot.base
        place = self._at(0.35, 0)
        self.mesh.block("v_lacquer", place, self.along, (0.24, 0.2), (z + ON_ISLAND, z + 1.5), RED)
        self.mesh.block("v_lacquer", place, self.along, (0.16, 0.21), (z + 0.95, z + 1.35), BLACK)

    def obstacles(self):
        """The island and the four posts."""
        aside = [(a * (self.length / 2 - 0.5), b * (self.width / 2 - 0.45)) for a in (-1, 1) for b in (-1, 1)]
        posts = [Box(0.15, 0.15, 3.0, forward, sideways) for sideways, forward in aside]
        return super().obstacles() + self.spot.obstacles(posts)


class Timber(SmallCanopy):
    """Hipped roof of a chalet on wooden pillars, that leans on the shop at the end of the canopy."""

    colour = ORANGE
    islands = tuple(Island(a, 0, 5.4, (-0.75, 0.75), (-2.2, 2.2), True, has_bin=False) for a in (-5.1, 0.9))
    EAVES, RIDGE = HEADROOM + 0.42, HEADROOM + 2.75  # m

    def _roof(self):
        a, b = self.length / 2, self.width / 2
        hip = b * 1.1 - a  # the ridge starts there, and ends against the shop
        eaves, ridge = self.EAVES + 0.12, self.RIDGE
        slopes = (
            [(-a, b, eaves), (a, b, eaves), (a, 0, ridge), (hip, 0, ridge)],
            [(a, -b, eaves), (-a, -b, eaves), (hip, 0, ridge), (a, 0, ridge)],
            [(-a, -b, eaves), (-a, b, eaves), (hip, 0, ridge)],
        )
        for slope in slopes:
            self._slope(slope[::-1])
        corners = [(-a, -b), (a, -b), (a, b), (-a, b)]
        outline = self._outline(corners)
        self._ceiling("v_wood", outline, self.EAVES, PLANKS)
        for side in self._sides(outline):
            side.box(
                "v_wood", (0, side.length), (self.EAVES - 0.06, self.EAVES + 0.16), (-0.05, 0.03), TIMBER, sides="fkb"
            )
        self._beams(b - 0.75)
        self._ceiling_lamps([(x, y) for x in (-6.8, -2.1, 3.6) for y in (-1.1, 1.1)])

    def _slope(self, corners):
        """corners: (along, across, height), clockwise seen from above; the tiles run down the slope."""
        w = np.array([[*self._at(a, b), self.spot.base + h] for a, b, h in corners][::-1])
        normal = np.cross(w[1] - w[0], w[2] - w[0])
        if normal[2] < 0:
            w, normal = w[::-1], -normal
        flat = np.array([-normal[1], normal[0], 0.0]) / np.hypot(*normal[:2])
        up = np.cross(normal / np.linalg.norm(normal), flat)
        fan = np.concatenate([w[[0, k, k + 1]] for k in range(1, len(w) - 1)])
        self.mesh.triangles("v_shingle", fan, np.c_[fan @ flat, fan @ up], TILES)

    def _beams(self, across):
        """The two long beams on the pillars, and the sign on the one that faces the road."""
        z, a = self.spot.base, self.length / 2
        levels = (z + HEADROOM, z + self.EAVES)
        for b in (-across, across):
            self.mesh.block("v_wood", self._at(0.3, b), self.along, (a - 0.9, 0.13), levels, TIMBER, underside=True)
        for island in self.islands:
            beam = (0.11, across)
            self.mesh.block("v_wood", self._at(island.along, 0), self.along, beam, levels, TIMBER, underside=True)
        middle = (self.islands[0].along + self.islands[1].along) / 2
        for start, end, side in ((middle - 1.7, middle + 1.7, 1), (middle + 1.7, middle - 1.7, -1)):
            at = [self._at(place, side * (across + 0.16)) for place in (start, end)]
            board = Panel(self.mesh, *(at if side > 0 else at), z)
            board.box("v_lacquer", (0, 3.4), (HEADROOM - 0.2, HEADROOM + 0.42), (-0.03, 0.05), BLACK, sides="flrtkb")
            stick_image(board, "relay", 0.08, HEADROOM - 0.16, 3.24, 0.55, 0.06)

    def _pillar(self, place):
        """Wooden post on a light block, with two braces under the beam."""
        z, block = self.spot.base, self.mesh.block
        block("v_plaster", place, self.along, (0.24, 0.24), (z + 0.1, z + 0.95), WHITE * 0.85)
        block("v_wood", place, self.along, (0.15, 0.15), (z + 0.95, z + HEADROOM + 0.05), TIMBER)
        for s in (-1, 1):
            foot, head = place + self.along * s * 0.1, place + self.along * s * 0.95
            self.mesh.tube("v_wood", [*foot, z + HEADROOM - 0.95], [*head, z + HEADROOM + 0.03], 0.075, TIMBER, 4)
        block("v_lacquer", place, self.along, (0.26, 0.26), (z + 0.9, z + 0.97), STAINLESS)


SMALL = {"hexagon": Hexagon, "posts": Posts, "timber": Timber}


def new_canopy(spot, length, width, style):
    if style in STYLES:
        return LargeCanopy(spot, length, width, style)
    return SMALL[style](spot, length, width)
