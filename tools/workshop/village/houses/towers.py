"""Small towers that lean against the facades of some houses."""

import numpy as np

from workshop.village.drawing.colours import GLASS, WROUGHT_IRON, linear

FACETS = 24  # of a round tower


def round_tower(wall, u, radius, projection, height):
    """Tower with a conical roof; projection: distance from the wall to its axis."""
    r, d = radius, projection
    a = np.linspace(-np.pi, np.pi, FACETS + 1)
    x, y = u + r * np.sin(a), d + r * np.cos(a)
    eave_x, eave_y = u + (x - u) * 1.18, d + (y - d) * 1.18
    eaves, tip, shingle = height - 0.12, (u, height + r * 0.75, d), linear("6d665c")
    for i in range(FACETS):
        j = i + 1
        wall.quad(
            "v_plaster",
            [(x[i], -1, y[i]), (x[j], -1, y[j]), (x[j], height, y[j]), (x[i], height, y[i])],
            wall.colour,
            [(i * r * 0.26, -1), (j * r * 0.26, -1), (j * r * 0.26, height), (i * r * 0.26, height)],
        )
        one, other = (eave_x[i], eave_y[i]), (eave_x[j], eave_y[j])
        edge = [(one[0], eaves, one[1]), (other[0], eaves, other[1])]
        top = [(one[0], height, one[1]), (other[0], height, other[1])]
        wall.quad("v_wood", [*edge, *top[::-1]], linear("4a3a2c"))
        middle = ((i + 0.5) * r * 0.3, r * 1.3)
        wall.quad("v_shingle", [*top, tip, tip], shingle, [(i * r * 0.3, 0), (j * r * 0.3, 0), middle, middle])
        axis = (u, eaves, d)
        wall.quad("v_wood", [*edge[::-1], axis, axis], shingle * 0.6)
    for v in (height - 2.7, height - 5.4):
        front = d + r - 0.1
        wall.box("v_glass", (u - 0.28, u + 0.28), (v, v + 0.8), (front, d + r + 0.015), GLASS, sides="f")
        frame = (u - 0.33, u + 0.33), (v - 0.05, v + 0.85), (front, d + r + 0.008)
        wall.box("v_wood", *frame, wall.woodwork, sides="f")


def square_tower(wall, u, width, depth, height):
    """Tower set into the wall, with a pointed roof and its finial."""
    centre = wall.start + wall.along * (u + width / 2) - wall.outward * (depth / 2 - 0.03)
    size, eaves = (width / 2, depth / 2), (width / 2 + 0.3, depth / 2 + 0.3)
    z = wall.base
    top = z + height
    block = wall.mesh.block
    block("v_plaster", centre, wall.along, size, (z - 1, top), wall.colour)
    block("v_wood", centre, wall.along, eaves, (top, top + 0.15), linear("3a3532"), underside=True)
    block("v_shingle", centre, wall.along, eaves, (top + 0.15, top + 1.5), linear("4a4846"), 0.04)
    block("light_pole", centre, wall.along, (0.025, 0.025), (top + 1.4, top + 2.3), WROUGHT_IRON)
    middle = u + width / 2
    window = (middle - 0.18, middle + 0.18), (height - 1.9, height - 1.1), (0, 0.045)
    wall.box("v_glass", *window, GLASS, sides="f")
