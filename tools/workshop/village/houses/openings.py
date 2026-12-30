"""Openings of the facades: windows, shutters, doors, arches, shop windows, garages, loggias.

u, v: bottom left corner on the wall. Seen from afar (wall.detailed is False), each one is only a coloured rectangle.
"""

import numpy as np
import shapely

from workshop.village.drawing.colours import (
    CURTAIN,
    GLASS,
    LIGHT_STONE,
    SHOP_GLASS,
    STONE,
    WROUGHT_IRON,
    linear,
)
from workshop.village.drawing.outlines import arch, rectangle

FRAME = 0.065  # width of the window frames (m)


def joinery(wall, opening, d, leaves=2, transom=True, glass=GLASS):
    """Frame and pane at the back of a rectangular opening (u, v, width, height)."""
    u, v, width, height = opening
    e, right, top = FRAME, u + width, v + height
    wall.face("v_glass", (u + e, right - e), (v + e, top - e), d, glass)
    bars = [
        ((u, u + e), (v, top)),
        ((right - e, right), (v, top)),
        ((u + e, right - e), (v, v + e)),
        ((u + e, right - e), (top - e, top)),
    ]
    for k in range(1, leaves):
        middle = u + width * k / leaves
        bars.append(((middle - e / 2, middle + e / 2), (v + e, top - e)))
    if transom and height > 1.1:
        bars.append(((u + e, right - e), (v + height * 0.68, v + height * 0.68 + 0.035)))
    for across, upwards in bars:
        wall.face("v_wood", across, upwards, d + 0.03, wall.woodwork, upwards[1] - upwards[0] > across[1] - across[0])


def curtains(wall, opening, d, share=0.16):
    """Behind three windows out of five; share: of the width that each side hides, at least."""
    u, v, width, height = opening
    k = int(abs(u * 37 + v * 91 + wall.seed * 13)) % 5
    if wall.detailed and k < 3:
        w = width * (share + 0.05 * k)
        for x in (u + 0.07, u + width - 0.07 - w):
            wall.face("v_plaster", (x, x + w), (v + 0.08, v + height - 0.08), d + 0.012, CURTAIN * 0.55)


def _shutter(wall, u, v, width, height):
    wood = wall.woodwork
    wall.box("v_wood", (u, u + width), (v, v + height), (0.02, 0.06), wood, True)
    for k in (0.14, 0.8):
        cross = (v + height * k, v + height * k + 0.09)
        wall.face("v_wood", (u + 0.02, u + width - 0.02), cross, 0.068, wood * 0.8)


def window(wall, u, v, width, height, shutters=False, framed=False, rise=0.0):
    """framed: light surround; rise: height of the arch at the top."""
    right, top = u + width, v + height
    shutter_places = (u - width * 0.5 - 0.03, right + 0.03)
    if not wall.detailed:
        around = LIGHT_STONE * 0.8 if framed else wall.woodwork
        wall.face("v_wood", (u - 0.05, right + 0.05), (v - 0.05, top + 0.05), 0.015, around)
        wall.face("v_glass", (u + 0.05, right - 0.05), (v + 0.05, top - 0.05), 0.03, GLASS)
        if shutters:
            for x in shutter_places:
                wall.face("v_wood", (x, x + width * 0.5), (v, top), 0.045, wall.woodwork, True)
        return
    outline = arch(u, v, width, height, rise) if rise else rectangle(u, v, width, height)
    wall.reveal(outline, 0.2, np.minimum(wall.colour * 1.06, 0.9))
    joinery(wall, (u, v, width, height), -0.19, 1 if width < 0.62 else 2 if width < 1.7 else round(width / 0.9))
    curtains(wall, (u, v, width, height), -0.19)
    wall.box("v_plaster", (u - 0.08, right + 0.08), (v - 0.09, v), (-0.2, 0.07), wall.sill * 0.9)
    if framed:
        wall.surround(outline, 0.16, 0.02, LIGHT_STONE)
    if shutters:
        for x in shutter_places:
            _shutter(wall, x, v, width * 0.5, height)


def closed_shutters(wall, u, v, width, height):
    if not wall.detailed:
        wall.face("v_wood", (u, u + width), (v, v + height), 0.04, wall.woodwork, True)
        return
    _shutter(wall, u, v, width / 2 - 0.01, height)
    _shutter(wall, u + width / 2 + 0.01, v, width / 2 - 0.01, height)
    wall.box("v_plaster", (u - 0.06, u + width + 0.06), (v - 0.08, v), (0, 0.08), STONE * 0.9)


