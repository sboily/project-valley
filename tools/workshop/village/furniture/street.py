"""Street furniture of the village: flower boxes, benches, fountains, crosses, lamps, bus shelter…

Each function draws one object at a Spot and returns the boxes that stop the cars. They have the same arguments as all
the objects of catalogue.py; only the flower boxes draw something at random.
"""

import numpy as np
import shapely

from workshop.village.drawing.colours import GERANIUM, LEAF, STONE, WROUGHT_IRON, linear
from workshop.village.drawing.outlines import arch
from workshop.village.drawing.panel import Panel
from workshop.village.drawing.sign_sheet import shop_sign
from workshop.village.furniture.spot import Box

CORNERS = ((-1, -1), (1, -1), (1, 1), (-1, 1))
TEXTS = {"bus_shelter": ("ÉGLISE",), "totem": ("LE MONÊTIER",)}  # on their boards


def flower_box(spot, values, rng):
    box, wood = spot.panel(1.15), linear("a8743e")
    for v, shade in ((0.06, 1), (0.26, 0.92), (0.46, 1.04)):
        box.box("v_wood", (0, 1.15), (v, v + 0.19), (-0.3, 0.3), wood * shade, sides="flrk")
    box.box("v_wood", (-0.04, 1.19), (0.64, 0.69), (-0.34, 0.34), wood, sides="flrkt")
    for u in (0.02, 1.04):
        box.box("v_wood", (u, u + 0.09), (0, 0.66), (-0.33, 0.33), wood * 0.8, True, "flrk")
    for _ in range(110):
        _petal(box, rng)
    return [Box(0.6, 0.35, 0.7)]


def _petal(box, rng):
    """Leaf or flower: a small facet, seen from both sides, in an irregular ball."""
    k = rng.random()
    is_leaf = k < 0.55
    a, e = rng.uniform(0, 6.28), rng.uniform(-0.2, 1.2)
    r = rng.uniform(0.6, 1.0) if is_leaf else rng.uniform(0.85, 1.15)
    place = np.array(
        [
            0.575 + 0.5 * r * np.cos(a) * np.cos(e),
            0.7 + 0.30 * r * max(np.sin(e), -0.05) + rng.uniform(0, 0.08),
            0.27 * r * np.sin(a) * np.cos(e),
        ]
    )
    size = rng.uniform(0.045, 0.085) if is_leaf else rng.uniform(0.03, 0.05)
    if is_leaf:
        colour = LEAF * rng.uniform(0.5, 1.5)
    else:
        colour = GERANIUM * rng.uniform(0.8, 1.3) if k < 0.9 else linear("ead9e0")
    x = rng.normal(size=3)
    x /= np.linalg.norm(x)
    y = np.cross(x, rng.normal(size=3))
    y /= np.linalg.norm(y)
    corners = [tuple(place + size * (c * x + d * y)) for c, d in CORNERS]
    box.quad("v_plaster", corners, colour)
    box.quad("v_plaster", corners[::-1], colour)


def bench(spot, values, rng):
    seat, wood = spot.panel(1.7), linear("8f6a42")
    seat.box("v_wood", (0, 1.7), (0.42, 0.48), (-0.2, 0.22), wood, sides="flrktb")
    seat.box("v_wood", (0, 1.7), (0.62, 0.84), (-0.27, -0.22), wood, sides="flrkt")
    for u in (0.15, 1.45):
        for d, top in ((-0.3, 0.84), (0.1, 0.42)):
            seat.box("v_wood", (u, u + 0.1), (0, top), (d, d + 0.08), wood * 0.7, True, "flrk")
    return [Box(0.85, 0.3, 0.8)]


