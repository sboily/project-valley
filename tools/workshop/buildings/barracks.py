"""The barracks at the top of the Col du Granon: long and low, walls of dark rubble, roof of grey sheets, most of their
windows closed by a board or walled up. Seen on street photos.
"""

import numpy as np
import shapely
import shapely.ops

from workshop.buildings.houses import PitchedRoof, with_ridge_ends
from workshop.shapes.polygons import counterclockwise
from workshop.village.drawing.colours import linear
from workshop.village.drawing.mesh import MeshBuilder, Obstacle, Piece
from workshop.village.drawing.outlines import triangulate

RUBBLE = linear("7f7d7c")
WALLED_UP = linear("5d5c5d")
BOARD = linear("8f5d3b")
SHEETS = linear("979183")
IRON = linear("66645f")
BRICK = linear("6d5a4c")
OVERHANG = 0.45  # of the roof (m)
EDGE = 0.22  # height of the sheet that borders it (m)
BAY = 5.0  # from one window to the next (m)
WINDOW = 1.25, 0.95  # m
SILL = 1.35  # from the ground (m)
UNDER_EAVES = 0.25  # wall left over the windows (m)
BOARDED = 0.4  # share of the windows closed by a board
DOOR = 1.3, 2.1  # m


def raise_barracks(facets, building, draws):
    """Adds a building of the barracks to the facets of its tile; draws: random generator of its windows."""
    corners = np.array(building.outline.exterior.coords)[:-1]
    roof = PitchedRoof(building)
    mesh = MeshBuilder(None)
    line = with_ridge_ends(corners, roof)
    for a, b in zip(line, np.roll(line, -1, 0), strict=True):
        tops = roof.altitude([a, b])
        length = float(np.hypot(*(b - a)))
        heights = tops - building.foot
        uv = [(0, 0), (length, 0), (length, heights[1]), (0, heights[0])]
        mesh.quad("v_stone", [[*a, building.foot], [*b, building.foot], [*b, tops[1]], [*a, tops[0]]], uv, RUBBLE)
        mesh.obstacles.append(Obstacle(a, b, building.foot, float(tops.min())))
    for a, b in zip(corners, np.roll(corners, -1, 0), strict=True):
        _close_windows(mesh, building, roof, a, b, draws)
    _cover(mesh, building, roof)
    Piece(np.zeros(2), mesh.meshes(), mesh.obstacles, np.zeros(2)).lay_into(facets)


def _close_windows(mesh, building, roof, a, b, draws):
    """Windows and doors of a wall, all closed: the garrison left long ago."""
    length = float(np.hypot(*(b - a)))
    count = int(length // BAY)
    along = (b - a) / max(length, 1e-6)
    outwards = np.array([along[1], -along[0]])
    door = draws.integers(count) if count and abs(along @ roof.across) > 0.7 else -1  # in the gables
    for k in range(count):
        middle = a + along * length * (k + 0.5) / count
        ground = float(building.soil(*(middle + outwards * 0.3)[:, None])[0])
        width, height = DOOR if k == door else WINDOW
        bottom = ground - 0.1 if k == door else ground + SILL
        if bottom + height > roof.eaves - UNDER_EAVES:
            continue
        wood = k == door or draws.random() < BOARDED
        thickness = 0.05 if wood else 0.02
        material, colour = ("v_wood", BOARD) if wood else ("v_stone", WALLED_UP)
        mesh.block(
            material, middle + outwards * thickness, along, (width / 2, thickness), (bottom, bottom + height), colour
        )


def _cover(mesh, building, roof):
    """The two slopes, their borders and a chimney."""
    eaves = building.outline.buffer(OVERHANG, join_style="mitre", mitre_limit=2)
    stretch = float(np.hypot(1, roof.rise / roof.half_width))
    for side in shapely.ops.split(eaves, roof.ridge()).geoms:
        places = triangulate(side)
        uv = np.c_[(places - roof.centre) @ roof.along, np.abs(roof.offset(places)) * stretch]
        altitude = roof.altitude(places)
        mesh.triangles("v_metal", np.c_[places, altitude], uv, SHEETS)
        mesh.triangles("kerb", np.c_[places, altitude - 0.1][::-1], uv[::-1], IRON)
    edge = with_ridge_ends(np.array(counterclockwise(eaves).exterior.coords)[:-1], roof)
    for a, b in zip(edge, np.roll(edge, -1, 0), strict=True):
        (at_a, at_b), length = roof.altitude([a, b]), float(np.hypot(*(b - a)))
        uv = [(0, 0), (length, 0), (length, EDGE), (0, EDGE)]
        mesh.quad("kerb", [[*a, at_a - EDGE], [*b, at_b - EDGE], [*b, at_b], [*a, at_a]], uv, IRON)
    ridge = roof.eaves + roof.rise
    place = roof.centre + roof.along * roof.length * 0.12
    mesh.block("v_stone", place, roof.along, (0.45, 0.35), (ridge - 0.6, ridge + 0.7), BRICK)
    mesh.block("kerb", place, roof.along, (0.55, 0.45), (ridge + 0.85, ridge + 0.95), IRON, underside=True)
