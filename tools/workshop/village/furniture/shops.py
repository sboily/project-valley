"""Shops that are not in BD TOPO as they really are: a brewery, the kiosk of the stations, the front of a shop.

Each function draws one object at a Spot, from the values of its line in the table (see table_reader.py), and returns
the boxes that stop the cars.
"""

import numpy as np
import shapely
from shapely.affinity import scale, translate

from workshop.village.drawing.colours import BLACK, linear
from workshop.village.drawing.panel import Panel, footing
from workshop.village.drawing.sign_sheet import stick_image
from workshop.village.drawing.wall import Finish, Plinth, Wall
from workshop.village.furniture.spot import Box
from workshop.village.houses import openings

# ---------------------------------------------------------------- brewery
FRONT = 21.2  # width of the facade (m)
COAL, ORANGE = linear("1b1b1d"), linear("d9662a")
PEDIMENT = shapely.Polygon(
    [
        (0, -0.8),
        (FRONT, -0.8),
        (FRONT, 5.1),
        (0.735 * FRONT, 5.1),
        (0.615 * FRONT, 7.35),
        (0.45 * FRONT, 7.35),
        (0.33 * FRONT, 4.95),
        (0, 4.95),
    ]
)


def brewery(spot, values, rng):
    """Black facade of the brewery and bakery: shaped pediment, orange banner, terrace covered by an awning."""
    centre = spot.centre + spot.panel(FRONT).outward * 0.95
    ends = footing(centre, spot.heading, FRONT)
    front = Wall(spot.mesh, *ends, spot.base, Finish(COAL, linear("26262a")))
    openings.window(front, 1.5, 1.1, 2.0, 1.15)
    openings.shop_window(front, 5.0, 0.35, 2.6, 2.3)
    openings.arched_door(front, 8.6, 0, 2.1, 2.75, glazed=True)
    for u in (11.6, 14.2, 18.4):
        openings.shop_window(front, u, 0.45, 2.35, 2.05)
    openings.door(front, 16.9, 0, 1.2, 2.2, glazed=True)
    front.fill(PEDIMENT, Plinth(0, COAL))
    _back_of_the_pediment(front)
    for u in (0, FRONT):  # thickness of the facade
        side = [(u, -0.8, -1.0), (u, -0.8, 0), (u, 5, 0), (u, 5, -1.0)]
        if u:
            side = [side[1], side[0], side[3], side[2]]
        front.quad("v_plaster", side, COAL)
    stick_image(front, "brewery", 0.8, 3.7, 5.4, 0.92, 0.03)
    stick_image(front, "brewed", 1.3, 3.15, 4.4, 0.45, 0.03)
    stick_image(front, "medallion", 10.1, 4.75, 2.3, 2.3, 0.03)
    stick_image(front, "bakery", 11.7, 3.55, 3.9, 0.8, 0.03)
    stick_image(front, "pastry", 17.0, 3.55, 3.5, 0.8, 0.03)
    for u, width in ((11.7, 3.9), (17.0, 3.5)):
        front.box("v_lacquer", (u, u + width), (3.4, 3.48), (0, 0.03), linear("d9722a"))
    awning = [(11.2, 2.55, 2.1), (20.9, 2.55, 2.1), (20.9, 3.15, 0.02), (11.2, 3.15, 0.02)]
    front.quad("v_plaster", awning, ORANGE)
    front.quad("v_plaster", [awning[1], awning[0], awning[3], awning[2]], ORANGE)
    front.box("v_plaster", (11.2, 20.9), (2.32, 2.55), (2.08, 2.1), ORANGE, sides="fk")
    return []


