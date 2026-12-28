"""Equipment of the forecourts: chargers, lamp posts, gas bottles, car wash, tables, posts and stone blocks.

Each function draws one object at a Spot, from the values of its line in the table (see table_reader.py), and returns
the boxes that stop the cars.
"""

import numpy as np

from workshop.village.drawing.colours import (
    BLACK,
    BLUE,
    CONCRETE,
    GREY,
    RED,
    STAINLESS,
    STONE,
    WHITE,
    YELLOW,
    linear,
)
from workshop.village.drawing.outlines import hanging
from workshop.village.drawing.panel import Panel
from workshop.village.drawing.sign_sheet import stick_image
from workshop.village.furniture.spot import Box

BOTTLES = [linear(code) for code in ("2f8fd0", "d5322a", "e8e6df", "2f9a56", "e39b1c")]


def charger(spot, values, rng):
    """Fast charging post, black cables on the side."""
    post, mesh = spot.panel(0.95), spot.mesh
    post.box("v_lacquer", (-0.05, 1.0), (-0.1, 0.08), (-0.5, 0.5), CONCRETE, sides="flrtk")
    post.box("v_lacquer", (0, 0.95), (0.08, 2.15), (-0.4, 0.4), WHITE, sides="flrtk")
    post.box("v_lacquer", (-0.03, 0.98), (2.12, 2.22), (-0.43, 0.43), linear("d5d5d0"), sides="flrtk")
    stick_image(post, "charger", 0.06, 0.2, 0.83, 1.85, 0.412)
    cable = ((0, 1.75, 0.1), (0.09, 1.4, 0.22), (0.1, 0.75, 0.30), (0.07, 0.5, 0.1), (0.06, 0.85, -0.1))
    for u, s in ((-0.04, -1), (0.99, 1)):
        points = [post.point(u + out * s, v, d) for out, v, d in (*cable, (0.03, 1.25, -0.12))]
        mesh.rod(points, 0.03, BLACK * 1.5)
        plug = tuple(sorted((u, u + 0.09 * s)))
        post.box("v_lacquer", plug, (1.2, 1.42), (-0.2, -0.06), BLACK * 1.6, sides="flrtk")
    for u in (-0.35, 1.3):  # protective posts
        mesh.tube("v_lacquer", post.point(u, -0.2, 0.75), post.point(u, 0.95, 0.75), 0.055, STAINLESS)
        ring = post.point(u, 0.78, 0.75), post.point(u, 0.86, 0.75)
        mesh.tube("v_lacquer", *ring, 0.058, RED, closed=False)
    return [Box(0.5, 0.45, 2.1)]


def booth(spot, values, rng):
    """Prefabricated dark grey electricity substation."""
    length, depth, z = 5.2, 2.6, spot.base
    panel, colour = spot.panel(length), linear("43474a")
    along, block = panel.along, spot.mesh.block
    block("v_plaster", spot.centre, along, (length / 2, depth / 2), (z - 0.4, z + 2.75), colour)
    roof = (length / 2 + 0.12, depth / 2 + 0.12)
    block("v_plaster", spot.centre, along, roof, (z + 2.75, z + 2.92), colour * 0.8, underside=True)
    start = panel.start + panel.outward * depth / 2
    front = Panel(spot.mesh, start, start + along * length, z)
    for u, width in ((0.4, 1.1), (1.52, 1.1), (3.3, 1.4)):
        front.box("v_lacquer", (u, u + width), (0.1, 2.3), (0, 0.03), colour * 1.25)
        for v in np.arange(0.35, 0.95, 0.08):
            front.face("v_lacquer", (u + 0.12, u + width - 0.12), (v, v + 0.03), 0.036, colour * 0.5)
    front.face("v_lacquer", (0.75, 0.95), (1.55, 1.75), 0.04, YELLOW)
    front.face("v_lacquer", (2.9, 3.15), (1.6, 1.85), 0.012, BLUE)
    return [Box(length / 2, depth / 2, 2.7)]


def lamp_post(spot, values, rng):
    """lamp_post x y heading [1]: 9 m mast with two heads, on the road and on the other side; 1: both on the road.

    Same heads as the lamps of the road, so that road/street_lamps.py finds them: 0.64 x 0.26 m.
    """
    outward, centre, z, mesh = spot.panel().outward, spot.centre, spot.base, spot.mesh
    colour = linear("4a4d50")
    mesh.tube("v_lacquer", [*centre, z - 0.2], [*centre, z + 8.6], 0.09, colour, 8, 0.055)
    second = (1, 1.2, 8.35) if values and values[0] == 1 else (-1, 1.3, 8.5)
    for side, reach, height in ((1, 1.9, 8.75), second):
        end = centre + outward * side * reach
        mesh.tube("v_lacquer", [*centre, z + height - 0.25], [*end, z + height], 0.035, colour, 6, 0.03)
        head, levels = end + outward * side * 0.25, (z + height - 0.02, z + height + 0.08)
        mesh.block("light_pole", head, outward * side, (0.32, 0.13), levels, colour, underside=True)
    return [Box(0.1, 0.1, 4)]