def fountain(spot, values, rng):
    """Basin, water, and a pillar with its spout at the back."""
    panel, block = spot.panel(), spot.mesh.block
    along, outward, centre, z = panel.along, panel.outward, spot.centre, spot.base
    stone = STONE * 0.95
    for forward, sideways, size in (
        (0.55, 0, (1.1, 0.09)),
        (-0.55, 0, (1.1, 0.09)),
        (0, 1.01, (0.09, 0.5)),
        (0, -1.01, (0.09, 0.5)),
    ):
        block("v_plaster", centre + outward * forward + along * sideways, along, size, (z - 0.2, z + 0.62), stone)
    block("pool_water", centre, along, (0.95, 0.5), (z, z + 0.5), linear("5d7470"))
    pillar = centre - outward * 0.72
    block("v_plaster", pillar, along, (0.24, 0.2), (z - 0.2, z + 1.5), stone)
    block("v_plaster", pillar, along, (0.3, 0.26), (z + 1.5, z + 1.6), stone, underside=True)
    block("v_plaster", pillar, along, (0.28, 0.24), (z + 1.6, z + 1.9), stone, 0.1)
    spout = centre - outward * 0.42
    block("light_pole", spout, outward, (0.14, 0.02), (z + 1.02, z + 1.07), WROUGHT_IRON, underside=True)
    return [Box(1.1, 0.9, 1.2)]


def cross(spot, values, rng):
    along, block, centre, z = spot.panel().along, spot.mesh.block, spot.centre, spot.base
    block("v_plaster", centre, along, (0.45, 0.45), (z - 0.3, z + 0.5), STONE)
    block("v_plaster", centre, along, (0.28, 0.28), (z + 0.5, z + 1.2), STONE, 0.8)
    block("light_pole", centre, along, (0.04, 0.04), (z + 1.2, z + 3.1), WROUGHT_IRON)
    block("light_pole", centre, along, (0.5, 0.04), (z + 2.4, z + 2.48), WROUGHT_IRON, underside=True)
    return [Box(0.45, 0.45, 1.2)]


def street_lamp(spot, values, rng):
    """road/street_lamps.py finds the lit face by its size: 0.48 x 0.18 m."""
    panel, block, z, grey = spot.panel(), spot.mesh.block, spot.base, linear("868a8c")
    along, outward = panel.along, panel.outward
    block("v_plaster", spot.centre, along, (0.062, 0.062), (z - 0.3, z + 6.6), grey, 0.6)
    arm, head = spot.centre + outward * 0.7, spot.centre + outward * 1.45
    block("v_plaster", arm, outward, (0.72, 0.03), (z + 6.56, z + 6.62), grey, underside=True)
    block("v_plaster", head, outward, (0.34, 0.13), (z + 6.5, z + 6.62), grey * 0.5, 0.85)
    block("lamp_neutral", head, outward, (0.24, 0.09), (z + 6.47, z + 6.5), grey, underside=True)
    return [Box(0.09, 0.09, 3.0)]


def shrine(spot, values, rng):
    """Small open chapel on four pillars, with its statue."""
    panel, block = spot.panel(), spot.mesh.block
    along, outward, centre, z = panel.along, panel.outward, spot.centre, spot.base
    stone = linear("d8cdb8")
    block("v_stone", centre, along, (2.2, 1.6), (z - 0.3, z + 0.45), STONE)
    block("v_plaster", centre, along, (2.05, 1.45), (z + 0.44, z + 0.47), LEAF)
    for bottom, top, half in ((0.4, 0.75, 0.85), (0.75, 1.75, 0.62), (1.75, 1.95, 0.75)):
        block("v_plaster", centre, along, (half, half), (z + bottom, z + top), stone, underside=True)
    for a, b in CORNERS:
        pillar, pinnacle = (centre + (along * a + outward * b) * k for k in (0.5, 0.58))
        block("v_plaster", pillar, along, (0.085, 0.085), (z + 1.95, z + 3.35), stone)
        block("v_plaster", pillar, along, (0.13, 0.13), (z + 3.35, z + 3.5), stone, underside=True)
        block("v_plaster", pinnacle, along, (0.1, 0.1), (z + 4.0, z + 4.6), stone, 0.1)
    block("v_plaster", centre, along, (0.24, 0.2), (z + 1.95, z + 3.0), linear("efe9dc"), 0.6)
    gable = shapely.Polygon([(0, 0), (1.32, 0), (1.32, 0.35), (0.66, 1.05), (0, 0.35)])
    opening = shapely.Polygon(arch(0.27, -0.1, 0.78, 0.65, 0.39))
    for d in (along, outward, -along, -outward):
        e = np.array([-d[1], d[0]])
        side = Panel(spot.mesh, centre + d * 0.66 - e * 0.66, centre + d * 0.66 + e * 0.66, z + 3.5)
        side.polygon("v_plaster", gable.difference(opening), 0, stone)
        side.polygon("v_plaster", gable, -0.12, stone * 0.8)
    block("v_plaster", centre, along, (0.5, 0.5), (z + 4.0, z + 5.0), linear("a8674a"), 0.12)
    block("v_plaster", centre, along, (0.1, 0.1), (z + 4.9, z + 5.5), stone, 0.5)
    block("v_plaster", centre, along, (0.22, 0.05), (z + 5.25, z + 5.33), stone, underside=True)
    return [Box(2.2, 1.6, 0.6)]


