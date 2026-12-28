"""Bridges of the route and of the streets: deck, parapets, arches or piers, abutments.

Short bridges on quiet roads are built of stone with arches, the others of concrete with a steel railing.
"""

from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely

from workshop.shapes.facets import Edge, box, ribbon
from workshop.shapes.polylines import distances_along, tangents, to_the_left

EDGE = 0.5  # from the edge of the road to the outer face of the bridge (m)
ARCH_SPAN = 14  # m
STONE_PARAPET = 0.85  # height above the road (m)
KERB = 0.22  # height above the road (m)
SLAB = 0.42  # thickness of the edge of the deck (m)
BEAM = 0.72  # width of the beam under the deck, as a share of that of the road
RAILS = (0.45, 0.72, 1.02)  # heights above the road (m)
BETWEEN_POSTS = 2.0  # m
BETWEEN_PIERS = 24  # m
PIER_SHIFTS = (0, 3, -3, 6, -6, 8, -8, 10, -10)  # places tried in turn for a pier that would fall on a road (m)
CLEARANCE = 4.7  # above the road below (m)


@dataclass
class OtherRoads:
    """Roads around a bridge: a parapet must not bar those of its level, nor a pier stand on those below."""

    footprint: shapely.Geometry
    altitude: callable  # (x, y) -> altitude of the road

    def at_same_level(self, places, altitude):
        return self._where(places, altitude, lambda above: np.abs(above) < 1.8)

    def below(self, places, altitude):
        return self._where(places, altitude, lambda above: above > 1.8)

    def _where(self, places, altitude, condition):
        found = shapely.contains_xy(self.footprint, *places.T)
        if found.any():
            altitude = np.broadcast_to(altitude, len(places))
            found[found] = condition(altitude[found] - self.altitude(*places[found].T))
        return found


class Deck(NamedTuple):
    """What a bridge carries: one value every metre along its axis, except the half width."""

    axis: np.ndarray  # (n, 2)
    altitude: np.ndarray  # of the road (m)
    ground: np.ndarray  # altitude of the terrain under the axis (m)
    half_width: float


def build_bridge(facets, deck, stone, others, arch_span=ARCH_SPAN):
    """Adds a bridge; stone: with arches about as wide as arch_span, if no road passes underneath."""
    bridge = _Bridge(facets, deck, others)
    if stone and not bridge.over_road.any():
        bridge.build_stone(arch_span)
    else:
        bridge.build_concrete()
    bridge.build_abutments()


