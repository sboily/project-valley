"""Bus shelters of the valley, each kind as it is beside the road: under an A-shaped roof, in open timber, as a wooden
hut, in glass and steel. The place given is the middle of their front, which looks at the road.

Same arguments as all the objects of catalogue.py. Values of the tables: see each function.
"""

import numpy as np
import shapely

from workshop.village.drawing.colours import CONCRETE, GLASS, STONE, linear
from workshop.village.drawing.panel import Panel
from workshop.village.furniture.spot import Box
from workshop.village.furniture.street import flower_box

SHINGLE = linear("6f665a")
POST = 0.16  # thickness of the timbers (m)
FOOTING = 1.3  # how far the slab goes down, where the ground falls away behind (m)


class _Frame:
    """Places inside a shelter: u to the right, v up, d towards the road, from the middle of its front."""

    def __init__(self, spot, width, depth):
        self.spot, self.mesh, self.width, self.depth = spot, spot.mesh, width, depth
        self.front = spot.panel(width)
        middle = spot.centre - self.front.outward * depth / 2
        half, levels = (width / 2 + 0.1, depth / 2 + 0.1), (spot.base - FOOTING, spot.base + 0.03)
        self.mesh.block("v_plaster", middle, self.front.along, half, levels, CONCRETE)

    def panel(self, behind=0.0):
        """Plane of the front, moved back."""
        start = self.front.start - self.front.outward * behind
        return Panel(self.mesh, start, start + self.front.along * self.width, self.spot.base)

    def side(self, right):
        """Plane of the right or left side, seen from outside; u goes from 0 to the depth."""
        back = self.front.start - self.front.outward * self.depth
        if right:
            start = self.front.start + self.front.along * self.width
            return Panel(self.mesh, start, start - self.front.outward * self.depth, self.spot.base)
        return Panel(self.mesh, back, self.front.start, self.spot.base)

    def roof(self, corners, material, colour, thickness=0.09, under=None):
        """Slope given by four (u, v, d), counterclockwise seen from above, with its edges and its underside."""
        top = self.front.point(*np.transpose(np.asarray(corners, float)))
        low = top - [0, 0, thickness]
        length, height = np.linalg.norm(top[1] - top[0]), np.linalg.norm(top[2] - top[1])
        uv = np.array([(0, 0), (length, 0), (length, height), (0, height)])
        self.mesh.quad(material, top, uv, colour)
        self.mesh.quad("v_wood", low[::-1], uv[::-1], colour * 0.8 if under is None else under)
        for i in range(4):
            j = (i + 1) % 4
            edge = np.linalg.norm(top[j] - top[i])
            band = [(0, 0), (edge, 0), (edge, thickness), (0, thickness)]
            self.mesh.quad("v_wood", [low[i], low[j], top[j], top[i]], band, colour * 0.75)

    def bench(self, wood, behind, height=0.45):
        back = self.panel(behind)
        back.box("v_wood", (0.3, self.width - 0.3), (height, height + 0.06), (0.06, 0.46), wood * 1.15, sides="ftb")
        for u in (0.45, self.width - 0.53):
            back.box("v_wood", (u, u + 0.08), (0, height), (0.1, 0.4), wood * 0.8, True, "flr")

    def poster(self, u, behind, width=0.62):
        """Frame with its timetables, on the back wall."""
        wall = self.panel(behind)
        wall.box("v_wood", (u - 0.05, u + width + 0.05), (1.12, 1.98), (0.0, 0.05), linear("4a3a2c"), sides="flrtb")
        wall.face("v_plaster", (u, u + width), (1.17, 1.93), 0.055, linear("e8e6de"))
        for k in range(5):
            wall.face(
                "v_plaster", (u + 0.05, u + width - 0.05), (1.24 + k * 0.12, 1.29 + k * 0.12), 0.06, linear("8f9aa6")
            )


def _colour(values, usual):
    return linear(next((value for value in values if isinstance(value, str) and len(value) == 6), usual))


