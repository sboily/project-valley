"""What stands in the yards along the road: greenhouses, silos, lorries, piles of materials, racking, gates.

Each function draws one object at a Spot, from the values of its line in the table (see table_reader.py), and returns
the boxes that stop the cars.
"""

import numpy as np
import shapely

from workshop.village.drawing.colours import (
    BLACK,
    GLASS,
    GREY,
    RED,
    STAINLESS,
    WHITE,
    linear,
)
from workshop.village.drawing.panel import Panel
from workshop.village.furniture.spot import Box

WRAPPED = [linear(code) for code in ("d8d6d0", "b9b2a4", "9a5a44", "8f9498")]  # goods on the pallets


def greenhouse(spot, values, rng):
    """greenhouse x y heading length width height: plastic tunnel, hoops; the heading follows the length"""
    length, width, height = values[:3]
    mesh, centre, z, plastic = spot.mesh, spot.centre, spot.base, linear("c9d0d0")
    panel = spot.panel(width)
    along, outward = panel.along, panel.outward
    facets = 14
    a = np.linspace(0, np.pi, facets + 1)
    y, h = -np.cos(a) * width / 2, np.sin(a) ** 0.8 * height
    bays = max(2, round(length / 2.4))
    hoops = np.linspace(-length / 2, length / 2, bays + 1)
    for i in range(bays):
        for j in range(facets):
            corners = [
                np.r_[centre + outward * hoops[i + q] + along * y[j + r], z + h[j + r]]
                for q, r in ((0, 0), (0, 1), (1, 1), (1, 0))
            ]
            mesh.quad("v_lacquer", corners, [(0, 0), (0, 1), (1, 1), (1, 0)], plastic * (0.93 + 0.1 * np.sin(a[j])))
    for x in hoops:
        hoop = [np.r_[centre + outward * x + along * y[j] * 1.004, z + h[j] * 1.004] for j in range(0, facets + 1, 2)]
        mesh.rod(hoop, 0.035, STAINLESS * 1.1, 4)
    right = np.array([-outward[1], outward[0]])
    for e in (1, -1):
        middle = centre + outward * e * length / 2
        end = Panel(mesh, middle - right * e * width / 2, middle + right * e * width / 2, z)
        end.polygon("v_lacquer", shapely.Polygon(np.c_[width / 2 + y, h]), 0, plastic * 0.9)
        door = (width / 2 - 1.1, width / 2 + 1.1), (0, min(2.3, height * 0.75)), (0, 0.04)
        end.box("v_lacquer", *door, plastic * 0.55)
    return [Box(width / 2, length / 2, height * 0.8)]


def silo(spot, values, rng):
    """silo x y heading [radius height]"""
    radius, height = values[:2] if len(values) > 1 else (1.6, 11.0)
    centre, z, tube, colour = spot.centre, spot.base, spot.mesh.tube, linear("9aa0a2")
    for a in np.arange(4) * np.pi / 2 + 0.4:
        foot = centre + np.array([np.cos(a), np.sin(a)]) * radius * 0.85
        tube("v_lacquer", [*foot, z - 0.3], [*foot, z + 3.4], 0.1, colour, 6)
    tube("v_lacquer", [*centre, z + 1.6], [*centre, z + 3.4], 0.3, colour, 14, radius)
    tube("v_lacquer", [*centre, z + 3.4], [*centre, z + height - 1], radius, colour, 18)
    tube("v_lacquer", [*centre, z + height - 1], [*centre, z + height], radius, colour * 0.9, 18, 0.35)
    return [Box(radius, radius, height)]


# ---------------------------------------------------------------- lorries
class _Truck:
    """Frame of a parked lorry: v forwards, u to the side."""

    def __init__(self, spot):
        panel = spot.panel(2.5)
        self.centre, self.z, self.mesh = spot.centre, spot.base, spot.mesh
        self.across, self.forward = panel.along, panel.outward

    def at(self, v, u=0.0):
        return self.centre + self.forward * v + self.across * u

    def place(self, v, height):
        return [*self.at(v), self.z + height]

    def block(self, place, half_size, levels, colour, **options):
        bottom, top = self.z + levels[0], self.z + levels[1]
        self.mesh.block("v_lacquer", place, self.across, half_size, (bottom, top), colour, **options)


