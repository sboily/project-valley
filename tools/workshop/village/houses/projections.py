"""What sticks out of the walls: balconies, railings, porches, galleries, canopies, blinds, downpipes.

u, v: place on the wall. Nothing overhangs the road: Wall.reach shortens what would.
"""

import numpy as np

from workshop.village.drawing.colours import GLASS, STONE, WROUGHT_IRON, ZINC, linear

STEP_HEIGHT, STEP_DEPTH = 0.17, 0.28  # stairs of the porches (m)
BLINDS = [linear("2f6f58"), linear("8d2f2a"), linear("b9b2a0"), linear("35557f")]
CANOPY_ROOF = linear("77736b")


def railing(wall, u, v, d, wood, height=0.95):
    """Wooden rails and bars, d in front of the wall, between u = (from, to); goes back to the wall at both ends."""
    u0, u1 = u
    upwards = (v + 0.1, v + height)
    if not wall.detailed:
        wall.box("v_wood", u, upwards, (d - 0.04, d), wood, True, "fk")
        return
    rails = [(y, y + 0.08) for y in (v + 0.1, v + height - 0.08)]
    for rail in rails:
        wall.box("v_wood", u, rail, (d - 0.07, d), wood, False, "fktb")
    for x in np.linspace(u0 + 0.06, u1 - 0.06, max(2, int((u1 - u0) / 0.16))):
        a, b, (y0, y1) = x - 0.045, x + 0.045, upwards
        wall.face("v_wood", (a, b), upwards, d - 0.02, wood * 0.92, True)
        back = [(b, y0, d - 0.05), (a, y0, d - 0.05), (a, y1, d - 0.05), (b, y1, d - 0.05)]
        wall.quad("v_wood", back, wood * 0.8, None, True)
    for x in u:
        wall.box("v_wood", (x - 0.05, x + 0.05), (v, v + height + 0.04), (d - 0.1, d), wood, True, "flrtk")
        if d > 0.5:
            for rail in rails:
                wall.box("v_wood", (x - 0.03, x + 0.03), rail, (0, d), wood, False, "lrtb")
            for y in np.arange(0.12, d - 0.08, 0.16):
                wall.box("v_wood", (x - 0.012, x + 0.012), upwards, (y, y + 0.09), wood * 0.92, True, "lr")


def balcony(wall, u, v, width):
    wood = wall.woodwork
    u, width = max(u, 0.02), min(width, wall.length - max(u, 0.02) - 0.02)
    d = wall.reach(u, u + width, 1.05, v - 0.4)
    if width < 0.8 or d < 0.3:
        return
    wall.box("v_wood", (u, u + width), (v - 0.16, v), (0, d), wood)
    railing(wall, (u, u + width), v, d, wood)
    if wall.detailed:  # beams
        for x in np.linspace(u + 0.25, u + width - 0.25, max(2, round(width / 2))):
            wall.box("v_wood", (x - 0.07, x + 0.07), (v - 0.36, v - 0.16), (0, d * 0.85), wood * 0.8, sides="flrb")


def iron_balcony(wall, u, v, width):
    d, right = 0.55, u + width
    wall.box("v_plaster", (u, right), (v - 0.1, v), (0, d), STONE * 0.8)
    if not wall.detailed:
        return
    for y in (0.1, 0.92):
        rail = (v + y, v + y + 0.03)
        wall.box("light_pole", (u, right), rail, (d - 0.03, d), WROUGHT_IRON, sides="fk")
        for x in (u, right):
            wall.box("light_pole", (x, x + 0.02), rail, (0, d), WROUGHT_IRON, sides="lr")
    for x in np.arange(u, u + width + 0.01, 0.12):
        bar = (x - 0.008, x + 0.008), (v + 0.1, v + 0.93), (d - 0.025, d - 0.005)
        wall.box("light_pole", *bar, WROUGHT_IRON, sides="flrk")


