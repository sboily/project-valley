"""The collegiate church of Notre-Dame-et-Saint-Nicolas, at the edge of the ramparts of Briançon.

Sizes read on the laser survey, in the frame of the church: x to the right of the nave seen from the square, y towards
the apse, from the line where the two towers end; heights above the threshold.
"""

from itertools import pairwise

import numpy as np
import shapely

from workshop.village.drawing.colours import DARK_WOOD, WROUGHT_IRON, linear
from workshop.village.drawing.mesh import Obstacle
from workshop.village.drawing.outlines import arch, triangulate
from workshop.village.drawing.wall import Finish, Plinth, Wall
from workshop.village.houses.church import HOLLOW, splayed_window
from workshop.village.houses.openings import arched_door

ORIGIN = np.array([987460.09, 6428951.43])
ACROSS, ALONG = np.array([0.8588, 0.5123]), np.array([-0.5123, 0.8588])
THRESHOLD = ORIGIN - ALONG * 13  # where the altitude of the square is read

PLASTER, STONE, TRIM = linear("d8c8a4"), linear("b3a58c"), linear("c9bca2")
SLATE, METAL = linear("5a5e63"), linear("8b9191")

TOWER, TOWER_FRONT, TOWER_BACK = (6.5, 13.9), -10.0, -2.6
TOWER_TOP, TOWER_TIP = 34.4, 39.4
RIDGE = 30.0
FRONT_TOP = 23.2
SLOPE = 1.08  # of the roofs of the nave, of the transept and of the choir
AISLE, AISLE_TOP = 13.0, 15.9
TRANSEPT, TRANSEPT_ENDS, TRANSEPT_TOP = 14.8, (13.2, 30.3), 20.8
CHAPEL, CHAPEL_END, CHAPEL_TOPS = 12.6, 36.2, (17.4, 15.9)  # on both sides of the choir
CHOIR, CHOIR_END, CHOIR_TOP = 7.2, 36.2, 21.4
EAVES = 0.45  # how far the roofs stick out (m)


def draw(mesh, ground):
    Collegiate(mesh, float(ground(THRESHOLD[:1], THRESHOLD[1:])[0])).draw()