def _back_of_the_pediment(front):
    """What shows above the roof behind, then the coping: dark red on the left, light on the right."""
    start = front.start + front.along * FRONT - front.outward * 0.35
    back = Panel(front.mesh, start, front.start - front.outward * 0.35, front.base)
    mirrored = translate(scale(PEDIMENT, -1, 1, origin=(0, 0)), FRONT, 0)
    back.polygon("v_plaster", mirrored.intersection(shapely.box(0, 3.5, FRONT, 9)), 0, COAL * 1.5)
    edge = np.array(PEDIMENT.exterior.coords)
    for k in range(2, 7):
        (u0, v0), (u1, v1) = edge[k], edge[k + 1]
        colour = linear("8a2a22") if k < 4 else linear("d9d4c4")
        front.quad("v_lacquer", [(u1, v1, 0.06), (u0, v0, 0.06), (u0, v0, -0.42), (u1, v1, -0.42)], colour)
        front.quad("v_lacquer", [(u1, v1 - 0.13, 0.06), (u0, v0 - 0.13, 0.06), (u0, v0, 0.06), (u1, v1, 0.06)], colour)


# ---------------------------------------------------------------- kiosk
def kiosk(spot, values, rng):
    """kiosk x y heading length depth image colour: small station shop, shop windows and banner"""
    length, depth, image, code = values
    mesh, z, banner = spot.mesh, spot.base, linear(code)
    panel = spot.panel(length)
    along, outward = panel.along, panel.outward
    corners = [
        spot.centre + along * x * length / 2 + outward * y * depth / 2 for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))
    ]
    for i in range(4):
        wall = Wall(mesh, corners[i], corners[(i + 1) % 4], z, Finish(linear("dcdad3"), BLACK * 2))
        if i == 0:
            openings.shop_window(wall, 0.4, 0.5, length * 0.5, 1.9)
            openings.door(wall, length * 0.5 + 0.8, 0, 1.1, 2.2, glazed=True)
        elif i != 2 and depth > 2.5:
            openings.shop_window(wall, 0.6, 0.9, depth - 1.2, 1.4)
        wall.fill(shapely.box(0, -0.8, wall.length, 2.9), Plinth(0, wall.colour))
    eaves, roof = (length / 2 + 0.35, depth / 2 + 0.35), (length / 2 + 0.1, depth / 2 + 0.1)
    mesh.block("v_lacquer", spot.centre, along, eaves, (z + 2.85, z + 3.5), banner, underside=True)
    front = Panel(mesh, corners[0] + outward * 0.35, corners[1] + outward * 0.35, z)
    width = min(length, 4.4)
    stick_image(front, image, length / 2 - width / 2 + 0.1, 2.93, width - 0.2, 0.48, 0.012)
    mesh.block("v_lacquer", spot.centre, along, roof, (z + 3.5, z + 3.56), linear("8a8c8e"))
    return [Box(length / 2, depth / 2, 3.0)]


# ---------------------------------------------------------------- front of a shop
RECESS = 0.3  # between the front and the wall behind it (m)


def shopfront(spot, values, rng):
    """shopfront x y heading length height colour bays: ground floor laid against a building that is already there.

    bays: one letter for each, V shop window, P door, G garage door, W bare wall.
    """
    length, height, code, bays = values
    panel, colour, size = spot.panel(length), linear(code), length / len(bays)
    wall = Wall(spot.mesh, panel.start, panel.point(length, 0)[:2], spot.base, Finish(colour, linear("5c5f62")))
    for k, bay in enumerate(bays):
        left = k * size
        if bay == "V":
            openings.shop_window(wall, left + 0.25, 0.5, size - 0.5, height - 0.85)
        elif bay == "P":
            openings.door(wall, left + size / 2 - 0.55, 0, 1.1, min(2.2, height - 0.2), glazed=True)
        elif bay == "G":
            openings.garage(wall, left + 0.35, 0, size - 0.7, height - 0.3)
    wall.fill(shapely.box(0, -0.6, length, height), Plinth(0.25, colour * 0.7))
    panel.box("v_plaster", (0, length), (-0.6, height), (-RECESS, 0), colour, sides="lrt")
    return [Box(length / 2, 0.1, height)]
