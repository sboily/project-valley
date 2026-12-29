"""Stone bridges: round arches, a ring of cut stones around each, pointed piers, parapets under a coping."""

import numpy as np

from workshop.geometry.bridge_frame import PICTURE, BridgeFrame
from workshop.shapes.facets import box

ARCH_SPAN = 14  # m
PARAPET = 0.85  # height above the road (m)
INNER = -0.02  # from the edge of the road to the parapet, which covers it: daylight would show through a gap (m)
CROWN = 0.75  # from the road down to the top of an arch (m)
PIER = 0.17  # width of a pier, as a share of the span
THINNEST_PIER, THICKEST_PIER = 1.0, 3.0  # m
ABOVE_GROUND = 0.6  # height of the walls that carry a flat arch (m)
RING = 0.5  # width of the ring of cut stones (m)
CUT_STONE = 0.55  # length of each along the arch (m)
SHORTEST_POINT = 1.5  # height of the smallest pointed fronts of the piers (m)
AHEAD = 0.05  # how far the ring and the cordon stick out (m)
CORDON = (-0.22, 0.0)  # bottom and top of the moulding under the parapet (m)
LIGHT, DARK = np.array([0.80, 0.755, 0.64]), np.array([0.60, 0.565, 0.48])
COPING = np.array([0.70, 0.665, 0.56])


class StoneBridge(BridgeFrame):
    material = "stone"

    def build(self, arch_span):
        opening = self.end - self.start
        arches = max(1, round(opening / arch_span))
        pier = float(np.clip(opening / arches * PIER, THINNEST_PIER, THICKEST_PIER))
        span = (opening - pier * (arches - 1)) / arches
        self.build_ends(0.0, self.outside)
        for n in range(arches):
            start = self.start + n * (span + pier)
            springing = self._arch(start, start + span)
            if n + 1 < arches:
                self._pier(start + span, start + span + pier, springing)
        for side in (1, -1):
            self._parapet(side)

    # ------------------------------------------------ under the road
    def _arch(self, start, end):
        """Vault, walls above it and ring of cut stones; returns the height at which it starts to curve."""
        middle, half = (start + end) / 2, (end - start) / 2
        places = np.linspace(start, end, 9)
        room = np.median(np.minimum(self.along(self.room[1], places), self.along(self.room[-1], places)))
        rise = float(np.clip(room - CROWN - ABOVE_GROUND, min(0.35 * half, 0.5), half))
        radius = (half**2 + rise**2) / (2 * rise)
        widest = np.arcsin(min(half / radius, 1.0)) if rise < half else np.pi / 2
        count = max(8, int(np.ceil(2 * widest * radius / CUT_STONE)))
        angles = np.linspace(-widest, widest, count + 1)
        d, height = middle + radius * np.sin(angles), -CROWN - radius * (1 - np.cos(angles))
        for side in (1, -1):
            self.wall(d, side * self.outside, height, 0.0, side)
            self._ring(side, middle, radius, angles)
        self._vault(d, height, angles * radius)
        return height[0]

    def _vault(self, d, height, arc):
        lines = [self.place(d, side * self.outside, height) for side in (1, -1)]
        uv = [np.c_[np.full(len(d), side * self.outside), arc] / PICTURE for side in (1, -1)]
        axis = self.place(d, 0.0, height.min() - 1.0)
        self.sheet("stone", *lines, uv, axis - self.place(d, 0.0, height))

    def _ring(self, side, middle, radius, angles):
        """Cut stones, alternately light and dark."""
        offset = side * (self.outside + AHEAD)

        def line(distance, before=offset):
            height = np.minimum(-CROWN - radius + distance * np.cos(angles), CORDON[0])
            return self.place(middle + distance * np.sin(angles), before, height)

        inner, outer = line(radius), line(radius + RING)
        back = line(radius, side * self.outside)
        towards = self.sideways(middle + radius * np.sin(angles), side)
        for tint, first in ((LIGHT, 0), (DARK, 1)):
            for k in range(first, len(angles) - 1, 2):
                part, plain = slice(k, k + 2), [np.array([[0.1, 0.1], [0.3, 0.1]]), np.array([[0.1, 0.3], [0.3, 0.3]])]
                stones = self.tinted(tint)
                stones.sheet("kerb", inner[part], outer[part], plain, towards[part])
                stones.sheet("kerb", back[part], inner[part], plain, (0, 0, -1))

    def _pier(self, start, end, springing):
        """Between two arches: walls on both sides, faces under the vaults, and a pointed front against the water."""
        across = np.array([-1.0, 0.0, 1.0]) * self.outside
        ends = np.array([start, end])
        for side in (1, -1):
            self.wall(ends, side * self.outside, self.foot(ends, side), 0.0, side)
            self._point(side, ends, min(springing + 0.6, -1.4))
        for d, forwards in ((start, False), (end, True)):
            self.crosswise(d, across, [self.foot(d, side) for side in (-1, 0, 1)], springing, forwards)

    def _point(self, side, ends, top):
        """Triangular front of a pier, under a sloping cap."""
        middle, width = ends.mean(), ends[1] - ends[0]
        foot = self.foot(middle, side)
        if top - foot < SHORTEST_POINT:
            return
        tip = side * (self.outside + width * 0.6)
        for d in ends:
            line = np.array([d, middle])
            low, high = (self.place(line, [side * self.outside, tip], h) for h in (foot, top))
            uv = [np.c_[[0, width * 0.8], [h, h]] / PICTURE for h in (foot, top)]
            outwards = self.place(d, side * self.outside, 0.0) - self.place(middle, side * self.outside, 0.0)
            self.sheet("stone", low, high, uv, outwards + self.sideways(np.array([middle]), side)[0] * 0.3 * width)
            peak = self.place(line, side * self.outside, top + width * 0.5)
            self.tinted(COPING).sheet("kerb", high, peak, uv, (0, 0, 1))

    # ------------------------------------------------ above the road
    def _parapet(self, side):
        inner, outer = side * (self.half_width + INNER), side * self.outside
        stones = self.tinted(COPING)
        for start, end in self.parapets[side]:
            d = self.stations(start, end)
            self.wall(d, outer, 0.0, PARAPET, side)
            self.wall(d, inner, -0.05, PARAPET, -side)
            stones._moulding(d, (inner - side * 0.05, outer + side * 0.05), (PARAPET, PARAPET + 0.12), side)
            stones._moulding(d, (outer, outer + side * 0.08), CORDON, side)
            for place in (start, end):
                self._end_stone(place, (inner + outer) / 2, abs(outer - inner) / 2 + 0.07)

    def _moulding(self, d, offsets, heights, side):
        """Long stone: its two sides, its top and its underside."""
        inner, outer = offsets
        bottom, top = heights
        self.wall(d, outer, bottom, top, side, "kerb")
        self.wall(d, inner, bottom, top, -side, "kerb")
        self.flat(d, (inner, top), (outer, top), True, "kerb")
        self.flat(d, (inner, bottom), (outer, bottom), False, "kerb")

    def _end_stone(self, d, offset, half_width):
        x, y, road = self.place(d, offset, 0.0)
        along = np.array([self.along(self.tangent[:, k], d) for k in (0, 1)])
        box(
            self.facets.tinted(COPING),
            "kerb",
            np.array([x, y]),
            along,
            0.3,
            half_width,
            road - 0.4,
            road + PARAPET + 0.22,
        )
