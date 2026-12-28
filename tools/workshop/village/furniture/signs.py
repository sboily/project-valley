"""Signs of the petrol stations and shops: totems, posters, banners, flags. The images are in drawing/sign_images.py.

Each function draws one object at a Spot, from the values of its line in the table (see table_reader.py), and returns
the boxes that stop the cars.
"""

import numpy as np

from workshop.village.drawing.colours import (
    BLACK,
    BLUE,
    CONCRETE,
    GREY,
    STAINLESS,
    WHITE,
    YELLOW,
    linear,
)
from workshop.village.drawing.sign_sheet import stick_image
from workshop.village.furniture.spot import Box


def _totem(spot, image, width, levels, thickness, colour):
    """Thick upright board with the image on both sides."""
    front, (bottom, top) = spot.panel(width), levels
    front.box("v_lacquer", (0, width), levels, (-thickness / 2, thickness / 2), colour, sides="flrtkb")
    for side in (front, front.back(width)):
        size = width - 0.04, top - bottom - 0.04
        stick_image(side, image, 0.02, bottom + 0.02, *size, thickness / 2 + 0.012)
    return front


def _foundation(spot, board, half_size, height):
    levels = (spot.base - 0.3, spot.base + height)
    spot.mesh.block("v_plaster", spot.centre, board.along, half_size, levels, CONCRETE)


def price_totem(spot, values, rng):
    board = _totem(spot, "price", 1.55, (0.12, 4.2), 0.34, linear("4b4c4f"))
    _foundation(spot, board, (0.95, 0.4), 0.14)
    return [Box(0.8, 0.2, 4)]


def garage_totem(spot, values, rng):
    thickness = 0.3
    board = _totem(spot, "chevrons", 1.3, (0.1, 5.4), thickness, BLACK)
    _foundation(spot, board, (0.85, 0.4), 0.12)
    d = thickness / 2 + 0.02
    for u in (-0.07, 1.3):
        board.box("v_lacquer", (u, u + 0.07), (0.1, 5.4 + 0.03), (-d, d), YELLOW, sides="flrtk")
    return [Box(0.75, 0.2, 4)]


def charger_totem(spot, values, rng):
    board = _totem(spot, "charger_totem", 1.12, (0.1, 5.7), 0.28, WHITE)
    _foundation(spot, board, (0.85, 0.55), 0.1)
    return [Box(0.6, 0.2, 4)]


def _framed(spot, size, bottom, images):
    """Sign on two posts; images: front, then back if there is one."""
    width, height = size
    front = spot.panel(width)
    for u in (width * 0.12, width * 0.88 - 0.1):
        front.box("light_pole", (u, u + 0.1), (-0.4, bottom + height), (-0.14, -0.04), BLACK, sides="flrtk")
    front.box("v_lacquer", (0, width), (bottom, bottom + height), (-0.04, 0.04), WHITE, sides="flrtkb")
    for side, image in zip((front, front.back(width)), images, strict=False):
        stick_image(side, image, 0.04, bottom + 0.04, width - 0.08, height - 0.08, 0.04 + 0.01)


def poster(spot, values, rng):
    """poster x y heading width height bottom image [image on the back]"""
    width, height, bottom, *images = values
    _framed(spot, (width, height), bottom, images)
    if bottom < 1.6:
        return [Box(width / 2, 0.15, bottom + height)]
    return [Box(width / 2 * 0.8, 0.12, 1.8)]


def town_sign(spot, values, rng):
    _framed(spot, (2.6, 1.0), 1.9, ["town"])
    return [Box(0.1, 0.1, 2.0, sideways=u) for u in (-1, 1)]


def advert(spot, values, rng):
    board = spot.panel(3.5)
    for u in (0, 3.34):
        board.box("v_lacquer", (u, u + 0.16), (-0.3, 1.35), (-0.08, 0.08), BLACK, sides="flrtk")
    board.box("v_lacquer", (0.16, 3.34), (0.22, 1.2), (-0.02, 0.02), BLUE, sides="fk")
    stick_image(board, "advert", 0.16, 0.22, 3.18, 0.98, 0.03)
    return [Box(1.75, 0.1, 1.3)]


def wall_sign(spot, values, rng):
    """shop_sign x y heading width height bottom image"""
    width, height, bottom, image = values
    board = spot.panel(width)
    across, upwards = (-0.04, width + 0.04), (bottom - 0.04, bottom + height + 0.04)
    board.box("v_lacquer", across, upwards, (-0.05, 0.08), GREY * 0.6)
    stick_image(board, image, 0, bottom, width, height, 0.09)
    return []


def banner(spot, values, rng):
    """banner x y heading length height bottom thickness colour [image place width height]…"""
    length, height, bottom, thickness, colour, *images = values
    board = spot.panel(length)
    board.box("v_lacquer", (0, length), (bottom, bottom + height), (-0.05, thickness), linear(colour))
    for k in range(0, len(images), 4):
        image, u, width, tall = images[k : k + 4]
        stick_image(board, image, u, bottom + (height - tall) / 2, width, tall, thickness + 0.012)
    return []


def flag(spot, values, rng):
    """flag x y heading image: 4.5 m feather flag"""
    front, z = spot.panel(0.8), spot.base
    foot = front.start
    spot.mesh.tube("v_lacquer", [*foot, z - 0.1], [*foot, z + 4.8], 0.03, STAINLESS, 6)
    spot.mesh.block("v_plaster", foot, front.along, (0.25, 0.25), (z - 0.1, z + 0.12), CONCRETE)
    for side in (front, front.back(0.8)):
        stick_image(side, values[0], 0.04, 1.2, 0.72, 3.5, 0.012)
    return [Box(0.25, 0.25, 1.0)]


def mast(spot, values, rng):
    """mast x y heading colour: flag at the top of a mast"""
    centre, along, z, colour = spot.centre, spot.panel().along, spot.base, linear(values[0])
    spot.mesh.tube("v_lacquer", [*centre, z - 0.1], [*centre, z + 7.5], 0.06, WHITE, 8, 0.035)
    cloth = [np.r_[centre + along * u, z + h] for u, h in ((0.05, 5.9), (1.55, 5.75), (1.6, 6.95), (0.05, 7.25))]
    for side in (cloth, cloth[::-1]):
        spot.mesh.quad("v_plaster", side, [(0, 0), (1, 0), (1, 1), (0, 1)], colour)
    return [Box(0.07, 0.07, 3)]