def _cab(truck, colour):
    truck.block(truck.at(3.45), (1.22, 0.95), (0.55, 2.0), colour, underside=True)
    truck.block(truck.at(3.4), (1.2, 0.9), (2.0, 2.95), colour, taper=0.9)
    right = np.array([-truck.forward[1], truck.forward[0]]) * 1.05
    front = Panel(truck.mesh, truck.at(4.36) - right, truck.at(4.36) + right, truck.z)
    front.quad("v_glass", [(0.08, 2.02, 0.0), (2.02, 2.02, 0.0), (1.93, 2.75, -0.05), (0.17, 2.75, -0.05)], GLASS)
    front.box("v_lacquer", (0.1, 2.0), (0.6, 0.95), (0, 0.1), BLACK * 2)
    for u in (0.16, 1.59):
        front.box("v_lacquer", (u, u + 0.35), (0.72, 0.88), (0.1, 0.115), WHITE)


def _wheels(truck):
    for v in (3.35, -1.6, -2.9):
        for s in (1, -1):
            hub, across = np.r_[truck.at(v, s * 1.2), truck.z + 0.5], np.r_[truck.across * s, 0]
            truck.mesh.tube("v_lacquer", hub, hub - across * 0.34, 0.5, BLACK * 0.8, 14)
            truck.mesh.tube("v_lacquer", hub + across * 0.012, hub, 0.24, STAINLESS, 10)


def _tank(truck, colour):
    truck.mesh.tube("v_lacquer", truck.place(2.2, 2.05), truck.place(-4.1, 2.05), 1.12, colour, 18)
    truck.block(truck.at(-1), (0.35, 2.6), (3.13, 3.25), STAINLESS)


def _mixer(truck, colour):
    drum = [(2.0, 1.75, 0.45), (1.2, 1.95, 1.0), (-0.6, 2.25, 1.22), (-2.4, 2.6, 1.0), (-3.6, 2.9, 0.5)]
    for (v0, h0, r0), (v1, h1, r1) in zip(drum[:-1], drum[1:], strict=True):
        truck.mesh.tube("v_lacquer", truck.place(v0, h0), truck.place(v1, h1), r0, colour, 16, r1)
    truck.block(truck.at(-3.9), (0.5, 0.25), (1.2, 3.1), GREY)


def _tipper(truck, colour):
    for s in (1, -1):
        truck.block(truck.at(-1.0, s * 1.17), (0.06, 3.1), (1.05, 2.35), colour, underside=True)
    for v in (-4.1, 2.1):
        truck.block(truck.at(v), (1.2, 0.06), (1.05, 2.35), colour, underside=True)
    truck.block(truck.at(-1), (1.15, 3.05), (1.0, 1.15), GREY)


BODIES = {"tanker": _tank, "mixer": _mixer, "tipper": _tipper}


def lorry(spot, values, rng):
    """truck x y heading [tanker|mixer|tipper|flatbed [colour [colour of the cab]]]"""
    body, *codes = values or ["flatbed"]
    colours = [linear(code) for code in codes] or [WHITE]
    truck = _Truck(spot)
    truck.block(truck.at(0), (0.45, 4.1), (0.75, 1.0), BLACK * 1.5, underside=True)
    _cab(truck, colours[-1])
    _wheels(truck)
    if body in BODIES:
        BODIES[body](truck, colours[0])
    return [Box(1.25, 4.3, 3.0)]


# ---------------------------------------------------------------- piles of materials (code: colour, or None)
def _container(spot, panel, code, rng):
    half, levels = (3.03, 1.22), (spot.base, spot.base + 2.6)
    spot.mesh.block("v_metal", spot.centre, panel.along, half, levels, linear(code), underside=True)
    return Box(*half, 2.6)


def _bags(spot, panel, code, rng):
    z, block = spot.base, spot.mesh.block
    for x in range(3):
        for y in range(2):
            place = spot.centre + panel.along * (x - 1) * 1.08 + panel.outward * (y - 0.5) * 1.08
            colour = linear(code or "c9c5ba") * rng.uniform(0.85, 1.1)
            block("v_plaster", place, panel.along, (0.47, 0.47), (z, z + 0.95), colour, 0.92)
            block("v_plaster", place, panel.along, (0.4, 0.4), (z + 0.93, z + 0.97), linear("9a8f78"))
    return Box(1.6, 1.1, 1.0)


