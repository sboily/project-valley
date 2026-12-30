"""Bell towers of the churches between Le Monêtier and Briançon, measured on the laser survey: a square shaft with twin
openings, then a stone spire between four pinnacles."""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import DARK_WOOD, LIGHT_STONE, WROUGHT_IRON, linear
from workshop.village.drawing.outlines import arch
from workshop.village.drawing.wall import Finish, Plinth, Wall
from workshop.village.houses.church import CORNERS, HOLLOW

STONE = linear("bcae92")
SIDES = 8  # of the spire


class Steeple(NamedTuple):
    centre: tuple  # Lambert-93
    width: float  # of the shaft (m)
    shaft: float  # its height above the ground
    tip: float  # height of the top of the spire


STEEPLES = {  # last ten digits of the number of BD TOPO
    "0314505973": Steeple((978386.0, 6435818.2), 5.0, 25.5, 31.0),  # Le Freyssinet
    "0314506001": Steeple((978964.0, 6435769.8), 4.9, 19.5, 26.8),  # Les Guibertes
    "0314505079": Steeple((980220.4, 6433466.5), 3.8, 17.5, 25.0),  # Villeneuve
    "0314506831": Steeple((981637.7, 6433705.3), 4.6, 19.5, 29.6),  # La Salle
    "0315088879": Steeple((983104.8, 6432334.6), 5.0, 20.5, 33.4),  # Chantemerle
    "0315091946": Steeple((984622.9, 6431680.5), 6.1, 27.0, 42.4),  # Saint-Chaffrey
}


def steeples_over(footprint):
    """Those that stand on a building or against it."""
    return [
        steeple for steeple in STEEPLES.values() if footprint.distance(shapely.Point(steeple.centre)) < steeple.width
    ]


def steeple_of(house):
    """None for nearly all of them."""
    return STEEPLES.get(house.key[-10:])


def draw_steeple(mesh, steeple, ground, axis):
    """axis: direction of the church (radians)."""
    along = np.array([np.cos(axis), np.sin(axis)])
    across = np.array([-along[1], along[0]])
    centre, half = np.array(steeple.centre), steeple.width / 2
    foot = float(ground(*centre[:, None])[0])
    corners = [centre + along * a * half + across * b * half for a, b in CORNERS]
    for i in range(4):
        _side(Wall(mesh, corners[i], corners[(i + 1) % 4], foot, Finish(STONE, DARK_WOOD)), steeple.shaft)
    top, tip = foot + steeple.shaft, foot + steeple.tip
    mesh.quad("v_plaster", [[*k, top] for k in corners], [(0, 0), (6, 0), (6, 6), (0, 6)], STONE)
    for k in corners:
        place, size = centre + (k - centre) * 0.84, half * 0.16
        mesh.block("v_plaster", place, along, (size, size), (top, top + half * 0.9), STONE, 0.04)
    _spire(mesh, centre, half * 0.97, (axis, top, tip))
    mesh.block("light_pole", centre, along, (0.035, 0.035), (tip - 0.3, tip + 1.3), WROUGHT_IRON)
    mesh.block("light_pole", centre, along, (0.28, 0.03), (tip + 0.75, tip + 0.82), WROUGHT_IRON)


def _side(wall, height):
    """Twin openings under the cornice, a single one below, strips at the corners."""
    width, middle = wall.length, wall.length / 2
    opening = min(0.95, width * 0.2)
    for u in (middle - opening - 0.12, middle + 0.12):
        _hollow(wall, arch(u, height - 3.6, opening, 2.4, opening / 2, 9))
    wall.box(
        "v_plaster", (middle - 0.1, middle + 0.1), (height - 3.6, height - 1.7), (-0.3, -0.08), LIGHT_STONE, True, "flr"
    )
    _hollow(wall, arch(middle - opening / 2, height - 8.2, opening, 2.0, opening / 2, 9))
    for v in (height - 4.3, height - 0.2):
        wall.box("v_plaster", (-0.14, width + 0.14), (v, v + 0.24), (0, 0.15), STONE * 1.06)
    for u in (0, width - 0.45):
        wall.box("v_plaster", (u, u + 0.45), (-1, height), (0, 0.03), STONE * 1.12, sides="flr")
    wall.fill(shapely.box(0, -1.5, width, height), Plinth(0, STONE))


def _hollow(wall, outline):
    wall.reveal(outline, 0.6, STONE * 0.8, "v_plaster")
    wall.polygon("v_plaster", shapely.Polygon(outline), -0.6, HOLLOW)


def _spire(mesh, centre, radius, levels):
    """levels: direction of the church, then the altitudes of the foot and of the tip."""
    axis, bottom, tip = levels
    a = axis + np.pi / SIDES + np.arange(SIDES) * 2 * np.pi / SIDES
    base = centre + np.c_[np.cos(a), np.sin(a)] * radius
    slope = float(np.hypot(radius, tip - bottom))
    for one, other in zip(base, np.roll(base, -1, 0), strict=True):
        w = float(np.hypot(*(other - one)))
        facet = np.array([[*one, bottom], [*other, bottom], [*centre, tip]])
        mesh.triangles("v_plaster", facet, np.array([(0, 0), (w, 0), (w / 2, slope)]), STONE * 1.03)
