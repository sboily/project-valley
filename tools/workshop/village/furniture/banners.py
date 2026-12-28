"""What hangs above the road: wooden gantry with pennants, metal banner with the name of the village.

axis, left: point of the route and unit vector towards its left; base: altitude of the road.
"""

import numpy as np

from workshop.village.drawing.colours import WROUGHT_IRON, linear
from workshop.village.drawing.panel import Panel
from workshop.village.drawing.sign_sheet import shop_sign

TEXTS = {"street_banner": ("LE MONÊTIER-LES-BAINS", "SERRE CHEVALIER VALLÉE")}
FEET = 1.7  # from the edge of the road to the middle of the feet of the gantry (m)
PENNANTS = 26
PENNANT_COLOURS = [linear(code) for code in ("e6e1d6", "c23b33", "e2b93c", "4a8a4e")]


def gantry(mesh, axis, left, half_width, base):
    wood, reach = linear("6d5a46"), half_width + FEET
    beam = Panel(mesh, axis + left * reach, axis - left * reach, base)
    length = beam.length
    for u in (0, length):
        beam.box("v_plaster", (u - 0.6, u + 0.6), (-0.5, 0.95), (-0.5, 0.5), linear("a9a59b"), sides="flrkt")
        beam.box("v_wood", (u - 0.16, u + 0.16), (0.95, 6.3), (-0.16, 0.16), wood, True, "flrk")
    beam.box("v_wood", (-0.7, length + 0.7), (6.05, 6.4), (-0.17, 0.17), wood, sides="flrktb")
    for u, inwards in ((0.1, 1), (length - 0.1, -1)):  # braces
        for d, side in ((0.1, 1), (-0.1, -1)):
            brace = [
                (u, 4.6, d),
                (u + 0.25 * inwards, 4.6, d),
                (u + 1.65 * inwards, 6.05, d),
                (u + 1.4 * inwards, 6.05, d),
            ]
            beam.quad("v_wood", brace if inwards * side > 0 else brace[::-1], wood)
    u = np.linspace(0.6, length - 0.6, PENNANTS + 1)
    v = 5.95 - 0.55 * (1 - (2 * np.linspace(0, 1, PENNANTS + 1) - 1) ** 2)
    for k in range(PENNANTS):
        end = (u[k] + 0.24, v[k], 0)
        pennant = [(u[k] + 0.04, v[k], 0), (u[k] + 0.12, v[k] - 0.32, 0), end, end]
        beam.quad("v_plaster", pennant, PENNANT_COLOURS[k % 4])
        beam.quad("v_plaster", pennant[::-1], PENNANT_COLOURS[k % 4])


def street_banner(mesh, axis, left, base):
    reach = 2.9
    front = Panel(mesh, axis + left * reach, axis - left * reach, base)
    back = Panel(mesh, axis - left * reach, axis + left * reach, base)
    length = front.length
    for v in (5.35, 6.75):
        front.box("light_pole", (0, length), (v, v + 0.05), (-0.025, 0.025), WROUGHT_IRON, sides="fktb")
    for u in (0, length - 0.05):
        front.box("light_pole", (u, u + 0.05), (5.35, 6.8), (-0.025, 0.025), WROUGHT_IRON, sides="flrk")
    village, valley = TEXTS["street_banner"]
    for panel in (front, back):
        shop_sign(panel, 0.15, 6.08, length - 0.3, 0.6, village)
        shop_sign(panel, 0.15, 5.45, length - 0.3, 0.55, valley)
    for cable in ((-1.6, 0), (length, length + 1.6)):
        front.box("light_pole", cable, (6.74, 6.76), (-0.01, 0.01), WROUGHT_IRON, sides="fktb")
