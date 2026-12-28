"""Church of Notre-Dame-de-l'Assomption: buttresses, Romanesque portal, splayed windows, bell tower."""

import numpy as np
import shapely

from workshop.village.drawing.colours import DARK_WOOD, GLASS, LIGHT_STONE, WROUGHT_IRON, linear
from workshop.village.drawing.outlines import arch
from workshop.village.drawing.wall import Finish, Plinth, Wall

CHURCH = "BATIMENT0000000314504472"  # its number in BD TOPO
BELL_TOWER = np.array([976424.37, 6436951.0])  # centre
HALF_WIDTH = 3.0  # of the bell tower (m)
SMALL_SPIRE = np.array([976419.3, 6436945.6])
SHAFT = 29.0  # height of the bell tower under its spire (m)
SPIRE = 46.2  # height of its tip (m)
CLOCK = 15.8  # height of the centre of the clocks (m)
COURSES = 6  # rows of facets of the spire
TUFA = linear("bdb094")
HOLLOW = np.ones(3) * 0.012  # dark inside of the openings
CORNERS = ((-1, -1), (1, -1), (1, 1), (-1, 1))


# ---------------------------------------------------------------- parts of the facades
def buttress(wall, u, width, height):
    stone, shoulder = linear("c4b9a2"), height * 0.62
    foot = (u - 0.08, u + width + 0.08)
    wall.box("v_plaster", foot, (-1, shoulder), (0, 0.5), stone, sides="flr")
    slope = [
        (foot[0], shoulder, 0.5),
        (foot[1], shoulder, 0.5),
        (foot[1], shoulder + 0.3, 0.24),
        (foot[0], shoulder + 0.3, 0.24),
    ]
    wall.quad("v_plaster", slope, stone * 1.05)
    wall.box("v_plaster", (u, u + width), (shoulder, height), (0, 0.24), stone, sides="flrt")
    for y in np.arange(0.45, height * 0.6, 0.45):  # joints
        wall.box("v_plaster", (u - 0.1, u + width + 0.1), (y, y + 0.025), (0.3, 0.505), stone * 0.6, sides="f")


def _ring(wall, outline, near, far, colour):
    """Inside of an arch, between two depths, except at its foot."""
    for p, q in list(zip(outline, np.roll(outline, -1, 0), strict=True))[1:]:
        wall.quad("v_plaster", [(p[0], p[1], near), (q[0], q[1], near), (q[0], q[1], far), (p[0], p[1], far)], colour)


def _archivolts(wall, u, v, width, height, stone):
    """Four recessed arches; returns the outline, the width and the depth of the last one."""
    d = 0.28
    outline = arch(u - width / 2, v, width, height, width / 2, 17)
    for k in range(4):
        width, height, back = width - 0.3, height - 0.15, d - 0.22
        inner = arch(u - width / 2, v, width, height, width / 2, 17)
        _ring(wall, outline, d, back, stone * 0.92)
        band = shapely.Polygon(outline).difference(shapely.Polygon(inner))
        wall.polygon("v_plaster", band, back, stone * (0.82 if k % 2 else 1))
        outline, d = inner, back
    return outline, width, d


def portal(wall, u, v, height=6.1):
    """Romanesque portal: a stone frame, recessed arches on small columns, a painted tympanum and two doors."""
    stone, half = linear("cfc2a8"), 2.15
    width, inside = 2.9, 5.0
    opening = shapely.Polygon(arch(u - width / 2, v, width, inside, width / 2, 17))
    top = v + height
    wall.holes.append(opening)
    wall.polygon("v_plaster", shapely.box(u - half, v, u + half, top).difference(opening), 0.28, stone)
    wall.box("v_plaster", (u - half, u + half), (v, top), (0, 0.28), stone, sides="lrt")
    wall.box("v_plaster", (u - half - 0.12, u + half + 0.12), (top, top + 0.16), (0, 0.42), stone * 1.05)
    for k in range(10):  # modillions under the cornice
        x = u - half + 0.22 + k * (2 * half - 0.44) / 9
        wall.box("v_plaster", (x - 0.07, x + 0.07), (top - 0.55, top - 0.12), (0.28, 0.38), stone * 0.9, sides="flrb")
    outline, width, d = _archivolts(wall, u, v, width, inside, stone)
    _ring(wall, outline, d, d - 0.3, stone * 0.9)
    wall.polygon("v_plaster", shapely.Polygon(outline), d - 0.3, linear("ddd5c2"))
    doors, lintel = (u - width / 2, u + width / 2), v + 2.75
    wall.face("v_wood", doors, (v, lintel), d - 0.27, linear("7a4527"), True)
    wall.box("v_plaster", doors, (lintel, v + 3.05), (d - 0.3, d - 0.1), stone)
    wall.face("v_wood", (u - 0.03, u + 0.03), (v, lintel), d - 0.25, linear("3a2214"), True)
    for x in (-1.28, -1.05, 1.05, 1.28):  # columns, with their capital and their base
        column, wide = (u + x - 0.075, u + x + 0.075), (u + x - 0.13, u + x + 0.13)
        wall.box("v_plaster", column, (v + 0.35, v + 3.2), (-0.1, 0.12), stone * 1.06, True, "flr")
        wall.box("v_plaster", wide, (v + 3.2, v + 3.5), (-0.1, 0.18), stone)
        wall.box("v_plaster", wide, (v, v + 0.35), (-0.1, 0.18), stone)