def door(wall, u, v, width, height, glazed=False):
    wood, right, top = wall.woodwork, u + width, v + height
    if not wall.detailed:
        wall.face("v_wood", (u, right), (v, top), 0.03, wood, True)
        return
    wall.reveal(rectangle(u, v, width, height), 0.16, wall.colour)
    if glazed:
        glass = (u, v + 0.45, width, height - 0.45)
        joinery(wall, glass, -0.15, 1 if width < 1.15 else 2, False)
        wall.face("v_wood", (u, right), (v, v + 0.5), -0.115, wood, True)
        curtains(wall, glass, -0.15)
    else:
        wall.face("v_wood", (u, right), (v, top), -0.15, wood, True)
        for across, upwards in (
            ((u, u + 0.09), (v, top)),
            ((right - 0.09, right), (v, top)),
            ((u, right), (top - 0.09, top)),
            ((u, right), (v + height * 0.42, v + height * 0.42 + 0.1)),
        ):
            upright = upwards[1] - upwards[0] > across[1] - across[0]
            wall.face("v_wood", across, upwards, -0.12, wood * 0.75, upright)
        handle = (u + width * 0.85, u + width * 0.85 + 0.035), (v + height * 0.45, v + height * 0.45 + 0.16)
        wall.box("light_pole", *handle, (-0.12, -0.07), WROUGHT_IRON)
    if v < 0.6:
        wall.box("v_plaster", (u - 0.08, right + 0.08), (v - 0.4, v), (-0.16, 0.22), STONE * 0.85, sides="flrt")


def arched_door(wall, u, v, width, height, glazed=False):
    rise = min(width / 2, height * (0.28 if width > 1.5 else 0.45))
    outline = arch(u, v, width, height, rise)
    shape = shapely.Polygon(outline)
    if not wall.detailed:
        wall.polygon("v_wood", shape, 0.03, wall.woodwork, True)
        wall.surround(outline, 0.18, 0.02, wall.colour * 0.85)
        return
    depth = 0.22 if glazed else 0.35
    wall.reveal(outline, depth, wall.colour * 0.95)
    wall.surround(outline, 0.2, 0.025, STONE * 0.8, "v_stone")
    if glazed:
        _arched_joinery(wall, shape, (u, v, width, height), depth, solid_bottom=True)
        return
    middle = shapely.box(u + width / 2 - 0.03, v, u + width / 2 + 0.03, v + height)
    wall.polygon("v_wood", shape, -depth, wall.woodwork, True)
    wall.polygon("v_wood", middle.intersection(shape), -depth + 0.02, wall.woodwork * 0.5, True)
    for k in (0.15, 0.5):
        cross = shapely.box(u, v + height * k, u + width, v + height * k + 0.12)
        wall.polygon("v_wood", cross.intersection(shape), -depth + 0.025, wall.woodwork * 0.75)


def arched_bay(wall, u, v, width, height):
    """Glazed bay with a light surround."""
    light = linear("e9e1cf")
    outline = arch(u, v, width, height, min(width / 2, height * 0.45))
    shape = shapely.Polygon(outline)
    if not wall.detailed:
        wall.polygon("v_glass", shape, 0.03, GLASS, True)
        wall.surround(outline, 0.18, 0.02, light)
        return
    wall.reveal(outline, 0.22, light)
    wall.surround(outline, 0.2, 0.025, light)
    _arched_joinery(wall, shape, (u, v, width, height), 0.22)


def _arched_joinery(wall, shape, opening, depth, solid_bottom=False):
    """Frame and pane at the back of an arched opening; shape: its polygon."""
    e, wood = 0.07, wall.woodwork
    u, v, width, height = opening
    wall.polygon("v_glass", shape, -depth, GLASS)
    wall.polygon("v_wood", shape.difference(shape.buffer(-e)), -depth + 0.03, wood)
    bars = [
        shapely.box(u + width * k - e / 2, v, u + width * k + e / 2, v + height)
        for k in ((0.5,) if width < 1.9 else (0.33, 0.67))
    ]
    y = v + height * 0.62
    bars.append(shapely.box(u, y, u + width, y + e))
    if solid_bottom:
        bars.append(shapely.box(u, v, u + width, v + 0.55))
    for bar in bars:
        wall.polygon("v_wood", bar.intersection(shape), -depth + 0.035, wood)


def shop_window(wall, u, v, width, height):
    right = u + width
    if not wall.detailed:
        wall.face("v_glass", (u, right), (v, v + height), 0.03, GLASS)
        return
    wall.reveal(rectangle(u, v, width, height), 0.22, wall.colour)
    joinery(wall, (u, v, width, height), -0.2, max(1, round(width / 1.25)), False, SHOP_GLASS)
    if v > 0.3:
        wall.box("v_plaster", (u - 0.06, right + 0.06), (v - 0.08, v), (-0.2, 0.06), STONE * 0.9)
    if v < 1.2 and height > 1.2:  # a few objects behind the glass
        rng = np.random.default_rng(int(abs(u * 100 + wall.start[0]) % 9999))
        x = u + 0.15
        while x < right - 0.5:
            w = rng.uniform(0.25, 0.6)
            top = v + 0.1 + rng.uniform(0.3, 0.75)
            wall.face("v_plaster", (x, x + w), (v + 0.1, top), -0.185, rng.uniform(0.05, 0.35, 3))
            x += w + rng.uniform(0.05, 0.5)


