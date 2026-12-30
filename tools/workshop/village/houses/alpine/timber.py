"""Wooden parts of the buildings of the valley: rafters, purlins, trusses, posts, and the balconies with their railings.

u, v, d: along the wall, up, and out of it (m), like everywhere in workshop/village/drawing.
"""

import numpy as np

from workshop.village.houses import projections

RAIL_HEIGHT = 1.0  # of a balcony (m)
SLAB = 0.18  # thickness of its floor (m)
RAFTERS_EVERY = 0.95  # m
POST = 0.16  # thickness (m)
MOST_PURLINS = 7
NARROWEST_TRUSS, WIDEST_TRUSS = 1.8, 5.5  # half its width (m)
CROOKED = 0.2  # m
GENTLEST, STEEPEST = 0.1, 1.6  # slopes of the roofs that have rafters
SAME_ROOF = 0.25  # m


def beam(wall, start, end, width, height, colour):
    """Timber between two places (u, v, d), without its ends."""
    a, b = np.asarray(start, float), np.asarray(end, float)
    axis = (b - a) / np.linalg.norm(b - a)
    side = np.cross(axis, (0, 1, 0) if abs(axis[1]) < 0.9 else (0, 0, 1))
    side /= np.linalg.norm(side)
    above = np.cross(side, axis)
    length = float(np.linalg.norm(b - a))
    corners = [side * width / 2 * s + above * height / 2 * t for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    uv = [(0, 0), (length, 0), (length, 0.2), (0, 0.2)]
    for one, other in zip(corners, [*corners[1:], corners[0]], strict=True):
        face = [a + one, b + one, b + other, a + other]
        if np.dot(np.cross(face[1] - face[0], face[3] - face[0]), one + other) < 0:
            face = [face[1], face[0], face[3], face[2]]
        wall.quad("v_wood", face, colour, uv)


# ---------------------------------------------------------------- under the roof
def rafters(wall, profile, overhang, wood, roof_at):
    """Under the eaves of a level wall. roof_at: see front.Place."""
    v = float(np.median(profile.heights)) - 0.07
    out = overhang - 0.12
    for u in np.arange(0.3, wall.length - 0.1, RAFTERS_EVERY):
        edge = roof_at(u, out)
        if edge is None or not GENTLEST * out < v + 0.07 - edge < STEEPEST * out:
            continue
        fall = (v + 0.07 - edge) / out
        a, b = u - 0.045, u + 0.045
        near, far = (v, 0.0), (v - fall * out, out)
        low, high = -0.08, 0.075
        for x, order in ((a, 1), (b, -1)):
            face = [(x, near[0] + low, 0), (x, far[0] + low, out), (x, far[0] + high, out), (x, near[0] + high, 0)]
            wall.quad("v_wood", face[::order], wood)
        wall.quad(
            "v_wood",
            [(a, near[0] + low, 0), (b, near[0] + low, 0), (b, far[0] + low, out), (a, far[0] + low, out)],
            wood,
        )
        wall.face("v_wood", (a, b), (far[0] + low, far[0] + high), out, wood)


def purlins(wall, profile, overhang, wood, roof_at):
    """Ends of the timbers that carry the roof, out of a gable: under its top, its feet, and halfway."""
    heights, places = profile.heights, profile.places
    top = float(places[int(np.argmax(heights))])
    wanted = [0.14, top, wall.length - 0.14]
    for a, b in ((0.14, top), (top, wall.length - 0.14)):
        count = int(abs(b - a) // 3.2)
        wanted += list(np.linspace(a, b, count + 2)[1:-1])
    for u in sorted(set(np.round(wanted, 2)))[:MOST_PURLINS]:
        if not 0.1 <= u <= wall.length - 0.1:
            continue
        v = min(profile.height(u - 0.09), profile.height(u + 0.09)) + 0.01
        edge = roof_at(u, overhang - 0.15)
        if edge is None or abs(edge - v) > SAME_ROOF:
            continue
        wall.box("v_wood", (u - 0.09, u + 0.09), (v - 0.24, v), (0, overhang - 0.1), wood, False, "flrb")


def _is_straight(profile, peak, half):
    """Whether both slopes go down in a straight line from the peak to that distance."""
    share = np.linspace(0, 1, 6)
    slopes = [[profile.height(peak + side * half * k) for k in share] for side in (-1, 1)]
    return all(np.ptp(np.array(slope) - (slope[0] + share * (slope[-1] - slope[0]))) < CROOKED for slope in slopes)


def truss(wall, profile, overhang, wood, roof_at):
    """Exposed timbers in front of a gable: rafters, tie beam, king post and braces; False when it is too flat."""
    peak = float(profile.places[int(np.argmax(profile.heights))])
    top = profile.height(peak) - 0.12
    half = min(peak, wall.length - peak, WIDEST_TRUSS)
    while half > NARROWEST_TRUSS and not _is_straight(profile, peak, half):
        half -= 0.4
    edges = [roof_at(peak + side * half * 0.5, overhang - 0.15) for side in (-1, 1)]
    if half < NARROWEST_TRUSS or None in edges:
        return False
    feet = [(u, profile.height(u) - 0.12) for u in (peak - half, peak + half)]
    rise = top - max(v for _, v in feet)
    if rise < 0.9:
        return False
    d = overhang - 0.24
    for u, v in feet:
        beam(wall, (u, v, d), (peak, top, d), 0.16, 0.22, wood)
    share = 0.5  # of the height, for the tie beam
    ends = [(peak + (u - peak) * share, top + (v - top) * share) for u, v in feet]
    level = min(v for _, v in ends) - 0.02
    beam(wall, (ends[0][0], level, d), (ends[1][0], level, d), 0.15, 0.2, wood)
    beam(wall, (peak, level - 0.35, d), (peak, top, d), 0.17, 0.17, wood)
    for u, _ in ends:
        x = peak + (u - peak) * 0.62
        beam(wall, (peak, level, d), (x, top + (level - top) * 0.62 - 0.1, d), 0.11, 0.13, wood)
    return True


# ---------------------------------------------------------------- balconies
def _planks(wall, across, v, d, wood):
    for low, high in ((0.1, 0.32), (0.4, 0.62), (0.7, 0.92)):
        wall.box("v_wood", across, (v + low, v + high), (d - 0.05, d), wood, False, "fktb")


def _panel(wall, across, v, d, wood):
    wall.box("v_wood", across, (v - 0.12, v + 0.95), (d - 0.05, d), wood, True, "fktb")


def _slits(wall, across, v, d, wood):
    """Boards from one end to the other, with groups of narrow openings."""
    _panel(wall, across, v, d, wood)
    u0, u1 = across
    for middle in np.arange(u0 + 0.8, u1 - 0.5, 1.5):
        for x in middle + np.arange(-2, 3) * 0.13:
            for depth, back in ((d + 0.004, False), (d - 0.054, True)):
                sides = (x + 0.022, x - 0.022) if back else (x - 0.022, x + 0.022)
                wall.face("v_wood", sides, (v + 0.28, v + 0.78), depth, wood * 0.12, True)


def _masonry(wall, across, v, d, wood):
    wall.box("v_plaster", across, (v - 0.2, v + 0.72), (d - 0.12, d), wall.colour, sides="fktb")
    wall.box("v_wood", across, (v + 0.82, v + 0.98), (d - 0.1, d - 0.02), wood, False, "fktb")


def _diagonal(wall, across, v, d, wood):
    u0, u1 = across
    for rail in ((v + 0.06, v + 0.14), (v + 0.9, v + 0.99)):
        wall.box("v_wood", across, rail, (d - 0.06, d), wood, False, "fktb")
    lean, wide = 0.5, 0.13
    for u in np.arange(u0 + 0.02, u1 - lean - wide, 0.3):
        front = [(u, v + 0.14, d - 0.02), (u + wide, v + 0.14, d - 0.02)]
        front += [(u + wide + lean, v + 0.9, d - 0.02), (u + lean, v + 0.9, d - 0.02)]
        wall.quad("v_wood", front, wood)
        wall.quad("v_wood", [front[1], front[0], front[3], front[2]], wood * 0.8)


STYLES = {"planks": _planks, "panel": _panel, "slits": _slits, "masonry": _masonry, "diagonal": _diagonal}


def front_railing(wall, across, v, d, style, wood):
    """Without its ends: between two walls."""
    if wall.detailed:
        STYLES[style](wall, across, v, d, wood)
    else:
        wall.face("v_wood", across, (v, v + 0.95), d, wood)


def parapet(wall, across, v, d, style, wood):
    """Railing in front of a balcony and at both its ends."""
    if style == "bars" and wall.detailed:
        projections.railing(wall, across, v, d, wood)
        return
    solid = style == "masonry"
    if not wall.detailed:
        material, colour = ("v_plaster", wall.colour) if solid else ("v_wood", wood)
        wall.box(material, across, (v, v + 0.95), (d - 0.05, d), colour, sides="fk")
        return
    STYLES[style](wall, across, v, d, wood)
    u0, u1 = across
    for x in (u0, u1):
        inside = (x, x + 0.05) if x == u0 else (x - 0.05, x)
        if solid:
            wall.box("v_plaster", inside, (v - 0.2, v + 0.72), (0, d - 0.12), wall.colour, sides="lrt")
        else:
            for low, high in ((0.1, 0.45), (0.55, 0.95)):
                wall.box("v_wood", inside, (v + low, v + high), (0, d - 0.05), wood, False, "lrtb")
    if not solid:
        for x in np.linspace(u0 + 0.05, u1 - 0.05, max(2, round((u1 - u0) / 2.2) + 1)):
            wall.box(
                "v_wood", (x - 0.05, x + 0.05), (v, v + RAIL_HEIGHT), (d - 0.13, d - 0.05), wood * 0.85, True, "flrkt"
            )


def balcony(wall, across, v, d, scheme, wooden=True):
    """Floor and railing; wooden: on beams, otherwise a slab of concrete."""
    u0, u1 = across
    material, colour = ("v_wood", scheme.wood * 0.85) if wooden else ("v_plaster", scheme.inner * 0.9)
    wall.box(material, across, (v - SLAB, v), (0, d), colour)
    if wooden and wall.detailed:
        for x in np.linspace(u0 + 0.15, u1 - 0.15, max(2, round((u1 - u0) / 1.6) + 1)):
            wall.box(
                "v_wood",
                (x - 0.06, x + 0.06),
                (v - SLAB - 0.17, v - SLAB),
                (0, d - 0.06),
                scheme.wood * 0.7,
                sides="flrb",
            )
    parapet(wall, across, v, d, scheme.railing, scheme.wood)


def posts(wall, places, levels, d, wood):
    """Posts of balconies one above the other; levels: (bottom, top)."""
    if not wall.detailed:
        return
    for u in places:
        wall.box("v_wood", (u - POST / 2, u + POST / 2), levels, (d - POST, d + 0.01), wood * 0.9, True, "flrk")


def posts_to_roof(wall, places, v, d, wood, roof_at):
    """Posts from the floor v of the highest balcony to the roof above it."""
    for u in places:
        top = roof_at(u, d - POST)
        if top is not None and v + 1.5 < top < v + 4.5:
            posts(wall, [u], (v, top), d, wood)
