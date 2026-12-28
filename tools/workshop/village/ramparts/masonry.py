"""Draws the ramparts: faces, coping, string course, parapets beside the streets, gates."""

import numpy as np
import shapely

from workshop.shapes.polylines import distances_along, runs
from workshop.village.drawing.colours import linear
from workshop.village.drawing.mesh import MeshBuilder, Obstacle, Piece
from workshop.village.drawing.panel import Panel
from workshop.village.ramparts.walls import COPING, PARAPET, SAME_LEVEL, STREET_REACH

STONE, DRESSED = linear("a5967c"), linear("c4b89f")  # rubble, and the stone of the edges
SHADES = 0.10  # each wall is lighter or darker than the others by this share at most
BURIED = 0.7  # m
SLAB, LEDGE = 0.22, 0.09  # height and overhang of the coping (m)
CORDON = 1.35  # the string course runs this far below the top (m)
CORDON_HEIGHT, CORDON_LEDGE = 0.24, 0.13  # m
HIGH_WALL = 4.0  # drop from which a wall has a string course (m)
KEPT_FROM_CLIMBING = 0.55  # the invisible wall that stops the cars goes higher than the real one by this much (m)
HEADROOM, LOWEST_ARCH = 4.0, 2.9  # height of an arched gate (m)
ABOVE_ARCH = 0.75  # least height of stone above it (m)
PILLAR, PILLAR_HEIGHT = 0.45, 1.5  # half width, and height above the street, of those of an open gate (m)
PIECE = 40  # points of a wall drawn together
SIDES = (1, -1)  # left, right


def build(ramparts, route):
    """[Piece]"""
    pieces = []
    for wall in ramparts.walls:
        mason = _Mason(wall, ramparts, route)
        for first in range(0, len(wall.line) - 1, PIECE):
            piece = mason.draw(first, min(first + PIECE, len(wall.line) - 1))
            if piece:
                pieces.append(piece)
    return pieces