class _Bridge:
    def __init__(self, facets, deck, others):
        self.facets, self.deck, self.others = facets, deck, others
        self.count = len(deck.axis)
        self.tangent = tangents(deck.axis)
        self.left = to_the_left(self.tangent)
        self.done = distances_along(deck.axis)
        self.length = self.done[-1]
        self.all_along = np.arange(self.count - 1)
        self.outside = deck.half_width + EDGE
        self.height = np.maximum(deck.altitude - deck.ground, 0.6)
        self.over_road = others.below(deck.axis, deck.altitude)
        # sides where nothing joins the bridge: there, a parapet
        self.closed = {side: ~self._joined(side) for side in (1, -1)}
        self.parapet = {side: self.all_along[c[:-1] & c[1:]] for side, c in self.closed.items()}
        self.material = "concrete"

    def _joined(self, side):
        beside = [self.deck.axis + self.left * side * (self.deck.half_width + away) for away in (0.3, 1.0)]
        return np.any([self.others.at_same_level(line, self.deck.altitude) for line in beside], axis=0)

    def _line(self, offset, height):
        """Line parallel to the axis, `offset` metres to its left and `height` metres above the road."""
        offset = np.broadcast_to(offset, self.count)[:, None]
        return np.c_[self.deck.axis + self.left * offset, self.deck.altitude + height]

    def _wall(self, side, offset, bottom, top, outwards=True, parapet=False):
        """Upright surface, on one side of the bridge (1: left), seen from outside or from the road."""
        scale = 4.0  # metres per repetition of the image

        def edge(height):
            return Edge(self._line(side * offset, height), (np.broadcast_to(height, self.count) + 3) / scale)

        edges = edge(top), edge(bottom)
        if (side > 0) == outwards:
            edges = edges[::-1]
        segments = self.parapet[side] if parapet else self.all_along
        ribbon(self.facets, self.material, *edges, self.done / scale, segments)

    def _flat(self, material, side, inner, outer, width, segments):
        """Band between two (offset, height) lines of one side, seen from above if `outer` is further from the road.

        width: that of its image.
        """
        inner, outer = (self._line(side * offset, height) for offset, height in (inner, outer))
        left, right = (outer, inner) if side > 0 else (inner, outer)
        ribbon(self.facets, material, Edge(left, 0.0), Edge(right, width), self.done / 4, segments)

    def _underside(self, half_width, height, width):
        left, right = self._line(-half_width, height), self._line(half_width, height)
        ribbon(self.facets, self.material, Edge(left, 0.0), Edge(right, width), self.done / 4, self.all_along)

    def build_stone(self, arch_span):
        """Flattened semicircular arches."""
        self.material = "stone"
        half_width, vault = self.deck.half_width, self._arches(arch_span)
        for side in (1, -1):
            self._wall(side, self.outside, vault, 0.0)
            self._wall(side, self.outside, 0.0, STONE_PARAPET, parapet=True)
            self._wall(side, half_width + 0.12, 0.0, STONE_PARAPET, outwards=False, parapet=True)
        self._underside(self.outside, vault, 2.0)
        for side in (1, -1):
            inner, outer = (half_width + 0.07, STONE_PARAPET), (self.outside + 0.05, STONE_PARAPET)
            self._flat("kerb", side, inner, outer, 0.2, self.parapet[side])

    def _arches(self, arch_span):
        """Height of the underside, from the road (negative)."""
        n = self.count
        arches = max(1, int(round(self.length / arch_span)))
        span = self.length / arches
        x = (self.done % span) / span if arches > 1 else self.done / max(self.length, 0.1)  # 0 to 1 under each arch
        x = np.where(np.arange(n) == n - 1, 1.0, x)
        foot = np.minimum(self.height + 0.5, max(14.0, arch_span * 0.6))
        rise = np.clip(np.minimum(span * 0.42, foot - 1.1), 0.3, None)
        vault = -(1.1 + rise * (1 - np.sqrt(np.clip(1 - (2 * x - 1) ** 2, 0, 1))))
        pier = np.abs(2 * x - 1) > 0.82
        return np.where(pier | (x <= 0.01) | (x >= 0.99), -foot, vault)

    def build_concrete(self):
        beam = float(np.clip(self.length / 22, 0.55, 1.5))
        if self.over_road.any():
            axis, altitude = self.deck.axis[self.over_road], self.deck.altitude[self.over_road]
            beam = float(np.clip((altitude - self.others.altitude(*axis.T)).min() - CLEARANCE, 0.3, beam))
        for side in (1, -1):
            self._deck_edge(side, beam)
            self._railing(side)
        self._underside(self.deck.half_width * BEAM, -SLAB - beam, 1.5)
        piers = int(self.length // BETWEEN_PIERS)
        for n in range(1, piers + 1):
            self._pier(self.length * n / (piers + 1), beam)

    def _deck_edge(self, side, beam):
        half_width = self.deck.half_width
        self._wall(side, self.outside, -SLAB, -0.04, parapet=True)
        self._wall(side, self.outside, -0.04, KERB, parapet=True)
        self._wall(side, half_width + 0.06, 0.0, KERB, outwards=False, parapet=True)
        self._wall(side, half_width * BEAM, -SLAB - beam, -SLAB)
        self._flat("kerb", side, (half_width + 0.06, KERB), (self.outside, KERB), 0.2, self.parapet[side])
        # underside of the slab: seen from below, hence from the outside inwards
        self._flat(self.material, side, (self.outside, -SLAB), (half_width * BEAM, -SLAB), 0.3, self.all_along)

    def _railing(self, side):
        half_width = self.deck.half_width
        for height in RAILS:
            for offset, outwards in ((0.29, True), (0.27, False)):
                low, high = (self._line(side * (half_width + offset), h) for h in (height, height + 0.06))
                left, right = (low, high) if (side > 0) == outwards else (high, low)
                ribbon(self.facets, "steel", Edge(left, 0.0), Edge(right, 0.1), self.done / 4, self.parapet[side])
        for d in np.arange(0.3, self.length, BETWEEN_POSTS):
            k = min(np.searchsorted(self.done, d), self.count - 1)
            if self.closed[side][k]:
                place, road = self._at(d)
                post = place + self.left[k] * side * (half_width + 0.28)
                box(self.facets, "steel", post, self.tangent[k], 0.03, 0.03, road + 0.2, road + 1.08)

    def _at(self, d):
        """Point of the axis d metres from the start, and altitude of the road there."""
        place = np.array([np.interp(d, self.done, self.deck.axis[:, k]) for k in (0, 1)])
        return place, np.interp(d, self.done, self.deck.altitude)

    def _pier(self, wanted, beam):
        """Pier with two columns `wanted` metres from the start, unless it would stand on a road or in the ground."""
        for shift in PIER_SHIFTS:
            d = wanted + shift
            k = int(np.clip(np.searchsorted(self.done, d), 0, self.count - 1))
            if not self._stands_on_road(k):
                break
        else:
            return
        along, across, half_width, ground = self.tangent[k], self.left[k], self.deck.half_width, self.deck.ground[k]
        centre, road = self._at(d)
        top = road - SLAB - beam
        if top - ground > 1.5:
            box(self.facets, self.material, centre, along, 0.6, half_width * 0.8, top - 0.7, top)
            for offset in (-0.5, 0.5):
                column = centre + across * offset * half_width
                box(self.facets, self.material, column, along, 0.45, 0.55, ground - 2, top - 0.7)

    def _stands_on_road(self, k):
        axis, along, across = self.deck.axis[k], self.tangent[k], self.left[k]
        footing = [
            axis + across * a * self.deck.half_width + along * b
            for a in (-0.8, -0.5, 0, 0.5, 0.8)
            for b in (-1.6, 0, 1.6)
        ]
        return self.others.below(np.array(footing), self.deck.altitude[k]).any()

    def build_abutments(self):
        for k, outwards in ((0, -1), (self.count - 1, 1)):
            along, across, road = self.tangent[k], self.left[k], self.deck.altitude[k]
            centre = self.deck.axis[k] + along * outwards * 0.7
            wall = np.array([centre + across * a * self.outside for a in (-1, -0.5, 0, 0.5, 1)])
            if not self.others.below(wall, road).any():
                depth = min(self.height[k] + 1.5, 12.0)
                box(self.facets, self.material, centre, along, 0.8, self.outside - 0.02, road - depth, road - 0.4)
