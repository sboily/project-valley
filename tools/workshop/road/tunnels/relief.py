"""Relief above the tunnels and around their portals, where the laser survey says nothing of the vault."""

from typing import NamedTuple

import numpy as np

from workshop.road.structure import Structure
from workshop.road.tunnels.shape import GALLERY, OVERHANG, VAULT_HEIGHT

NOWHERE = -1e9  # altitude of the cover where there is no tunnel
FROM_STREETS = 3.0  # the streets keep their level up to this distance (m)


class TunnelEnd(NamedTuple):
    """The axis under a portal wall."""

    place: np.ndarray
    inwards: np.ndarray  # unit vector towards the mountain
    left: np.ndarray
    altitude: float
    half_width: float  # of the road

    def frame(self, points):
        """Distance inside the mountain, and distance to the axis, of each point."""
        away = points - self.place
        return away @ self.inwards, np.abs(away @ self.left)


class TunnelRelief:
    def __init__(self, route):
        self.route = route
        self.tunnels = [tunnel for tunnel in route.tunnels if tunnel.look != GALLERY]
        self.ends = []
        for tunnel in self.tunnels:
            structure = Structure(route, None, 1.0, tunnel.start, tunnel.end)
            for along, inwards in ((structure.start - OVERHANG, 1), (structure.end + OVERHANG, -1)):
                frame = structure.frame(along)
                self.ends.append(
                    TunnelEnd(
                        frame.place,
                        frame.tangent * inwards,
                        frame.left,
                        float(frame.altitude),
                        float(frame.half_width),
                    )
                )

    def cover(self, x, y, altitude, from_streets):
        """At least one metre of earth on the vault, sloping on the sides, and a cliff from the top of the portals.

        altitude: that of the terrain at each point; from_streets: distance to the nearest street (m).
        """
        route = self.route
        points = np.c_[x, y]
        distance, k = route.axis_tree.query(points, distance_upper_bound=26)
        above = np.isfinite(distance)
        above[above] = route.in_closed_tunnel[k[above]]
        above &= from_streets > FROM_STREETS
        if not above.any():
            return altitude
        altitude = altitude.copy()
        cover = np.full(len(altitude), NOWHERE)
        k = k[above]
        beside = np.maximum(distance[above] - route.half_width[k] - 2.4, 0)
        cover[above] = route.altitude[k] + VAULT_HEIGHT + 1.2 - beside * 1.05
        for end in self.ends:
            near = np.flatnonzero(np.hypot(x - end.place[0], y - end.place[1]) < 45)
            if len(near):
                self._shape_portal(end, points, near, altitude, cover, from_streets[near] > FROM_STREETS)
        return np.maximum(altitude, cover)

    @staticmethod
    def _shape_portal(end, points, near, altitude, cover, free):
        """Clears the front of the portal and brings the slope down to its coping. near: ranks of the points around."""
        inside, beside = end.frame(points[near])
        cover[near[(inside < 0.4) & (inside > -30)]] = NOWHERE
        slope = (inside > 0.4) & (inside < 14) & (beside < end.half_width + 5.0) & free
        highest = end.altitude + VAULT_HEIGHT + 2.2 + 7.0 * np.maximum(inside[slope] - 0.6, 0)
        altitude[near[slope]] = np.minimum(altitude[near[slope]], highest)
        block = (inside > 0.4) & (inside < 7.0) & (beside < end.half_width + 4.5) & free
        cover[near[block]] = end.altitude + VAULT_HEIGHT + 2.15

    def points(self):
        """Points imposed on the mesh of the relief around the portals and along the vaults."""
        found = []
        for end in self.ends:
            half_width = end.half_width
            offsets = np.array([0, 0.35, 0.7, 1.0]) * (half_width + 1.65)
            offsets = np.r_[offsets, half_width + 3.2, half_width + 4.6, half_width + 6.5, half_width + 9.0]
            offsets = np.r_[-offsets[:0:-1], offsets]
            outside = offsets[np.abs(offsets) > half_width + 1.6]
            edges = [side * (half_width + margin) for side in (1, -1) for margin in (0.03, 0.8)]
            for inside in (-0.05, 0.55, 1.3, 2.3, 3.8, 5.6):
                across = np.r_[outside, edges] if inside < 0 else offsets
                found.append(end.place + end.inwards * inside + end.left * across[:, None])
        route = self.route
        for tunnel in self.tunnels:
            k = np.arange(tunnel.start + 3, tunnel.end - 2)
            for side in (1, -1):
                found.append(route.axis[k] + route.left[k] * (side * (route.half_width[k] + 2.3))[:, None])
        return np.vstack(found)

    def around_portals(self, points):
        """True for the points of the ordinary grid to leave out: those of points() replace them."""
        found = np.zeros(len(points), bool)
        for end in self.ends:
            inside, beside = end.frame(points)
            found |= (inside > -1.2) & (inside < 6.8) & (beside < end.half_width + 10.0)
        return found

    def closing_facets(self, vertices, triangles):
        """True for the facets of the relief that would close an opening.

        They join the top of the vault to the ground, in front of the portal wall.
        """
        found = np.zeros(len(triangles), bool)
        ranks, inverse = np.unique(triangles, return_inverse=True)
        inverse = inverse.reshape(-1, 3)
        points, altitude = vertices[ranks, :2], vertices[ranks, 2]

        def touching(chosen, beside, reach):
            return (chosen & (beside < reach))[inverse].any(1)

        for end in self.ends:
            inside, beside = end.frame(points)
            top, edge = end.altitude + VAULT_HEIGHT - 0.5, end.half_width
            high = (inside > 0.4) & (inside < 9) & (altitude > top)
            low = (inside > -12) & (inside < 9) & (altitude < top)
            found |= touching(high, beside, edge + 1.6) & touching(low & (inside < 0.3), beside, edge + 9.0)
            found |= touching(high, beside, edge + 5.0) & touching(low, beside, edge + 1.6)
        return found