def a_frame_shelter(spot, values, rng):
    """Steep roof whose two sides come down close to the ground, on slanting timbers; the gable faces the road.
    Text: colour of the wood."""
    width, depth, top, low = 3.7, 2.3, 3.55, 0.62
    wood, frame = _colour(values, "6a4128"), _Frame(spot, width, depth)
    middle = width / 2
    for right in (1, -1):

        def at(across, right=right):
            return middle + across * right

        eave, ridge = at(middle + 0.12), at(0.0)
        corners = [(eave, low, 0.45), (eave, low, -depth - 0.25), (ridge, top, -depth - 0.25), (ridge, top, 0.45)]
        frame.roof(corners if right > 0 else corners[::-1], "v_shingle", SHINGLE, under=wood)
        for behind in (0.05, depth - 0.05):  # the slanting timbers go on down to the ground
            board = frame.panel(behind)
            slope = (top - low) / (middle + 0.12)
            foot, head = middle + 0.12 + low / slope, 0.12
            outline = shapely.Polygon(
                [(at(foot), 0), (at(foot - 0.2), 0), (at(head - 0.12), top - 0.32), (at(head - 0.12), top - 0.1)]
            )
            for panel, d in ((board, 0.07), (board, -0.07)):
                panel.polygon("v_wood", outline, d, wood * 0.9, True)
            back = board.back(width)
            back.polygon("v_wood", shapely.affinity.scale(outline, -1, 1, origin=(middle, 0)), 0.07, wood * 0.9, True)
    wall = frame.panel(depth - 0.1)
    gable = shapely.Polygon([(0.35, 0.1), (width - 0.35, 0.1), (width - 0.12, 0.5), (middle, top - 0.2), (0.12, 0.5)])
    wall.polygon("v_wood", gable, 0, wood * 1.25, True)
    wall.back(width).polygon("v_wood", gable, 0, wood * 1.1, True)
    frame.panel(0.3).box("v_wood", (1.12, width - 1.12), (2.2, 2.36), (-0.07, 0.07), wood, sides="fktb")
    frame.bench(wood, depth - 0.1)
    frame.poster(0.75, depth - 0.1)
    return [Box(width / 2, depth / 2, 2.6, forward=-depth / 2)]


def timber_shelter(spot, values, rng):
    """Open frame of timbers under a roof whose ridge follows the road, half-closed at the back. Text: colour of the
    wood; number: 1 for glass between the timbers."""
    width, depth, eave, top = 4.0, 2.2, 2.35, 3.35
    wood, frame = _colour(values, "7a4a2a"), _Frame(spot, width, depth)
    glazed = 1 in values
    for behind in (0.0, depth):
        board = frame.panel(behind)
        for u in (0, width / 2 - POST / 2, width - POST) if behind else (0, width - POST):
            board.box("v_wood", (u, u + POST), (0, eave), (-POST / 2, POST / 2), wood, True, "flrk")
        board.box("v_wood", (-0.1, width + 0.1), (eave - 0.24, eave - 0.07), (-POST / 2, POST / 2), wood, sides="flrkb")
        for u, way in ((POST, 1), (width - POST, -1)):  # braces
            outline = shapely.Polygon(
                [(u, 1.75), (u, 1.6), (u + 0.72 * way, eave - 0.24), (u + 0.58 * way, eave - 0.24)]
            )
            board.polygon("v_wood", outline, 0.05, wood * 0.9)
            board.back(width).polygon(
                "v_wood", shapely.affinity.scale(outline, -1, 1, origin=(width / 2, 0)), 0.05, wood
            )
    for right in (0, 1):
        side = frame.side(right)
        side.box("v_wood", (POST, depth - POST), (0.1, 0.95), (-0.03, 0.03), wood * 1.2, sides="fkt")
        side.box("v_wood", (0, depth), (eave - 0.24, eave - 0.07), (-POST / 2, POST / 2), wood, sides="fkb")
        gable = shapely.Polygon([(-0.02, eave), (depth + 0.02, eave), (depth / 2, top - 0.1)])
        side.polygon("v_wood", gable, 0.02, wood * 1.15, True)
        side.back(depth).polygon("v_wood", gable, 0.02, wood, True)
        if glazed:
            side.face("v_glass", (POST, depth - POST), (0.95, eave - 0.05), 0.0, GLASS)
    wall = frame.panel(depth)
    wall.box("v_wood", (POST, width - POST), (0.1, 1.0 if glazed else 2.0), (-0.03, 0.03), wood * 1.2, sides="fkt")
    if glazed:
        for u in (POST, width / 2 + POST / 2):
            for pane in (wall, wall.back(width)):
                pane.face("v_glass", (u, u + width / 2 - 1.5 * POST), (1.0, eave - 0.05), 0.0, GLASS)
    _ridge_roof(frame, eave + 0.1, top, wood)
    frame.bench(wood, depth)
    frame.poster(0.4, depth - 0.03)
    return [Box(width / 2, depth / 2, 2.4, forward=-depth / 2)]