def splayed_window(wall, u, v, width, height):
    """Church window, narrower inside than outside; u: its middle."""
    stone, depth = linear("c9bda4"), 0.65
    outside = arch(u - width / 2, v, width, height, width / 2, 13)
    w, h = width * 0.55, height - width * 0.45
    inside = arch(u - w / 2, v + width * 0.3, w, h - width * 0.1, w / 2, 13)
    wall.holes.append(shapely.Polygon(outside))
    wall.surround(outside, 0.35, 0.05, stone)
    for a, b, c, d in zip(outside, np.roll(outside, -1, 0), inside, np.roll(inside, -1, 0), strict=True):
        splay = [(a[0], a[1], 0), (b[0], b[1], 0), (d[0], d[1], -depth), (c[0], c[1], -depth)]
        wall.quad("v_plaster", splay, stone * 0.85)
    pane = shapely.Polygon(inside)
    wall.polygon("v_glass", pane, -depth - 0.02, GLASS)
    bars = [(u - 0.02, v, u + 0.02, v + height)]
    bars += [(u - width, y, u + width, y + 0.035) for y in np.arange(v + 0.9, v + height, 0.55)]
    for bar in bars:
        wall.polygon("light_pole", shapely.box(*bar).intersection(pane), -depth, WROUGHT_IRON)


# ---------------------------------------------------------------- bell tower
def bell_tower(mesh, ground, axis):
    """Shaft, two storeys of twin openings, octagonal spire with four pinnacles; axis: direction of the church."""
    along = np.array([np.cos(axis), np.sin(axis)])
    across = np.array([-along[1], along[0]])
    centre = BELL_TOWER
    foot = float(ground(np.array([centre[0]]), np.array([centre[1]]))[0])
    corners = [centre + along * a * HALF_WIDTH + across * b * HALF_WIDTH for a, b in CORNERS]
    for i in range(4):
        _side_of_the_shaft(Wall(mesh, corners[i], corners[(i + 1) % 4], foot, Finish(TUFA, DARK_WOOD)))
    top = SHAFT + foot
    mesh.quad("v_plaster", [[*k, top] for k in corners], [(0, 0), (6, 0), (6, 6), (0, 6)], TUFA)
    for k in corners:
        place = centre + (k - centre) * 0.84
        mesh.block("v_plaster", place, along, (0.5, 0.5), (top, top + 0.5), TUFA)
        mesh.block("v_plaster", place, along, (0.5, 0.5), (top + 0.5, top + 3.1), TUFA, 0.03)
    _spire(mesh, axis, top, foot + SPIRE)
    _small_spire(mesh, along, foot)
    tip = foot + SPIRE
    mesh.block("light_pole", centre, along, (0.04, 0.04), (tip - 0.3, tip + 1.6), WROUGHT_IRON)
    mesh.block("light_pole", centre, along, (0.35, 0.03), (tip + 0.9, tip + 0.98), WROUGHT_IRON)