def bus_shelter(spot, values, rng):
    """Wooden shelter under a gable roof; the place given is the middle of its front."""
    mesh, z, wood = spot.mesh, spot.base, linear("7a4a2a")
    panel = spot.panel(4.0)
    corner, along, outward = panel.start, panel.along, panel.outward
    front, back = (Panel(mesh, corner - outward * d, corner + along * 4 - outward * d, z) for d in (0, 2.4))
    for side in (front, back):
        for u in (0, 3.82):
            side.box("v_wood", (u, u + 0.18), (-0.3, 2.4), (-0.09, 0.09), wood, True, "flrk")
        side.box("v_wood", (0, 4), (2.3, 2.5), (-0.09, 0.09), wood, sides="flrkb")
    back.box("v_wood", (0.18, 3.82), (0.1, 2.3), (-0.03, 0.03), wood * 1.3, sides="fk")
    back.box("v_wood", (0.4, 3.6), (0.42, 0.5), (0.03, 0.5), wood * 1.4)
    middle = corner + along * 2 - outward * 1.2

    def place(u, d, height):
        return np.r_[middle + along * u + outward * d, z + height]

    uv = [(0, 0), (5.2, 0), (5.2, 2.1), (0, 2.1)]
    for s in (1, -1):
        slope = [
            place(-2.6 * s, 1.8 * s, 2.35),
            place(2.6 * s, 1.8 * s, 2.35),
            place(2.6 * s, 0, 3.5),
            place(-2.6 * s, 0, 3.5),
        ]
        mesh.quad("v_shingle", slope, uv, linear("6f665a"))
        mesh.quad("v_wood", [p - [0, 0, 0.1] for p in slope[::-1]], uv, wood)
    for s in (1, -1):
        gable = [place(2.45 * s, -1.5 * s, 2.45), place(2.45 * s, 1.5 * s, 2.45), place(2.45 * s, 0, 3.4)]
        mesh.triangles("v_wood", gable, np.array([[0, 0], [3, 0], [1.5, 1]]), wood * 1.2)
    shop_sign(front, 1.2, 2.02, 1.6, 0.26, *TEXTS["bus_shelter"])
    return [Box(2.1, 1.3, 2.4, forward=-1.2)]


def totem(spot, values, rng):
    """Direction board: the name of the village above nine coloured strips."""
    board, wood = spot.panel(1.7), linear("6e4526")
    for u in (0, 1.56):
        board.box("v_wood", (u, u + 0.14), (-0.3, 3.1), (-0.08, 0.08), wood, True, "flrkt")
    board.box("v_wood", (0.1, 1.6), (2.75, 3.05), (-0.05, 0.06), wood * 0.8, sides="fkt")
    shop_sign(board, 0.2, 2.78, 1.3, 0.24, *TEXTS["totem"])
    for k, code in enumerate(["c98a2c"] * 3 + ["8a7452"] * 3 + ["2f5f9a"] * 2 + ["7fa0c0"]):
        strip = (0.16, 1.54), (2.45 - k * 0.25, 2.66 - k * 0.25), (-0.02, 0.05)
        board.box("v_plaster", *strip, linear(code), sides="fk")
    return [Box(0.85, 0.1, 2.5)]