def _ridge_roof(frame, eave, top, wood, over=(0.35, 0.4)):
    """Two slopes, the ridge along the road; over: overhang on the sides, then at the front and at the back."""
    beside, before = over
    middle, half = -frame.depth / 2, frame.depth / 2 + before
    drop = (top - eave) / (frame.depth / 2) * before
    left, right = -beside, frame.width + beside
    front = [
        (left, eave - drop, middle + half),
        (right, eave - drop, middle + half),
        (right, top, middle),
        (left, top, middle),
    ]
    back = [
        (right, eave - drop, middle - half),
        (left, eave - drop, middle - half),
        (left, top, middle),
        (right, top, middle),
    ]
    for slope in (front, back):
        frame.roof(slope, "v_shingle", SHINGLE, under=wood)


def _hipped_roof(frame, eave, top, wood):
    over = 0.35
    d0, d1, middle = over, -frame.depth - over, -frame.depth / 2
    left, right = -over, frame.width + over
    a, b = left + 1.25, right - 1.25
    for slope in (
        [(left, eave, d0), (right, eave, d0), (b, top, middle), (a, top, middle)],
        [(right, eave, d1), (left, eave, d1), (a, top, middle), (b, top, middle)],
        [(right, eave, d0), (right, eave, d1), (b, top, middle), (b, top, middle)],
        [(left, eave, d1), (left, eave, d0), (a, top, middle), (a, top, middle)],
    ):
        frame.roof(slope, "v_shingle", SHINGLE, 0.06, under=wood)


def _shed_roof(frame, eave, top, wood):
    over = 0.35
    slope = [
        (-over, top, over),
        (frame.width + over, top, over),
        (frame.width + over, eave - 0.1, -frame.depth - over),
        (-over, eave - 0.1, -frame.depth - over),
    ]
    frame.roof(slope, "v_metal", linear("8f9290"), under=wood)


def hut_shelter(spot, values, rng):
    """Closed on three sides. Texts: shape of the roof (gable, hip or shed), colour of the walls, "plaster" for walls
    that are not made of wood; number: its width (m)."""
    texts = [value for value in values if isinstance(value, str)]
    width = next((value for value in values if not isinstance(value, str)), 3.6)
    depth, eave = 2.0, 2.2
    plaster = "plaster" in texts
    colour = _colour(values, "8a5a34")
    wood = linear("6a4a30") if plaster else colour
    material = "v_plaster" if plaster else "v_wood"
    frame = _Frame(spot, width, depth)
    top = {"gable": 3.05, "hip": 3.05, "shed": 2.55}[next((t for t in texts if t in ("gable", "hip", "shed")), "gable")]
    shed = "shed" in texts
    walls = eave if "hip" in texts else eave - 0.1  # their top, under the roof
    for right in (0, 1):
        side = frame.side(right)
        front_u = 0 if right else depth
        outline = [(0, 0), (depth, 0), (depth, walls), (0, walls)]
        if shed:
            outline = [(0, 0), (depth, 0), *((u, top - 0.1 if u == front_u else eave - 0.15) for u in (depth, 0))]
        elif "hip" not in texts:
            outline.insert(3, (depth / 2, top - 0.12))
        wall = shapely.Polygon(outline)
        if not plaster:  # a small window in the upper half
            wall = wall.difference(shapely.box(0.65, 1.15, depth - 0.65, 1.75))
        for face, shade in ((side, 1.0), (side.back(depth), 0.85)):
            mirrored = wall if face is side else shapely.affinity.scale(wall, -1, 1, origin=(depth / 2, 0))
            face.polygon(material, mirrored, 0.04, colour * shade, True)
        side.box("v_wood", (front_u - 0.07, front_u + 0.07), (0, walls), (-0.09, 0.09), wood * 0.85, True, "flrk")
    wall = frame.panel(depth)
    wall.box(material, (0, width), (0, walls - 0.05 * shed), (-0.04, 0.04), colour, True, "flrk")
    if plaster:
        frame.panel(depth / 2).box(
            "v_plaster", (0, width), (-0.3, 0.06), (-depth / 2, depth / 2), CONCRETE, sides="flrt"
        )
    front = frame.panel(0.0)
    front.box("v_wood", (0, width), (eave - 0.32, eave - 0.16), (-0.07, 0.07), wood * 0.85, sides="fkb")
    if shed:
        _shed_roof(frame, eave, top, wood)
    elif "hip" in texts:
        _hipped_roof(frame, eave - 0.05, top, wood)
    else:
        _ridge_roof(frame, eave, top, wood)
    frame.bench(wood, depth)
    frame.poster(0.45, depth - 0.04)
    if width > 3.2:
        frame.poster(width - 1.15, depth - 0.04)
    return [Box(width / 2, depth / 2, 2.4, forward=-depth / 2)]


