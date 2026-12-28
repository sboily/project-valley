"""Petrol stations: pumps, islands, and the large canopy on two islands. Measured on street and aerial photos.

The smaller canopies, each with its own shape, are in canopies.py.
"""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import (
    BLACK,
    BLUE,
    CONCRETE,
    GREY,
    RED,
    TAUPE,
    WHITE,
    linear,
)
from workshop.village.drawing.outlines import hanging
from workshop.village.drawing.panel import Panel, axes
from workshop.village.drawing.sign_images import FUELS
from workshop.village.drawing.sign_sheet import stick_image
from workshop.village.furniture.spot import Box, Spot

HEADROOM, FASCIA = 4.35, 1.05  # under the canopy, and height of its edge (m)
ISLANDS = 0.235  # distance from the middle to each island, as a share of the length


class CanopyStyle(NamedTuple):
    backdrop: np.ndarray
    stripe: np.ndarray
    roof: np.ndarray


STYLES = {
    "red": CanopyStyle(TAUPE, RED, linear("8a5a4a")),
    "white": CanopyStyle(WHITE, BLUE, linear("c9c8c2")),
}


def draw_pump(mesh, centre, along, base, colour=RED):
    """Two-sided pump, 1.15 m wide; four nozzles on each side; colour: of its top."""
    outward, block, z = np.array([along[1], -along[0]]), mesh.block, base
    block("v_lacquer", centre, along, (0.56, 0.27), (z, z + 0.12), BLACK)
    block("v_lacquer", centre, along, (0.40, 0.24), (z + 0.1, z + 1.95), GREY * 0.5)
    block("v_lacquer", centre, along, (0.60, 0.30), (z + 1.95, z + 2.28), colour, underside=True)
    for s in (1, -1):
        block("v_lacquer", centre + along * s * 0.5, along, (0.085, 0.27), (z + 0.1, z + 1.97), WHITE)
    right = np.array([-outward[1], outward[0]])
    for s in (1, -1):
        middle = centre + outward * s * 0.24
        face = Panel(mesh, middle - right * s * 0.575, middle + right * s * 0.575, z)
        stick_image(face, "pump", 0.175, 0.14, 0.8, 1.78, 0.012)
        face.box("v_lacquer", (0.2, 0.95), (0.52, 0.74), (0, 0.09), BLACK * 2)
        for k, fuel in enumerate(FUELS):
            u = 0.27 + k * 0.2
            face.box("v_lacquer", (u - 0.035, u + 0.035), (0.60, 0.86), (0.06, 0.16), linear(fuel.colour) * 0.8)
            face.box("v_lacquer", (u - 0.022, u + 0.022), (0.80, 0.92), (0.10, 0.24), BLACK * 2)
            nozzle = face.point(u, 0.62, 0.13)
            top = face.point(0.06 if k < 2 else 1.09, 1.86 - 0.05 * (k % 2), 0.06)
            mesh.rod(hanging(nozzle, top, 0.42 + 0.06 * k), 0.016, BLACK * 1.6, 5)


def draw_island(mesh, centre, along, base, length=4.7, width=1.2, colour=RED):
    """Raised kerb under the pumps; colour: of the protective hoops."""
    outward = np.array([along[1], -along[0]])
    reach = along * (length - width) / 2
    kerb = shapely.LineString([centre - reach, centre + reach]).buffer(width / 2, quad_segs=5)
    mesh.slab("kerb", kerb, (base - 0.1, base + 0.16), CONCRETE)
    mesh.slab("v_lacquer", kerb.buffer(-0.09), (base + 0.15, base + 0.175), CONCRETE * 0.75)
    for s in (1, -1):  # protective hoops
        end = centre + along * s * (length / 2 - 0.33)
        hoop = ((-0.36, 0.1), (-0.36, 0.8), (-0.26, 0.92), (0.26, 0.92), (0.36, 0.8), (0.36, 0.1))
        mesh.rod([np.r_[end + outward * d, base + h] for d, h in hoop], 0.038, colour, 8)


class Shelter:
    """What all the canopies share. length: along the road; width: across. The spot faces the road."""

    def __init__(self, spot, length, width):
        panel = spot.panel(length)
        self.spot, self.mesh = spot, spot.mesh
        self.along, self.outward = panel.along, panel.outward
        self.length, self.width = length, width
        self.pumps = []  # (x, y, altitude)

    def _at(self, along, across):
        return self.spot.centre + self.along * along + self.outward * across

    def _ceiling_lamps(self, places):
        """places: (along, across); road/street_lamps.py finds the lit faces by their size: 0.60 x 0.30 m."""
        z, block = self.spot.base + HEADROOM, self.mesh.block
        for a, b in places:
            place = self._at(a, b)
            block("v_lacquer", place, self.along, (0.36, 0.21), (z - 0.03, z + 0.03), GREY, underside=True)
            block("lamp_white", place, self.along, (0.30, 0.15), (z - 0.045, z - 0.03), WHITE, underside=True)


