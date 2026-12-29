"""Bridges of the route and of the streets.

Short bridges on quiet roads are built of stone with arches (stone_bridges.py), the others of concrete with a steel
railing.
"""

import numpy as np

from workshop.geometry.bridge_frame import PICTURE, BridgeFrame
from workshop.geometry.stone_bridges import ARCH_SPAN, StoneBridge
from workshop.shapes.facets import box

KERB = 0.22  # height above the road (m)
FOOTWAY = 0.13  # the same, of the pavement of a bridge in a town (m)
GUTTER = 0.6  # width of the strip that goes on under the edge of the road, along that pavement (m)
SLAB = 0.42  # thickness of the edge of the deck (m)
BEAM = 0.72  # width of the beam under the deck, as a share of that of the road
RAILS = ((0.42, 0.05), (0.70, 0.05), (1.0, 0.09))  # height above the road and thickness (m)
RAILING = 0.28  # from the edge of the road (m)
BETWEEN_POSTS = 2.0  # m
BETWEEN_PIERS = 24  # m
PIER_SHIFTS = (0, 3, -3, 6, -6, 8, -8, 10, -10)  # places tried in turn for a pier that would fall on a road (m)
COLUMN = 0.55  # radius (m)
CAP = 0.75  # height of the beam that the columns carry (m)
CLEARANCE = 4.7  # above the road below (m)


def build_bridge(facets, deck, stone, others, arch_span=ARCH_SPAN):
    """Adds a bridge; stone: with arches about as wide as arch_span, if no road passes underneath."""
    if stone:
        bridge = StoneBridge(facets, deck, others)
        if not bridge.over_road.any():
            bridge.build(arch_span)
            return
    ConcreteBridge(facets, deck, others).build()


class ConcreteBridge(BridgeFrame):
    def build(self):
        beam = float(np.clip((self.end - self.start) / 22, 0.45, 1.5))
        if self.over_road.any():
            axis, altitude = self.deck.axis[self.over_road], self.deck.altitude[self.over_road]
            beam = float(np.clip((altitude - self.others.altitude(*axis.T)).min() - CLEARANCE, 0.3, beam))
        for side in (1, -1):
            self._deck_edge(side)
            self._railing(side)
        self._beam(beam)
        self.build_ends(-SLAB + 0.05, self.outside - 0.06)
        opening = self.end - self.start
        piers = int(opening // BETWEEN_PIERS)
        for n in range(1, piers + 1):
            self._pier(self.start + opening * n / (piers + 1), beam)

    def _deck_edge(self, side):
        edge, everywhere = self.edge, self.stations(0, self.length)
        for start, end in self.parapets[side]:
            d = self.stations(start, end)
            self.wall(d, side * self.outside, -SLAB, KERB, side)
            self.wall(d, side * (edge + 0.06), 0.0, KERB, -side)
            self.flat(d, (side * (edge + 0.06), KERB), (side * self.outside, KERB), True, "kerb")
            for place, forwards in ((start, False), (end, True)):
                self.crosswise(place, side * np.array([edge + 0.06, self.outside]), -SLAB, KERB, forwards)
        self.flat(everywhere, (side * edge * BEAM, -SLAB), (side * self.outside, -SLAB), False)
        if self.deck.footway:
            self._footway(side, everywhere)

    def _footway(self, side, d):
        """Pavement as high as those of the streets, behind its stone kerb."""
        road, stone, edge = (side * offset for offset in (self.deck.half_width, self.deck.half_width + 0.16, self.edge))
        # the deck is as wide as the road at its widest: elsewhere, a gutter shows between the asphalt and the kerb
        self.flat(d, (road - side * GUTTER, -0.03), (road, -0.03), True, "kerb")
        self.wall(d, road, -0.05, FOOTWAY, -side, "kerb")
        self.flat(d, (road, FOOTWAY), (stone, FOOTWAY), True, "kerb")
        self.flat(d, (stone, FOOTWAY), (edge + side * 0.06, FOOTWAY), True, "pavement")

    def _beam(self, beam):
        d, half_width = self.stations(self.start - 0.3, self.end + 0.3), self.edge * BEAM
        for side in (1, -1):
            self.wall(d, side * half_width, -SLAB - beam, -SLAB, side)
        self.flat(d, (-half_width, -SLAB - beam), (half_width, -SLAB - beam), False)

    def _railing(self, side):
        offset = side * (self.edge + RAILING)
        for start, end in self.parapets[side]:
            d = self.stations(start, end)
            for height, thickness in RAILS:
                for away in (1, -1):
                    self.wall(d, offset + away * side * 0.02, height, height + thickness, away * side, "steel")
                self.flat(d, (offset - 0.02, height + thickness), (offset + 0.02, height + thickness), True, "steel")
            count = max(2, round((end - start) / BETWEEN_POSTS) + 1)
            for place in np.linspace(start + 0.05, end - 0.05, count):
                x, y, road = self.place(place, offset, 0.0)
                along = np.array([self.along(self.tangent[:, k], place) for k in (0, 1)])
                box(self.facets, "steel", np.array([x, y]), along, 0.04, 0.045, road + 0.2, road + RAILS[-1][0] + 0.02)

    def _pier(self, wanted, beam):
        """Round columns that carry a cap, unless they would stand on a road or in the ground."""
        for shift in PIER_SHIFTS:
            d = np.clip(wanted + shift, self.start + 2, self.end - 2)
            if not self._stands_on_road(d):
                break
        else:
            return
        half_width, top = self.edge, -SLAB - beam
        room = min(self.along(self.room[side], d) for side in (1, 0, -1))
        if room + top < 1.2:
            return
        along = np.array([self.along(self.tangent[:, k], d) for k in (0, 1)])
        *centre, road = self.place(d, 0.0, 0.0)
        box(
            self.facets,
            self.material,
            np.array(centre),
            along,
            0.65,
            half_width * BEAM + 0.15,
            road + top - CAP,
            road + top,
        )
        self._underside_of_cap(d, half_width * BEAM + 0.15, top - CAP)
        count = 2 if half_width < 6.5 else 3
        for share in np.linspace(-0.5, 0.5, count):
            self._column(d, share * 2 * half_width * BEAM * 0.72, top - CAP)

    def _underside_of_cap(self, d, half_width, height):
        self.flat([d - 0.65, d + 0.65], (-half_width, height), (half_width, height), False)

    def _column(self, d, offset, top):
        angles = np.linspace(0, 2 * np.pi, 13)
        bottom = min(self.foot(d, side) for side in (1, 0, -1)) - 1.0
        around = d + np.cos(angles) * COLUMN, offset + np.sin(angles) * COLUMN
        lines = [self.place(*around, height) for height in (bottom, top)]
        centre = self.place(d, offset, 0.0)
        uv = [np.c_[angles * COLUMN, np.full(13, height)] / PICTURE for height in (bottom, top)]
        middles = (lines[0] + np.roll(lines[0], -1, 0)) / 2
        self.sheet(self.material, *lines, uv, (middles - centre) * [1, 1, 0])

    def _stands_on_road(self, d):
        half_width = self.edge
        footing = [
            self.place(d + b, a * half_width, 0.0)[:2] for a in (-0.8, -0.5, 0, 0.5, 0.8) for b in (-1.6, 0, 1.6)
        ]
        return self.others.below(np.array(footing), self.along(self.deck.altitude, d)).any()