def glass_shelter(spot, values, rng):
    """Steel posts, large panes and a rounded roof, as in the towns."""
    width, depth, eave = 4.2, 1.5, 2.3
    frame, steel = _Frame(spot, width, depth), linear("4c5256")
    wall = frame.panel(depth)
    for u in (0, width / 3, 2 * width / 3, width - 0.07):
        wall.box("v_lacquer", (u, u + 0.07), (0, eave), (-0.035, 0.035), steel, sides="flrk")
    for low, high in ((0.12, 0.18), (eave - 0.06, eave)):
        wall.box("v_lacquer", (0, width), (low, high), (-0.035, 0.035), steel, sides="fktb")
    for pane in (wall, wall.back(width)):
        pane.face("v_glass", (0.07, width - 0.07), (0.2, eave - 0.06), 0.0, GLASS)
    for right in (0, 1):
        side = frame.side(right)
        front_u = 0 if right else depth - 0.07
        side.box("v_lacquer", (front_u, front_u + 0.07), (0, eave), (-0.035, 0.035), steel, sides="flrk")
        for pane in (side, side.back(depth)):
            pane.face("v_glass", (0.07, depth - 0.07), (0.2, eave - 0.1), 0.0, GLASS)
        side.box("v_lacquer", (0, depth), (eave - 0.08, eave), (-0.035, 0.035), steel, sides="fktb")
    share = np.linspace(0, 1, 7)
    d = 0.4 - share * (depth + 0.55)
    v = eave + 0.02 + 0.3 * np.sin(np.pi * (0.12 + 0.88 * share))
    for k in range(6):
        slope = [
            (-0.15, v[k], d[k]),
            (width + 0.15, v[k], d[k]),
            (width + 0.15, v[k + 1], d[k + 1]),
            (-0.15, v[k + 1], d[k + 1]),
        ]
        frame.mesh.quad("v_lacquer", frame.front.point(*np.transpose(slope)), np.zeros((4, 2)), linear("8b9498"))
        low = [(u, h - 0.05, w) for u, h, w in slope[::-1]]
        frame.mesh.quad("v_lacquer", frame.front.point(*np.transpose(low)), np.zeros((4, 2)), linear("c4c8c8"))
    wall.box("v_lacquer", (0.6, width - 1.3), (0.45, 0.5), (0.1, 0.45), steel * 0.7, sides="flrtb")
    for u in (0.7, width - 1.45):
        wall.box("v_lacquer", (u, u + 0.05), (0, 0.45), (0.2, 0.3), steel * 0.7, sides="flr")
    frame.poster(width - 0.95, depth - 0.04)
    return [Box(width / 2, depth / 2, 2.4, forward=-depth / 2)]


def geranium_tub(spot, values, rng):
    """Two flower boxes one above the other on a low stone base, as in front of the post office of Le Monêtier."""
    along = spot.panel().along
    spot.mesh.block("v_stone", spot.centre, along, (0.75, 0.45), (spot.base - 0.2, spot.base + 0.06), STONE)
    return flower_box(spot, values, rng)