def porch(wall, u, v, width, low=-0.8):
    """Terrace in front of a raised door, with its steps at one end; low: its bottom, buried."""
    u, width = max(u, 0), min(width, wall.length - max(u, 0))
    steps = int(np.ceil(max(v, STEP_HEIGHT) / STEP_HEIGHT))
    stairs = steps * STEP_DEPTH
    d = wall.reach(u, u + width, 1.35)
    if d < 0.5:
        return
    # steps at the end that is not on the road side
    side = 0
    if wall.reach(u + width, u + width + stairs, d) > d - 0.01:
        side = 1
    elif wall.reach(u - stairs, u, d) > d - 0.01:
        side = -1
    elif width > stairs + 1.2:  # otherwise they are taken from the length of the terrace
        width -= stairs
        side = 1
    wall.box("v_plaster", (u, u + width), (low, v), (0, d), wall.colour * 0.8, sides="flrt")
    for k in range(steps if side else 0):
        near, far = k * STEP_DEPTH, (k + 1) * STEP_DEPTH
        step = (u + width + near, u + width + far) if side > 0 else (u - far, u - near)
        levels = (low, v - (k + 1) * v / (steps + 1))
        wall.box("v_plaster", step, levels, (0.1, d - 0.1), STONE * 0.8, sides="frt" if side > 0 else "flt")
    if v > 0.45:
        railing(wall, (u, u + width), v, d, wall.woodwork * 0.8)


def gallery(wall, u, v, width, height):
    """Glazed wooden gallery, under its own small roof."""
    wood = wall.woodwork
    width = min(width, wall.length - u)
    right, sill, lintel = u + width, v + height * 0.44, v + height * 0.92
    d = max(wall.reach(u, right, 1.0, v), 0.3)
    wall.box("v_wood", (u, right), (v, sill), (0, d), wood, True)
    wall.box("v_wood", (u, right), (lintel, v + height), (0, d), wood)
    posts = np.linspace(u + 0.12, u + width - 0.12, max(2, round(width / 1.35)) + 1)
    wall.box("v_glass", (u + 0.06, right - 0.06), (sill, lintel), (0, d - 0.06), GLASS, sides="flr")
    for x in posts:
        wall.box("v_wood", (x - 0.12, x + 0.12), (sill, lintel), (d - 0.14, d), wood, True, "flr")
    if wall.detailed:
        for x in posts:
            wall.face("v_wood", (x - 0.04, x + 0.04), (v + 0.05, v + height * 0.4), d + 0.015, wood * 0.7, True)
    canopy(wall, u - 0.15, v + height - 0.05, width + 0.3, d + 0.35, 0.35)


def canopy(wall, u, v, width, depth=1.15, rise=0.5):
    """Small sloping roof above a door or a shop window; v: height of its lower edge."""
    wood = wall.woodwork
    u, width = max(u, -0.4), min(width, wall.length + 0.4 - max(u, -0.4))
    right, d = u + width, wall.reach(u, u + width, depth, v - 0.1)
    rise *= d / depth
    if d < 0.3:
        return
    top, slope = v + rise, np.hypot(d, rise)
    covering = [(u, v, d), (right, v, d), (right, top, 0), (u, top, 0)]
    wall.quad("v_ribbed", covering, CANOPY_ROOF, [(0, 0), (width, 0), (width, slope), (0, slope)])
    underside = [(u, top - 0.1, 0), (right, top - 0.1, 0), (right, v - 0.1, d), (u, v - 0.1, d)]
    wall.quad("v_wood", underside, wood, [(0, 0), (0, width), (slope, width), (slope, 0)])
    wall.face("v_wood", (u, right), (v - 0.1, v), d, wood * 0.8)
    left_side = [(u, top - 0.1, 0), (u, v - 0.1, d), (u, v, d), (u, top, 0)]
    right_side = [(right, v - 0.1, d), (right, top - 0.1, 0), (right, top, 0), (right, v, d)]
    for side in (left_side, right_side):
        wall.quad("v_wood", side, wood * 0.8)
    if wall.detailed:  # brackets
        for x in np.linspace(u + 0.4, u + width - 0.4, max(2, round(width / 3))):
            wall.box("v_wood", (x - 0.06, x + 0.06), (v - 0.75, top - 0.15), (0, 0.12), wood * 0.8, True, "flr")


def blind(wall, u, v, width):
    """Shop blind, open; v: height of its lower edge."""
    colour = BLINDS[int(wall.start[0] + u) % 4]
    right, d = u + width, wall.reach(u, u + width, 1.25, v - 0.3)
    top = v + 0.44 * d
    if d < 0.3:
        return
    wall.quad("v_plaster", [(u, v, d), (right, v, d), (right, top, 0), (u, top, 0)], colour)
    wall.quad("v_plaster", [(u, top, 0), (right, top, 0), (right, v, d), (u, v, d)], colour * 0.6)
    wall.face("v_plaster", (u, right), (v - 0.22, v), d, colour)
    wall.quad("v_plaster", [(right, v - 0.22, d), (u, v - 0.22, d), (u, v, d), (right, v, d)], colour * 0.6)


def downpipe(wall, u, top):
    wall.box("steel", (u - 0.045, u + 0.045), (-0.3, top), (0.03, 0.12), ZINC, sides="flr")