class _Mason:
    def __init__(self, wall, ramparts, route):
        self.wall = wall
        self.along = distances_along(wall.line)
        self.colour = STONE * (1 + SHADES * np.sin(wall.key % 97))
        self.dressed = DRESSED * (1 + SHADES / 2 * np.sin(wall.key % 97))
        self.top = wall.top + self._parapet(ramparts, route.street_height)
        self.bottom = {}
        for side in SIDES:
            outside = wall.face(side, wall.foot, 0.15)
            self.bottom[side] = route.ground(*outside.T) - BURIED
        self.arches = self._open_gates()
        self.drawn = np.isfinite(self.top[:-1]) & np.isfinite(self.top[1:])
        for gate, _ in self.arches:
            self.drawn[gate.first : gate.last] = False

    def _parapet(self, ramparts, heights):
        """What is added to the top beside a street that runs along the higher ground."""
        wall = self.wall
        inside = wall.line + wall.left * wall.high[:, None] * 0.8
        distance, k = heights.streets_only.query(inside, distance_upper_bound=STREET_REACH)
        found = np.flatnonzero(np.isfinite(distance) & (wall.high != 0))
        added = np.zeros(len(wall.line))
        if len(found):
            street = heights.streets_only.data[k[found]]
            level = np.abs(heights(*street.T) - wall.crest[found]) < SAME_LEVEL
            beside = level & ~ramparts.apart(inside[found], street)
            added[found[beside]] = PARAPET - COPING
        return added

    def _open_gates(self):
        """Lowers the wall under the streets that pass at the level of its top; returns the others: (gate, height)."""
        arches = []
        for gate in self.wall.gates:
            part = slice(gate.first, gate.last + 1)
            if not np.isfinite(self.wall.top[part]).all():
                continue
            above = float(self.wall.top[part].mean()) - gate.altitude
            if above > LOWEST_ARCH + ABOVE_ARCH:
                arches.append((gate, min(HEADROOM, above - ABOVE_ARCH)))
            else:
                self.top[part] = gate.altitude - 0.08
        return arches

    # ------------------------------------------------------------ a piece of the wall
    def draw(self, first, last):
        mesh = MeshBuilder(None)
        cells = [i for i in range(first, last) if self.drawn[i]]
        for i in cells:
            self._cell(mesh, i)
        for gate, height in self.arches:
            if first <= gate.first < last:
                _Arch(mesh, self, gate, height).draw()
        for gate in self.wall.gates:
            if first <= gate.first < last and all(gate is not arch for arch, _ in self.arches):
                self._pillars(mesh, gate)
        self._ends(mesh, first, last)
        meshes = mesh.meshes()
        if not meshes:
            return None
        return Piece(self.wall.line[(first + last) // 2], meshes, mesh.obstacles, np.zeros(2))

    def _in_open_gate(self, i):
        return any(gate.first <= i < gate.last for gate in self.wall.gates)

    def _cell(self, mesh, i):
        open_gate = self._in_open_gate(i)
        slab = 0.0 if open_gate else SLAB
        for side in SIDES:
            self._band(mesh, i, side, self.bottom[side], self.top - slab, 0.0, self.colour)
            if not open_gate:
                self._ledge(mesh, i, side, self.top - SLAB, self.top, LEDGE)
                if side == -self.wall.high[i] and self.wall.drop[i] > HIGH_WALL:
                    low = self.top - CORDON
                    self._ledge(mesh, i, side, low, low + CORDON_HEIGHT, CORDON_LEDGE, closed=True)
                self._obstacle(mesh, i, side)
        edge = 0.0 if open_gate else LEDGE
        left, right = (self._line(side, self.top, edge) for side in SIDES)
        self._flat(mesh, i, left, right)

    def _line(self, side, altitude, out=0.0):
        """Line of a face of the wall at an altitude, `out` metres in front of it."""
        altitude = np.nan_to_num(altitude)
        return np.c_[self.wall.face(side, altitude, out), altitude]

    def _band(self, mesh, i, side, bottom, top, out, colour):
        """Upright quadrilateral between the points i and i + 1."""
        bottom = np.minimum(bottom, top - 0.02)
        low, high = self._line(side, bottom, out), self._line(side, top, out)
        a, b = (i + 1, i) if side > 0 else (i, i + 1)
        u = self.along * -side
        uv = [(u[a], bottom[a]), (u[b], bottom[b]), (u[b], top[b]), (u[a], top[a])]
        mesh.quad("v_stone", [low[a], low[b], high[b], high[a]], uv, colour)

    def _flat(self, mesh, i, left, right, colour=None):
        """Seen from above when `left` is on the left of the wall."""
        corners = [right[i], right[i + 1], left[i + 1], left[i]]
        width = np.hypot(*(left[i] - right[i])[:2])
        u = self.along
        uv = [(u[i], 0), (u[i + 1], 0), (u[i + 1], width), (u[i], width)]
        mesh.quad("v_stone", corners, uv, self.dressed if colour is None else colour)

    def _ledge(self, mesh, i, side, bottom, top, out, closed=False):
        """Course of dressed stone that sticks out; closed: with its upper face."""
        self._band(mesh, i, side, bottom, top, out, self.dressed)
        inner, outer = self._line(side, bottom), self._line(side, bottom, out)
        self._flat(mesh, i, *((inner, outer) if side > 0 else (outer, inner)), self.dressed * 0.6)
        if closed:
            inner, outer = self._line(side, top), self._line(side, top, out)
            self._flat(mesh, i, *((outer, inner) if side > 0 else (inner, outer)))

    def _obstacle(self, mesh, i, side):
        a, b = (i + 1, i) if side > 0 else (i, i + 1)
        line = self.wall.face(side, self.top)
        top = max(self.top[a], self.top[b]) + KEPT_FROM_CLIMBING
        mesh.obstacles.append(Obstacle(line[a], line[b], min(self.bottom[side][a], self.bottom[side][b]), top))

    def _ends(self, mesh, first, last):
        """Closes the wall where it stops: at its ends and beside the gates."""
        for a, b in runs(self.drawn):
            for k, forward in ((a, False), (b, True)):
                if not first <= k <= last or (k == first and first and forward) or (k == last and not forward):
                    continue
                left, right = (self.wall.face(side, self.top)[k] for side in SIDES)
                low = min(self.bottom[side][k] for side in SIDES)
                corners = (right, left) if forward else (left, right)
                panel = Panel(mesh, *corners, low)
                panel.face("v_stone", (0, panel.length), (0, self.top[k] - low), 0.0, self.colour)

    def _pillars(self, mesh, gate):
        """On both sides of a street that goes over the wall."""
        if np.isnan(gate.altitude) or self.wall.drop[gate.first : gate.last + 1].max() < HIGH_WALL:
            return
        for k in (gate.first, gate.last):
            neighbour = k + (1 if k < len(self.wall.line) - 1 else -1)
            along = self.wall.line[neighbour] - self.wall.line[k]
            along = along / np.hypot(*along)
            base, top = gate.altitude - 1.0, gate.altitude + PILLAR_HEIGHT
            size = PILLAR, PILLAR + 0.1
            mesh.block("v_stone", self.wall.line[k], along, size, (base, top), self.dressed)
            cap = PILLAR + 0.1, PILLAR + 0.2
            mesh.block("v_stone", self.wall.line[k], along, cap, (top, top + 0.18), self.dressed, underside=True)


class _Arch:
    """Vaulted passage through a wall, framed with dressed stone."""

    FRAME, PROUD = 0.5, 0.12  # width of the frame, and how far it sticks out (m)

    def __init__(self, mesh, mason, gate, height):
        wall = mason.wall
        self.mesh, self.mason, self.gate, self.height = mesh, mason, gate, height
        self.ends = {side: wall.face(side, wall.top, 0.0)[[gate.first, gate.last]] for side in SIDES}
        part = slice(gate.first, gate.last + 1)
        self.top = float(mason.top[part].mean())
        self.bottom = min(float(mason.bottom[side][part].min()) for side in SIDES)

    def draw(self):
        for side in SIDES:
            first, last = self.ends[side]
            start, end = (last, first) if side > 0 else (first, last)
            panel = Panel(self.mesh, start, end, self.gate.altitude)
            opening = arch(panel.length, self.height)
            whole = shapely.box(0, self.bottom - panel.base, panel.length, self.top - panel.base)
            panel.polygon("v_stone", whole.difference(opening), 0.0, self.mason.colour)
            frame = opening.buffer(self.FRAME, join_style="mitre").difference(opening)
            frame = frame.intersection(shapely.box(-1, 0, panel.length + 1, 99))
            panel.polygon("v_stone", frame, self.PROUD, self.mason.dressed)
            self._thickness(panel, frame.exterior if frame.geom_type == "Polygon" else None)
            self._vault(panel, opening)

    def _thickness(self, panel, outline):
        """Edge of the frame, seen from the side."""
        if outline is None:
            return
        points = np.array(shapely.geometry.polygon.orient(shapely.Polygon(outline)).exterior.coords)
        for p, q in zip(points[:-1], points[1:], strict=True):
            corners = [(*p, 0), (*q, 0), (*q, self.PROUD), (*p, self.PROUD)]
            panel.quad("v_stone", corners, self.mason.dressed * 0.8)

    def _vault(self, panel, opening):
        """Half of the passage: from the face of the wall to its middle."""
        depth = np.hypot(*(self.ends[1].mean(0) - self.ends[-1].mean(0))) / 2
        points = np.array(shapely.geometry.polygon.orient(opening).exterior.coords)
        for p, q in zip(points[:-1], points[1:], strict=True):
            if max(p[1], q[1]) < 0.01:
                continue
            length = np.hypot(*(q - p))
            corners = [(*q, self.PROUD), (*p, self.PROUD), (*p, -depth), (*q, -depth)]
            uv = [(0, 0), (length, 0), (length, depth), (0, depth)]
            panel.quad("v_stone", corners, self.mason.colour * 0.7, uv)


def arch(width, height, foot=0.0, margin=0.25):
    """Opening with a round top, in the middle of a panel."""
    half = width / 2 - margin
    rise = min(half, height * 0.45)
    angle = np.linspace(0, np.pi, 13)
    top = np.c_[width / 2 + half * np.cos(angle), height - rise + rise * np.sin(angle)]
    return shapely.Polygon([(width / 2 - half, foot), (width / 2 + half, foot), *top])