class Collegiate:
    def __init__(self, mesh, floor):
        self.mesh, self.floor = mesh, floor

    def draw(self):
        self._front()
        for side in (1, -1):
            self._tower(side)
            self._aisle(side)
            self._transept(side)
            self._choir(side)
        self._apse()
        self._roofs()

    # ------------------------------------------------ tools
    def _place(self, x, y):
        return ORIGIN + ACROSS * x + ALONG * y

    def _wall(self, start, end, colour=PLASTER, solid=True):
        """Counterclockwise around the church, seen from above."""
        a, b = self._place(*start), self._place(*end)
        if solid:
            self.mesh.obstacles.append(Obstacle(a, b, self.floor - 6, self.floor + 6))
        return Wall(self.mesh, a, b, self.floor, Finish(colour, DARK_WOOD))

    def _side_wall(self, side, start, end, top, decorate=None):
        """One of two symmetrical walls. start, end: of the right one; top: its heights at the start and at the end."""
        ends = [(side * x, y) for x, y in (start, end)]
        tops = np.broadcast_to(top, 2)
        if side < 0:
            ends, tops = ends[::-1], tops[::-1]
        wall = self._wall(*ends)
        if decorate:
            decorate(wall)
        outline = shapely.Polygon([(0, -7), (wall.length, -7), (wall.length, tops[1]), (0, tops[0])])
        wall.fill(outline, Plinth(1.1, STONE))
        return wall

    def _slope(self, corners, height, material="v_slate", colour=SLATE):
        """Part of a roof. corners: seen from above; height: of the roof at x, y."""
        flat = triangulate(shapely.Polygon(corners))
        z = np.array([height(x, y) for x, y in flat])
        places = np.c_[ORIGIN + flat[:, :1] * ACROSS + flat[:, 1:] * ALONG, self.floor + z]
        steps = np.array([height(1, 0) - height(0, 0), height(0, 1) - height(0, 0)])
        steep = np.hypot(*steps)
        up = steps / steep
        uv = np.c_[flat @ np.array([up[1], -up[0]]), flat @ up * np.hypot(1, steep)]
        self.mesh.triangles(material, places, uv, colour)

    # ------------------------------------------------ front, on the square
    def _front(self):
        inner = TOWER[0]
        wall = self._wall((-inner, TOWER_FRONT + 0.25), (inner, TOWER_FRONT + 0.25))
        middle, right = wall.length / 2, wall.length
        self._portal(wall, middle)
        self._great_window(wall, middle, 11.2)
        for u in (0, right - 0.9):
            wall.box("v_plaster", (u, u + 0.9), (0, FRONT_TOP), (0, 0.18), TRIM, sides="flr")
        for v in (9.0, FRONT_TOP - 0.7):
            wall.box("v_plaster", (0, right), (v, v + 0.45), (0, 0.4), TRIM)
        wall.fill(shapely.box(0, -7, right, FRONT_TOP), Plinth(1.1, STONE))

    def _portal(self, wall, u):
        """Two columns on each side of the door, an entablature and a pediment."""
        arched_door(wall, u - 1.3, 0, 2.6, 4.7)
        for x in (-2.7, -1.9, 1.9, 2.7):
            wall.box("v_plaster", (u + x - 0.32, u + x + 0.32), (0, 1.2), (0, 0.62), STONE, sides="flrt")
            wall.box("v_plaster", (u + x - 0.23, u + x + 0.23), (1.2, 5.3), (0, 0.5), TRIM, sides="flr")
            wall.box("v_plaster", (u + x - 0.32, u + x + 0.32), (5.3, 5.7), (0, 0.62), TRIM)
        wall.box("v_plaster", (u - 3.2, u + 3.2), (5.7, 6.5), (0, 0.7), TRIM)
        gable = shapely.Polygon([(u - 3.3, 6.5), (u + 3.3, 6.5), (u, 8.4)])
        wall.polygon("v_plaster", gable, 0.55, TRIM * 0.9)
        for (u0, v0), (u1, v1) in (((u - 3.3, 6.5), (u, 8.4)), ((u, 8.4), (u + 3.3, 6.5))):
            above0, above1, d = v0 + 0.28, v1 + 0.28, 0.75
            wall.quad("v_plaster", [(u0, v0, d), (u1, v1, d), (u1, above1, d), (u0, above0, d)], TRIM)
            wall.quad("v_plaster", [(u0, above0, d), (u1, above1, d), (u1, above1, 0), (u0, above0, 0)], TRIM)

    def _great_window(self, wall, u, v):
        wall.surround(arch(u - 1.7, v - 0.35, 3.4, 7.4, 1.7), 0.3, 0.12, TRIM)
        splayed_window(wall, u, v, 2.4, 6.4)

    # ------------------------------------------------ towers
    def _tower(self, side):
        x0, x1 = sorted((side * TOWER[0], side * TOWER[1]))
        corners = [(x0, TOWER_FRONT), (x1, TOWER_FRONT), (x1, TOWER_BACK), (x0, TOWER_BACK)]
        for k in range(4):
            wall = self._wall(corners[k], corners[(k + 1) % 4])
            self._tower_wall(wall, front=k == 0, dial=k == 0 and side > 0)
        middle = self._place((x0 + x1) / 2, (TOWER_FRONT + TOWER_BACK) / 2)
        half = (x1 - x0) / 2
        block, top = self.mesh.block, self.floor + TOWER_TOP
        block("v_plaster", middle, ACROSS, (half + 0.5, half + 0.5), (top, top + 0.35), TRIM, underside=True)
        lower, upper = (top + 0.35, top + 2.3), (top + 2.3, self.floor + TOWER_TIP)
        block("v_slate", middle, ACROSS, (half + 0.35, half + 0.35), lower, SLATE, 0.62)
        block("v_slate", middle, ACROSS, (half * 0.68, half * 0.68), upper, SLATE, 0.2)
        tip = self.floor + TOWER_TIP
        block("v_metal", middle, ACROSS, (0.5, 0.5), (tip, tip + 1.3), METAL)
        block("v_metal", middle, ACROSS, (0.62, 0.62), (tip + 1.3, tip + 2.7), METAL, 0.05)
        block("light_pole", middle, ACROSS, (0.04, 0.04), (tip + 2.6, tip + 4.4), WROUGHT_IRON)
        block("light_pole", middle, ACROSS, (0.4, 0.03), (tip + 3.5, tip + 3.58), WROUGHT_IRON)

    def _tower_wall(self, wall, front, dial):
        width, middle = wall.length, wall.length / 2
        belfry = arch(middle - 1.05, 27.2, 2.1, 5.2, 1.05)
        wall.surround(belfry, 0.35, 0.1, TRIM)
        wall.reveal(belfry, 0.6, STONE)
        wall.polygon("v_plaster", shapely.Polygon(belfry), -0.6, HOLLOW)
        for v in np.arange(27.5, 31.6, 0.55):  # louvres
            blade = [
                (middle - 1.05, v, -0.1),
                (middle + 1.05, v, -0.1),
                (middle + 1.05, v + 0.35, -0.5),
                (middle - 1.05, v + 0.35, -0.5),
            ]
            wall.quad("v_wood", blade, linear("6d5b48"))
        for v in (9.0, 17.6, 25.6, TOWER_TOP - 0.7):
            wall.box("v_plaster", (-0.3, width + 0.3), (v, v + 0.4), (0, 0.32), TRIM)
        for u in (0, width - 0.95):
            wall.box("v_plaster", (u, u + 0.95), (-6, TOWER_TOP), (0, 0.14), TRIM, sides="flr")
        if front:
            for v in (4.2, 12.2):
                wall.surround(arch(middle - 0.5, v, 1.0, 2.4, 0.5), 0.25, 0.08, TRIM)
                splayed_window(wall, middle, v, 1.0, 2.4)
        if dial:
            self._sundial(wall, middle, 21.6)
        wall.fill(shapely.box(0, -7, width, TOWER_TOP), Plinth(1.1, STONE))

    def _sundial(self, wall, u, v):
        """Painted on the plaster: a frame, the fan of the hours, the style."""
        for half, colour, d in (
            (1.9, "8c5a3c", 0.03),
            (1.72, "e9dcb8", 0.04),
            (1.35, "c9b27c", 0.05),
            (1.28, "efe6cc", 0.06),
        ):
            wall.face("v_plaster", (u - half, u + half), (v - half * 0.85, v + half * 0.85), d, linear(colour))
        top = v + 0.75
        for angle in np.radians(np.arange(-75, 76, 15)):
            along, aside = np.array([np.sin(angle), -np.cos(angle)]), np.array([np.cos(angle), np.sin(angle)]) * 0.02
            start, end = np.array([u, top]) + along * 0.3, np.array([u, top]) + along * 1.15
            corners = [start - aside, end - aside, end + aside, start + aside]
            wall.quad("v_plaster", [(*p, 0.07) for p in corners], linear("6b3a28"))
        style = wall.point(u, top, 0.05), wall.point(u, top - 0.75, 0.75)
        self.mesh.tube("light_pole", *style, 0.02, WROUGHT_IRON, 5)

    # ------------------------------------------------ sides
    def _aisle(self, side):
        def bays(wall):
            along = wall.length
            for y in (1.0, 7.3):
                u = y - TOWER_BACK
                splayed_window(wall, u if side > 0 else along - u, 6.6, 1.7, 4.4)
            for y in (4.7, 10.1):  # buttresses
                u = y - TOWER_BACK if side > 0 else along - (y - TOWER_BACK)
                wall.box("v_plaster", (u - 0.7, u + 0.7), (-6, 11.5), (0, 0.65), STONE, sides="flrt")

        self._side_wall(side, (AISLE, TOWER_BACK), (AISLE, TRANSEPT_ENDS[0]), AISLE_TOP, bays)

    def _transept(self, side):
        start, end = TRANSEPT_ENDS

        def window(wall):
            splayed_window(wall, wall.length / 2, 8.4, 2.4, 7.0)
            for u in (0, wall.length - 1.3):
                wall.box("v_plaster", (u, u + 1.3), (-6, TRANSEPT_TOP - 1.2), (0, 0.35), STONE, sides="flrt")

        self._side_wall(side, (CHOIR, start), (TRANSEPT, start), TRANSEPT_TOP)
        self._side_wall(side, (TRANSEPT, start), (TRANSEPT, end), TRANSEPT_TOP, window)
        self._side_wall(side, (TRANSEPT, end), (CHOIR, end), TRANSEPT_TOP)

    def _choir(self, side):
        def window(wall):
            splayed_window(wall, wall.length / 2, 6.0, 1.2, 3.0)

        start = TRANSEPT_ENDS[1]
        self._side_wall(side, (CHAPEL, start), (CHAPEL, CHAPEL_END), CHAPEL_TOPS, window)
        self._side_wall(side, (CHAPEL, CHAPEL_END), (CHOIR, CHAPEL_END), CHAPEL_TOPS[1])
        self._side_wall(side, (CHOIR, start), (CHOIR, CHOIR_END), CHOIR_TOP)

    def _apse(self):
        turn = np.linspace(0, np.pi, 11)
        corners = np.c_[np.cos(turn) * CHOIR, CHOIR_END + np.sin(turn) * CHOIR]
        for k, (start, end) in enumerate(pairwise(corners)):
            wall = self._wall(start, end)
            if k in (2, 7):
                splayed_window(wall, wall.length / 2, 10.0, 1.3, 5.0)
            wall.box("v_plaster", (0, wall.length), (CHOIR_TOP - 0.5, CHOIR_TOP), (0, 0.25), TRIM, sides="fb")
            wall.fill(shapely.box(0, -7, wall.length, CHOIR_TOP), Plinth(1.1, STONE))
            wide = 1 + EAVES / CHOIR
            eaves = [(x * wide, CHOIR_END + (y - CHOIR_END) * wide) for x, y in (start, end)]
            self._facet(eaves, (0, CHOIR_END), CHOIR_TOP - EAVES, RIDGE)

    def _facet(self, eaves, tip, low, high):
        """Triangle of the roof of the apse."""
        places = [np.r_[self._place(*p), self.floor + z] for p, z in ((eaves[0], low), (eaves[1], low), (tip, high))]
        width, rise = np.hypot(*np.subtract(*eaves)), np.hypot(CHOIR, high - low)
        self.mesh.triangles("v_slate", places, [(0, 0), (width, 0), (width / 2, rise)], SLATE)

    # ------------------------------------------------ roofs
    def _roofs(self):
        start, end = TRANSEPT_ENDS
        middle, out = (start + end) / 2, TRANSEPT + EAVES
        steep = (RIDGE - TRANSEPT_TOP) / (middle - start)
        hip = TRANSEPT - (RIDGE - TRANSEPT_TOP) / SLOPE
        front, inner = TOWER_FRONT - EAVES, TOWER[0]
        rise = (RIDGE - FRONT_TOP) / (-2.0 - front)
        self._slope([(-inner, front), (inner, front), (0, -2.0)], lambda _, y: RIDGE + (y + 2.0) * rise)
        for side in (1, -1):

            def outwards(x, _, side=side):
                return RIDGE - x * side * SLOPE

            def mirrored(corners, height, side=side):
                self._slope([(side * x, y) for x, y in corners], height)

            wide = AISLE + EAVES
            mirrored([(0, -2.0), (inner, front), (inner, middle), (0, middle)], outwards)
            mirrored([(inner, TOWER_BACK), (wide, TOWER_BACK), (wide, start), (inner, start)], outwards)
            mirrored([(0, middle), (CHOIR + EAVES, middle), (CHOIR + EAVES, CHOIR_END), (0, CHOIR_END)], outwards)
            slope = (RIDGE - TRANSEPT_TOP) / (TRANSEPT - hip)
            mirrored(
                [(hip, middle), (out, start - EAVES), (out, end + EAVES)],
                lambda x, _, side=side, slope=slope: RIDGE - (x * side - hip) * slope,
            )
            for edge, sense in ((start - EAVES, 1), (end + EAVES, -1)):
                mirrored(
                    [(0, middle), (hip, middle), (out, edge), (0, edge)],
                    lambda _, y, sense=sense: RIDGE - (middle - y) * sense * steep,
                )
            fall = (CHAPEL_TOPS[0] - CHAPEL_TOPS[1]) / (CHAPEL_END - end)
            chapel = [
                (CHOIR, end),
                (CHAPEL + EAVES, end),
                (CHAPEL + EAVES, CHAPEL_END + EAVES),
                (CHOIR, CHAPEL_END + EAVES),
            ]
            mirrored(chapel, lambda _, y, fall=fall: CHAPEL_TOPS[0] - (y - end) * fall)