def _side_of_the_shaft(wall):
    width = wall.length
    middle = width / 2
    for y, h in ((19.6, 2.8), (24.6, 2.9)):  # twin openings on a small column
        for u in (middle - 1.12, middle + 0.12):
            opening = arch(u, y, 1.0, h, 0.5, 11)
            wall.reveal(opening, 0.7, TUFA * 0.8, "v_plaster")
            wall.polygon("v_plaster", shapely.Polygon(opening), -0.7, HOLLOW)
        top = y + h
        wall.box("v_plaster", (middle - 0.11, middle + 0.11), (y, top - 0.55), (-0.3, -0.08), LIGHT_STONE, True, "flr")
        wall.box("v_plaster", (middle - 0.2, middle + 0.2), (top - 0.55, top - 0.35), (-0.4, 0), LIGHT_STONE)
    for y in (18.8, 23.8, SHAFT - 0.15):  # cornices
        wall.box("v_plaster", (-0.16, width + 0.16), (y, y + 0.26), (0, 0.17), TUFA * 1.05)
    for u in (0, width - 0.5):  # corner strips
        wall.box("v_plaster", (u, u + 0.5), (-1, SHAFT), (0, 0.03), TUFA * 1.12, sides="flr")
    _clock(wall, middle)
    wall.fill(shapely.box(0, -1, width, SHAFT), Plinth(0, TUFA))


def _clock(wall, u):
    a = np.linspace(0, 2 * np.pi, 25)[:-1]
    dial = shapely.Polygon(np.c_[u + np.cos(a) * 0.95, CLOCK + np.sin(a) * 0.95])
    wall.polygon("v_plaster", dial, 0.04, linear("d8cdb4"))
    for angle in np.arange(12) * np.pi / 6:
        x, y = u + np.sin(angle) * 0.78, CLOCK + np.cos(angle) * 0.78
        wall.face("light_pole", (x - 0.04, x + 0.04), (y - 0.1, y + 0.1), 0.055, WROUGHT_IRON)
    centre = np.array([u, CLOCK])
    for angle, length in ((0.9, 0.5), (4.1, 0.72)):  # hands, visible from both sides
        e = np.array([np.sin(angle), np.cos(angle)])
        w = np.array([e[1], -e[0]]) * 0.035
        tip = centre + e * length
        for hand in ((centre + w, centre - w, tip - w, tip + w), (tip + w, tip - w, centre - w, centre + w)):
            wall.quad("light_pole", [(*p, 0.06) for p in hand], WROUGHT_IRON)


def _spire(mesh, axis, bottom, tip):
    """Eight sides, with a dormer on every other one."""
    centre, r = BELL_TOWER, HALF_WIDTH
    a = axis + np.pi / 8 + np.arange(8) * np.pi / 4
    base = centre + np.c_[np.cos(a), np.sin(a)] * r
    for i in range(8):
        j = (i + 1) % 8
        w = np.hypot(*(base[j] - base[i]))
        for course in range(COURSES):
            k0, k1 = course / COURSES, (course + 1) / COURSES
            corners = [
                np.r_[centre + (base[x] - centre) * (1 - k), bottom + (tip - bottom) * k]
                for x, k in ((i, k0), (j, k0), (j, k1), (i, k1))
            ]
            uv = [
                (-w / 2 * (1 - k0), 17 * k0),
                (w / 2 * (1 - k0), 17 * k0),
                (w / 2 * (1 - k1), 17 * k1),
                (-w / 2 * (1 - k1), 17 * k1),
            ]
            mesh.quad("v_plaster", corners, uv, TUFA * 1.03)
        if i % 2 == 0:
            middle = (base[i] + base[j]) / 2 - centre
            outward = middle / np.hypot(*middle)
            along = np.array([-outward[1], outward[0]])
            start, end = (centre + outward * (r * 0.80) + along * k for k in (-0.5, 0.5))
            dormer = Wall(mesh, start, end, bottom + 1.0, Finish(TUFA, DARK_WOOD))
            dormer.box("v_plaster", (0.1, 0.9), (0, 1.6), (-0.6, 0.12), TUFA, sides="flrt")
            opening = shapely.Polygon(arch(0.27, 0.25, 0.46, 1.1, 0.23))
            dormer.polygon("v_plaster", opening, 0.13, HOLLOW)


def _small_spire(mesh, along, foot):
    """Bell gable on the roof of the nave."""
    centre = SMALL_SPIRE
    mesh.block("v_plaster", centre, along, (0.8, 0.35), (foot + 10, foot + 17.2), TUFA)
    for side in (-1, 1):
        pillar = centre + along * 0.6 * side
        mesh.block("v_plaster", pillar, along, (0.2, 0.35), (foot + 17.2, foot + 18.4), TUFA)
    mesh.block("v_plaster", centre, along, (0.85, 0.4), (foot + 18.4, foot + 18.7), TUFA, underside=True)
    mesh.block("v_plaster", centre, along, (0.85, 0.4), (foot + 18.7, foot + 19.5), TUFA, 0.05)
    mesh.block("light_pole", centre, along, (0.2, 0.2), (foot + 17.7, foot + 18.3), WROUGHT_IRON, 0.5, True)