class LargeCanopy(Shelter):
    """style: one of STYLES."""

    def __init__(self, spot, length, width, style):
        super().__init__(spot, length, width)
        self.is_red, self.style = style == "red", STYLES[style]

    def draw(self):
        self._edges()
        self._roof()
        self._lights()
        self._islands()
        self._card_signs()

    def obstacles(self):
        """Around the two islands."""
        spot, box = self.spot, Box(2.35, 0.5, 2.2)
        along, _ = axes(spot.heading)
        places = [spot.centre + along * e * self.length * ISLANDS for e in (-1, 1)]
        return [wall for p in places for wall in Spot(self.mesh, p, spot.heading, spot.base).obstacles([box])]

    def _edges(self):
        """Fascia on the four sides; the two long ones carry the signs."""
        size = self.length, self.width
        for is_long, side in ((True, 1), (True, -1), (False, 1), (False, -1)):
            outward = (self.outward if is_long else self.along) * np.sign(side)
            length, depth = size if is_long else size[::-1]
            right = np.array([-outward[1], outward[0]])
            middle = self.spot.centre + outward * depth / 2
            edge = Panel(self.mesh, middle - right * length / 2, middle + right * length / 2, self.spot.base)
            edge.box(
                "v_lacquer",
                (0, length),
                (HEADROOM, HEADROOM + FASCIA),
                (-0.25, 0),
                self.style.backdrop,
                sides="fktb",
            )
            (self._red_edge if self.is_red else self._white_edge)(edge, length, is_long)

    def _red_edge(self, edge, length, has_signs):
        stripe = (HEADROOM + 0.38, HEADROOM + 0.64), (0, 0.09), self.style.stripe
        if not has_signs:
            edge.box("v_lacquer", (0, length), *stripe)
            return
        edge.box("v_lacquer", (0.0, length * 0.30), *stripe)
        edge.box("v_lacquer", (length * 0.80, length), *stripe)
        stick_image(edge, "fuels", length * 0.33, HEADROOM + 0.18, 4.1, 0.70, 0.06)
        stick_image(edge, "place", length * 0.63, HEADROOM + 0.36, 2.3, 0.36, 0.06)

    def _white_edge(self, edge, length, has_signs):
        edge.box("v_lacquer", (0, length), (HEADROOM, HEADROOM + 0.22), (0, 0.05), self.style.stripe)
        if has_signs:
            stick_image(edge, "fuel", length / 2 - 2.4, HEADROOM + 0.27, 4.8, 0.72, 0.03)

    def _roof(self):
        """Ceiling, metal roof sloping backwards, three beams above it."""
        length, width, z = self.length, self.width, self.spot.base + HEADROOM
        centre, along, block = self.spot.centre, self.along, self.mesh.block
        half = (length / 2 - 0.22, width / 2 - 0.22)
        block("v_lacquer", centre, along, half, (z + 0.02, z + 0.05), WHITE * 0.95, underside=True)
        high, low = self.spot.base + (HEADROOM + 0.82), self.spot.base + (HEADROOM + 0.62)
        roof = [
            np.r_[self._at(a * (length / 2 - 0.24), b * (width / 2 - 0.24)), level]
            for a, b, level in ((1, 1, high), (1, -1, low), (-1, -1, low), (-1, 1, high))
        ]
        self.mesh.quad("v_metal", roof, [(length, 0), (length, width), (0, width), (0, 0)], self.style.roof)
        for a in (-length / 4, 0, length / 4):
            block("v_lacquer", centre + along * a, along, (0.06, width / 2 - 0.3), (z + 0.7, z + 0.87), BLACK)

    def _lights(self):
        rows, across = (-0.36, -0.12, 0.12, 0.36), (-0.27, 0.27)
        self._ceiling_lamps([(a * self.length, b * self.width) for a in rows for b in across])

    def _islands(self):
        along, outward, z, block = self.along, self.outward, self.spot.base, self.mesh.block
        for s in (-1, 1):
            middle = self.spot.centre + along * s * self.length * ISLANDS
            draw_island(self.mesh, middle, along, z)
            block("v_lacquer", middle, along, (0.17, 0.17), (z + 0.15, z + HEADROOM + 0.1), WHITE)
            block("v_lacquer", middle, along, (0.19, 0.19), (z + 0.15, z + 1.0), GREY)
            for e in (-1, 1):
                pump = middle + along * e * 1.12
                draw_pump(self.mesh, pump, along, z + 0.17)
                self.pumps.append((*pump, z))
            if s > 0 or not self.is_red:  # extinguisher and bin
                block("v_lacquer", middle + outward * 0.32, along, (0.06, 0.13), (z + 0.17, z + 0.72), RED)
                block("v_lacquer", middle - outward * 0.38, along, (0.16, 0.16), (z + 0.17, z + 0.95), GREY * 0.5)

    def _card_signs(self):
        """Sign hung on a pillar, seen from both directions of the road."""
        spot = self.spot
        place = spot.centre + self.along * self.length * ISLANDS + self.outward * 0.75
        front, back = (Spot(self.mesh, place, spot.heading + turn, spot.base).panel(0.62) for turn in (90, -90))
        front.box("v_lacquer", (0, 0.62), (2.35, 4.2), (-0.07, 0.07), RED, sides="flrtkb")
        stick_image(front, "cards", 0.08, 2.45, 0.46, 1.65, 0.075)
        stick_image(back, "cards", 0.08, 2.45, 0.46, 1.65, 0.075)
        back.box("v_lacquer", (0.2, 0.3), (3.1, 3.2), (-0.02, 0.02), RED)