def gas(spot, values, rng):
    """gas x y heading [length]: rack of gas bottles in front of the shop"""
    length = values[0] if values else 3.0
    rack = spot.panel(length)
    for u in np.linspace(0, length, max(2, round(length / 1.0) + 1)):
        for d in (-0.35, 0.35):
            rack.box("v_lacquer", (u - 0.03, u + 0.03), (0, 1.95), (d - 0.03, d + 0.03), GREY, sides="flrtk")
    rack.box("v_lacquer", (-0.04, length + 0.04), (1.93, 1.99), (-0.4, 0.4), GREY, sides="flrtkb")
    for u in np.arange(0.22, length - 0.1, 0.36):
        for v in (0.05, 0.98):
            colour = BOTTLES[rng.integers(len(BOTTLES))]
            foot = rack.point(u, v, 0.05)
            neck = foot + [0, 0, 0.62]
            spot.mesh.tube("v_lacquer", foot, neck, 0.145, colour, 8, 0.13)
            spot.mesh.tube("v_lacquer", neck, foot + [0, 0, 0.75], 0.07, colour * 0.7, 6)
    rack.box("v_lacquer", (0, length), (0.93, 0.97), (-0.35, 0.35), GREY, sides="fkt")
    return [Box(length / 2, 0.4, 1.9)]


def table(spot, values, rng):
    """table x y heading [1]: picnic table; 1: with a parasol"""
    panel, wood = spot.panel(1.8), linear("9b8e7c")
    panel.box("v_wood", (0, 1.8), (0.7, 0.75), (-0.38, 0.38), wood, sides="flrtkb")
    for d in (-0.88, 0.62):
        panel.box("v_wood", (0, 1.8), (0.42, 0.46), (d, d + 0.26), wood, sides="flrtkb")
    for u in (0.25, 1.5):
        for d in (-0.5, 0.42):
            panel.box("v_wood", (u, u + 0.06), (0, 0.7), (d, d + 0.08), wood * 0.8, True, "flrk")
    for u in (0.25, 1.5):
        panel.box("v_wood", (u, u + 0.06), (0.34, 0.42), (-0.85, 0.85), wood * 0.8, sides="flrtkb")
    if values and values[0]:
        _parasol(spot.mesh, spot.centre + panel.outward * 0.9, spot.base)
    return [Box(0.9, 0.9, 0.75)]


def _parasol(mesh, foot, z):
    mesh.tube("v_lacquer", [*foot, z], [*foot, z + 2.7], 0.03, STAINLESS, 6)
    a = np.arange(9) * np.pi / 4
    edge, cloth = foot + np.c_[np.cos(a), np.sin(a)] * 1.75, linear("cfc8b8")
    for i in range(8):
        for s, shade in ((1, 1), (-1, 0.6)):
            corners = np.array([[*edge[i], z + 2.25], [*edge[i + 1], z + 2.25], [*foot, z + 2.75]])[::s]
            mesh.triangles("v_plaster", corners, np.zeros((3, 2)), cloth * shade)


def car_wash(spot, values, rng):
    """Three lanes, each under a yellow and red vault."""
    front, yellow, red = spot.panel(13.2), linear("e8b21c"), linear("b8261f")
    lanes = [0.15 + k * 4.3 for k in range(4)]  # the walls between them
    for u in lanes:
        front.box("v_plaster", (u - 0.12, u + 0.12), (0, 2.9), (-2.6, 2.6), linear("d8d4c6"), sides="flrtk")
        front.box("v_lacquer", (u - 0.14, u + 0.14), (0, 0.5), (-2.62, 2.62), red, sides="flrk")
    for lane in lanes[:-1]:
        a = np.linspace(0, np.pi, 9)
        u, v = lane + 2.15 - np.cos(a) * 2.15, 2.9 + np.sin(a) * 0.95
        for i in range(8):
            j = i + 1
            vault = [(u[i], v[i], 2.9), (u[i], v[i], -2.9), (u[j], v[j], -2.9), (u[j], v[j], 2.9)]
            front.quad("v_lacquer", vault[::-1], yellow)
            front.quad("v_lacquer", [(x, y - 0.04, d) for x, y, d in vault], yellow * 0.7)
            for d, s in ((2.91, 1), (-2.91, -1)):
                edge = [(u[i], v[i] - 0.28, d), (u[j], v[j] - 0.28, d), (u[j], v[j], d), (u[i], v[i], d)]
                front.quad("v_lacquer", edge[::s], red)
        x = lane + 3.9  # control box and its hose
        front.box("v_lacquer", (x, x + 0.2), (0.9, 1.9), (-0.3, 0.3), BLUE, sides="flrtk")
        hose = hanging(front.point(x, 1.7, 0.4), front.point(x - 0.1, 0.9, 1.2), 0.3)
        spot.mesh.rod(hose, 0.02, BLACK)
    return [Box(0.25, 2.6, 2.9, sideways=u - 6.6) for u in lanes]


def gabion(spot, values, rng):
    along, z = spot.panel(1.5).along, spot.base
    spot.mesh.block("v_stone", spot.centre, along, (0.75, 0.32), (z - 0.2, z + 0.55), STONE * 0.8)
    return [Box(0.75, 0.32, 0.55)]


def pillar(spot, values, rng):
    """Stone pillar of a gate, with its cap."""
    along, z, block = spot.panel().along, spot.base, spot.mesh.block
    block("v_stone", spot.centre, along, (0.38, 0.38), (z - 0.4, z + 1.75), STONE)
    block("v_plaster", spot.centre, along, (0.47, 0.47), (z + 1.75, z + 1.98), STONE * 0.85, 0.6, True)
    return [Box(0.4, 0.4, 1.8)]


def bollard(spot, values, rng):
    foot, z = spot.centre, spot.base
    spot.mesh.tube("v_lacquer", [*foot, z - 0.1], [*foot, z + 0.95], 0.055, STAINLESS)
    return [Box(0.07, 0.07, 0.9)]


def cone(spot, values, rng):
    foot, z, orange = spot.centre, spot.base, linear("d9562a")
    spot.mesh.tube("v_lacquer", [*foot, z], [*foot, z + 0.7], 0.16, orange, 8, 0.03)
    spot.mesh.block("v_lacquer", foot, np.array([1.0, 0]), (0.2, 0.2), (z, z + 0.04), orange)
    return []
