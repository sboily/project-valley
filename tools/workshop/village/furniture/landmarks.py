"""What tells the drivers that they arrive in the valley, on both sides of Le Monêtier: the old red cabin, and the
electronic board whose text is written by the game.

Same arguments as all the objects of catalogue.py.
"""

import numpy as np
import shapely

from workshop.roundabouts.sculptures import CabinLook, cabin
from workshop.roundabouts.solids import write
from workshop.village.drawing.colours import CONCRETE, STONE, WHITE, linear
from workshop.village.furniture.spot import Box

FRAME = linear("232426")
PANEL = linear("121314")
POST = linear("b4b9bb")
CABINET = linear("a3a9a8")
# The electronic board: width and height of what the game lights up, and height of its bottom edge above the ground (m)
SCREEN = 3.1, 1.25
SCREEN_LEVEL = 2.35
SCREEN_AHEAD = 0.17  # of the middle of its posts (m)

LOOK = CabinLook(2.5, 1.75, 1.95, 0.14, linear("e6e5df"), ("Serre", "Chevalier", "Vallée"), (0.47, 0.8))
# A bird of prey that glides, half of it: (aside, upwards), as shares of its span. It is no one's emblem.
WING = ((0, 0.12), (0.10, 0.10), (0.30, 0.22), (0.50, 0.16), (0.40, 0.10), (0.44, 0.05), (0.33, 0.04), (0.35, -0.02))
TAIL = ((0.22, 0.0), (0.10, -0.06), (0.09, -0.22), (0, -0.18))
SKIER = (
    (0, 0),
    (0.42, -0.12),
    (0.43, -0.08),
    (0.24, 0.0),
    (0.27, 0.16),
    (0.20, 0.32),
    (0.10, 0.34),
    (0.12, 0.18),
    (0.08, 0.02),
)
RIDGE = (
    (0, 0.02),
    (0.12, 0.16),
    (0.18, 0.11),
    (0.30, 0.34),
    (0.38, 0.22),
    (0.46, 0.30),
    (0.58, 0.12),
    (0.7, 0.21),
    (1, 0.0),
)


def _bird(span):
    half = np.array(WING + TAIL)
    return shapely.Polygon(np.vstack([half, half[::-1] * [-1, 1]]) * span).buffer(0)


def old_cabin(spot, values, rng):
    """Cabin of the first cable car of the valley on its frame, above the board of the village."""
    mesh, z = spot.mesh, spot.base
    board = spot.panel(2.7)
    along, outward = board.along, board.outward
    mesh.block("v_plaster", spot.centre, along, (1.5, 0.42), (z - 0.5, z + 0.32), STONE * 1.2)
    for side in (1, -1):
        for d in (0.24, -0.24):
            foot = spot.centre + along * 1.2 * side + outward * d
            mesh.block("v_lacquer", foot, along, (0.05, 0.05), (z + 0.3, z + 1.52), FRAME)
        mesh.block("v_lacquer", spot.centre + along * 1.2 * side, outward, (0.9, 0.05), (z + 1.5, z + 1.6), FRAME)
    for d in (0.7, -0.7):
        mesh.block("v_lacquer", spot.centre + outward * d, along, (1.15, 0.05), (z + 1.58, z + 1.66), FRAME, 1.0, True)
    foot = np.r_[spot.centre, z + 1.68]
    cabin(mesh, foot, spot.heading, LOOK)
    mesh.block("v_lacquer", spot.centre, along, (0.75, 0.06), (z + 3.62, z + 3.72), FRAME, underside=True)
    mesh.rod([foot + [0, 0, 1.95], foot + [0, 0, 2.5]], 0.05, FRAME)
    for panel in (board, board.back(2.7)):
        panel.box("v_lacquer", (0, 2.7), (0.5, 1.42), (0.2, 0.3), PANEL, sides="flrtkb")
        ridge = shapely.LineString([(0.25 + 1.5 * u, 1.05 + 0.75 * v) for u, v in RIDGE]).buffer(0.012)
        panel.polygon("v_lacquer", ridge, 0.31, WHITE)
        for u, v, size in ((1.95, 1.08, 0.5), (2.28, 1.0, 0.42)):
            skier = shapely.Polygon([(u + size * a, v + size * b) for a, b in SKIER]).buffer(0)
            head = shapely.Point(u + size * 0.17, v + size * 0.42).buffer(size * 0.07)
            panel.polygon("v_lacquer", shapely.union_all([skier, head]), 0.31, WHITE)
        for text, height, u, v in (("Le Monêtier", 0.19, 0.95, 0.83), ("les Bains", 0.19, 1.6, 0.58)):
            write(mesh, "v_lacquer", text, height, _on(panel, u, v), WHITE)
        for u in (0.5, 2.2):  # on the two lower panels of the cabin
            bird = shapely.affinity.translate(_bird(0.46), u, 2.18)
            panel.polygon("v_lacquer", bird, LOOK.width / 2 + 0.012, WHITE)
    return [Box(1.5, 0.95, 3.0)]


def _on(panel, u, v):
    """For solids.write: a line of text whose foot is there on a panel, its middle at u."""
    return lambda points: panel.point(u + points[:, 0], v + points[:, 1], 0.31)


def message_board(spot, values, rng):
    """Wide black board on two posts, with its electric cabinet: the game writes on it (message_boards.gd)."""
    width, height = SCREEN
    board = spot.panel(width)
    z, low, high = spot.base, SCREEN_LEVEL, SCREEN_LEVEL + height
    edge = 0.12
    board.box("v_lacquer", (-edge, width + edge), (low - edge, high + edge), (-0.18, 0.16), PANEL, sides="flrtkb")
    for u in (width / 2 - 0.42, width / 2 + 0.3):
        board.box("v_lacquer", (u, u + 0.12), (-0.4, high), (-0.34, -0.18), POST, sides="flrkt")
    for v in (0.9, 1.7):
        board.box("v_lacquer", (width / 2 - 0.3, width / 2 + 0.3), (v, v + 0.07), (-0.3, -0.22), POST, sides="fktb")
    foot = spot.centre - board.outward * 0.26
    spot.mesh.block("v_plaster", foot, board.along, (0.75, 0.45), (z - 0.4, z + 0.12), CONCRETE * 1.2)
    beside = foot + board.along * 1.35
    spot.mesh.block("v_plaster", beside, board.along, (0.42, 0.3), (z - 0.4, z + 0.16), CONCRETE * 1.2)
    spot.mesh.block("v_lacquer", beside, board.along, (0.34, 0.2), (z + 0.16, z + 1.3), CABINET)
    spot.mesh.block("v_lacquer", beside, board.along, (0.37, 0.23), (z + 1.3, z + 1.35), CABINET * 0.8, underside=True)
    return [Box(0.75, 0.45, 3.0), Box(0.4, 0.3, 1.3, sideways=1.35)]