def garage(wall, u, v, width, height, glazed=False):
    """Sectional door; glazed: light frames around large panes."""
    across, upwards = (u, u + width), (v, v + height)
    colour = wall.woodwork * (1 if wall.woodwork.max() < 0.3 else 0.6)
    if glazed:
        depth = -0.2 if wall.detailed else 0.03
        if wall.detailed:
            wall.reveal(rectangle(u, v, width, height), 0.25, wall.colour)
        wall.face("v_plaster", across, upwards, depth, CURTAIN)
        for i, j in np.ndindex(4, 5):
            place = (u + width * (i + 0.06) / 4, u + width * (i + 0.94) / 4)
            wall.face("v_glass", place, (v + height * (j + 0.08) / 5, v + height * (j + 0.92) / 5), depth + 0.02, GLASS)
        return
    if not wall.detailed:
        wall.face("v_wood", across, upwards, 0.03, colour)
        return
    wall.reveal(rectangle(u, v, width, height), 0.25, wall.colour)
    wall.face("v_wood", across, upwards, -0.24, colour)
    for k in (1, 2, 3):
        joint = (v + height * k / 4 - 0.02, v + height * k / 4 + 0.02)
        wall.face("v_wood", across, joint, -0.23, colour * 0.5)


def french_window(wall, u, v, width, height):
    """Glazed from top to bottom, onto a balcony or a terrace."""
    right, top = u + width, v + height
    if not wall.detailed:
        wall.face("v_wood", (u, right), (v, top), 0.015, wall.woodwork)
        wall.face("v_glass", (u + 0.07, right - 0.07), (v + 0.07, top - 0.07), 0.03, GLASS)
        return
    wall.reveal(rectangle(u, v, width, height), 0.2, wall.colour)
    opening = (u, v, width, height)
    joinery(wall, opening, -0.19, 1 if width < 0.95 else max(2, round(width / 1.0)), False)
    curtains(wall, opening, -0.19, 0.04)


def recess(wall, opening, depth, colour, glazed):
    """Balcony set into the wall: light inner walls, and a window at the back; glazed: width of this window."""
    u, v, width, height = opening
    if not wall.detailed:
        wall.face("v_plaster", (u, u + width), (v, v + height), 0.02, colour * 0.3)
        wall.face("v_glass", (u + 0.2, u + 0.2 + glazed), (v + 0.05, v + 2.05), 0.035, GLASS)
        return
    wall.reveal(rectangle(u, v, width, height), depth, colour)
    wall.face("v_plaster", (u, u + width), (v, v + height), -depth, colour)
    joinery(wall, (u + 0.2, v + 0.05, glazed, min(2.1, height - 0.15)), -depth + 0.03, max(2, round(glazed)), False)


def glazing(wall, outline, glass=GLASS):
    """Panes in an opening of any shape, with upright bars every metre."""
    shape = shapely.Polygon(outline)
    x0, y0, x1, y1 = shape.bounds
    if not wall.detailed:
        wall.polygon("v_glass", shape, 0.03, glass)
        return
    wall.reveal(np.asarray(outline), 0.2, wall.colour)
    wall.polygon("v_glass", shape, -0.19, glass)
    wall.polygon("v_wood", shape.difference(shape.buffer(-FRAME, join_style="mitre")), -0.16, wall.woodwork)
    for x in np.linspace(x0, x1, max(2, round(x1 - x0)) + 1)[1:-1]:
        bar = shapely.box(x - FRAME / 2, y0, x + FRAME / 2, y1).intersection(shape)
        wall.polygon("v_wood", bar, -0.155, wall.woodwork, True)


def loggia(wall, u, v, width, height):
    """Dark recess with a glazed door at the back."""
    across, upwards, depth = (u, u + width), (v, v + height), 1.3
    if not wall.detailed:
        wall.face("v_plaster", across, upwards, 0.02, wall.colour * 0.16)
        return
    wall.reveal(rectangle(u, v, width, height), depth, wall.colour * 0.55)
    wall.face("v_plaster", across, upwards, -depth, wall.colour * 0.4)
    w = min(1.6, width * 0.6)
    joinery(wall, (u + (width - w) / 2, v + 0.05, w, min(2.05, height - 0.15)), -depth + 0.03, 2, False)