def _planks(spot, panel, code, rng):
    height = 0.0
    for _ in range(int(rng.integers(3, 6))):
        thickness = rng.uniform(0.25, 0.42)
        half = (2.1 + rng.uniform(-0.15, 0.15), 0.55)
        levels = (spot.base + height + 0.08, spot.base + height + thickness)
        colour = linear("a8804e") * rng.uniform(0.8, 1.15)
        spot.mesh.block("v_wood", spot.centre, panel.outward, half, levels, colour, underside=True)
        height += thickness + 0.06
    return Box(0.6, 2.2, height)


def _pipes(spot, panel, code, rng):
    colour, reach = linear(code or "b5623a"), panel.outward * 2.4
    for row in range(3):
        z = spot.base + 0.2 + row * 0.36
        for i in range(4 - row):
            aside = panel.along * ((i - (3 - row) / 2) * 0.42)
            start, end = [*(spot.centre - reach + aside), z], [*(spot.centre + reach + aside), z]
            spot.mesh.tube("v_lacquer", start, end, 0.2, colour, 9)
    return Box(0.9, 2.4, 1.0)


def _pallets(spot, panel, code, rng):
    block = spot.mesh.block
    for x in range(2):
        for y in range(2):
            place = spot.centre + panel.along * (x - 0.5) * 1.35 + panel.outward * (y - 0.5) * 1.15
            height = 0.0
            for _ in range(int(rng.integers(1, 4))):
                tall, z = rng.uniform(0.6, 0.95), spot.base + height
                block("v_wood", place, panel.along, (0.6, 0.5), (z, z + 0.13), linear("a08458"))
                material = "v_plaster" if rng.random() < 0.5 else "v_lacquer"
                colour = WRAPPED[rng.integers(len(WRAPPED))] * rng.uniform(0.85, 1.1)
                block(material, place, panel.along, (0.57, 0.47), (z + 0.13, z + tall), colour)
                height += tall
    return Box(1.3, 1.15, 1.6)


PILES = {"container": _container, "bags": _bags, "planks": _planks, "pipes": _pipes, "pallets": _pallets}


def stack(spot, values, rng):
    """stack x y heading pallets|bags|planks|pipes|container [colour]"""
    kind, code = (*values, None)[:2]
    return [PILES[kind](spot, spot.panel(1.2), code, rng)]


# ---------------------------------------------------------------- racking, gate
def rack(spot, values, rng):
    """rack x y heading [length]: covered racking, with wood and boards"""
    length = values[0] if values else 8.0
    front, metal = spot.panel(length), RED * 0.6
    for u in np.linspace(0, length, max(2, round(length / 2.7) + 1)):
        for d, top in ((-0.9, 4.0), (0.9, 3.7)):
            front.box("v_lacquer", (u - 0.06, u + 0.06), (-0.1, top), (d - 0.06, d + 0.06), metal, sides="flrtk")
    left, right = -0.3, length + 0.3
    roof = [(left, 3.68, 1.4), (right, 3.68, 1.4), (right, 4.05, -1.2), (left, 4.05, -1.2)]
    underside = [(left, 4.0, -1.2), (right, 4.0, -1.2), (right, 3.63, 1.4), (left, 3.63, 1.4)]
    front.quad("v_metal", roof, linear("b9b8b0"))
    front.quad("v_metal", underside, linear("6f6e69"))
    for v in (0.1, 1.2, 2.35):
        u = 0.15
        while u < length - 0.8:
            width = min(rng.uniform(1.0, 2.6), length - 0.1 - u)
            material = "v_wood" if rng.random() < 0.7 else "v_lacquer"
            levels = (v, v + rng.uniform(0.3, 0.85))
            colour = linear("b08a58") * rng.uniform(0.7, 1.2)
            front.box(material, (u, u + width), levels, (-0.85, 0.8), colour, sides="flrt")
            u += width + rng.uniform(0.05, 0.3)
        front.box("v_lacquer", (0, length), (v - 0.08, v), (-0.9, 0.9), metal, sides="fktb")
    return [Box(length / 2, 1.0, 3.8)]


def gate(spot, values, rng):
    """gate x y heading length: metal gate with bars, closed"""
    length = values[0]
    front, colour = spot.panel(length), linear("d9d9d3")
    for v in (0.12, 1.45):
        front.box("v_lacquer", (0, length), (v, v + 0.07), (-0.025, 0.025), colour, sides="fktb")
    for u in np.arange(0.05, length, 0.14):
        front.box("v_lacquer", (u - 0.015, u + 0.015), (0.15, 1.5), (-0.015, 0.015), colour, sides="flrk")
    return [Box(length / 2, 0.08, 1.5)]
