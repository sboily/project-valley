"""The statue of France, by Antoine Bourdelle, on the highest rock of the fortress of Briançon."""

import numpy as np

from workshop.village.drawing.colours import linear
from workshop.village.drawing.mesh import Obstacle

PLACE = np.array([987642.9, 6428857.0])
FACING = np.array([0.35, -0.94])  # down the valley of the Durance
PEDESTAL = 4.2  # m
BRONZE = linear("4c5a4e")
STONE = linear("a99c86")


def draw(mesh, ground):
    foot = float(ground(PLACE[:1], PLACE[1:])[0])
    facing = FACING / np.hypot(*FACING)
    aside = np.array([-facing[1], facing[0]])
    for half, bottom, top, taper in ((2.2, -1.5, 0.6, 1.0), (1.7, 0.6, 3.8, 0.92), (1.8, 3.8, PEDESTAL, 1.0)):
        mesh.block("v_stone", PLACE, facing, (half, half), (foot + bottom, foot + top), STONE, taper, True)

    def at(sideways, forwards, height):
        return np.r_[PLACE + aside * sideways + facing * forwards, foot + PEDESTAL + height]

    def limb(start, end, radius, end_radius, sides=10):
        mesh.tube("v_lacquer", at(*start), at(*end), radius, BRONZE, sides, end_radius)

    limb((0, 0, 0), (0, 0, 3.4), 1.15, 0.85, 14)  # long pleated robe
    limb((0, 0, 3.4), (0, 0.05, 5.0), 0.85, 0.7, 14)
    limb((0, 0.05, 5.0), (0, 0.1, 6.5), 0.7, 0.95, 14)  # chest
    limb((0, 0.1, 6.5), (0, 0.12, 7.0), 0.95, 0.28, 14)
    limb((0, 0.12, 6.9), (0, 0.2, 7.5), 0.26, 0.24)
    limb((0, 0.2, 7.35), (0, 0.24, 8.0), 0.42, 0.46)  # head and helmet
    limb((0, 0.24, 8.0), (0, 0.1, 8.55), 0.46, 0.1)
    limb((-0.85, 0.1, 6.5), (-1.55, 0.6, 7.5), 0.27, 0.22)  # right arm: the hand shades the eyes
    limb((-1.55, 0.6, 7.5), (-0.4, 0.85, 8.0), 0.21, 0.13)
    limb((0.85, 0.1, 6.5), (1.35, 0.3, 5.2), 0.27, 0.22)  # left arm, on the spear
    limb((1.35, 0.3, 5.2), (1.55, 0.75, 5.9), 0.21, 0.14)
    limb((1.55, 0.8, 0), (1.55, 0.8, 9.6), 0.09, 0.07)
    limb((1.55, 0.8, 9.6), (1.55, 0.8, 10.4), 0.17, 0.01)
    corners = [PLACE + facing * a * 2.2 + aside * b * 2.2 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for a, b in zip(corners, corners[1:] + corners[:1], strict=True):
        mesh.obstacles.append(Obstacle(a, b, foot - 1, foot + PEDESTAL))
