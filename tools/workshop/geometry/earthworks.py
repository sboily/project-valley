"""The ground of the game: the relief surveyed by IGN, reshaped by the roads, the tunnels and the dam."""

import numpy as np

from workshop.shapes.polylines import search_threads
from workshop.shapes.transitions import soft_step

FAR_FROM_STREETS = 99.0  # stands for "no street nearby" (m)
VERGE = 1.8  # around the roads: raised with them, even at the water's edge (m)
RIVER_BANK = 4.0  # over this distance, the ground raised by a road comes down to a river (m)
NEAREST, NEAREST_IN_TOWN = 3, 12  # points of the streets looked at around a place; more where walls hide some


class Earthworks:
    """Altitude of the ground anywhere, once the roads are built."""

    def __init__(self, relief, route, in_gallery, fill):
        """fill: height of the route above the relief, where the relief has to be brought to it (m)."""
        self.relief, self.route = relief, route
        self.in_gallery, self.fill = in_gallery, fill

    def along_route(self, x, y):
        """Relief adjusted to the main road only, with a lateral blend that is longer when the difference is large."""
        z = self.relief(x, y)
        route = self.route
        distance, nearest = route.axis_tree.query(np.c_[x, y], distance_upper_bound=90)
        near = np.isfinite(distance)
        k, distance = nearest[near], distance[near]
        t = np.clip((distance - route.half_width[k] - 1) / (6 + 3.5 * np.abs(self.fill[k])), 0, 1)
        raised = z[near] + self.fill[k] * (1 - soft_step(t))
        # a gallery is open towards the valley: only the slope above the road is held by its wall
        road = route.altitude[k] - 0.1
        beside_gallery = np.where(z[near] > road, np.maximum(raised, road), z[near])
        z[near] = np.where(self.in_gallery[k], beside_gallery, raised)
        return z

    def ground(self, x, y):
        """Relief adjusted to all the roads (platform, gentle banks), then earth over the tunnels, and the dam."""
        z = self.along_route(x, y)
        heights, ramparts = self.route.street_height, self.route.ramparts
        places = np.c_[x, y]
        from_edge = _to_the_streets(heights, places, NEAREST)
        if ramparts and (inside := ramparts.near(places)).any():
            from_edge[inside] = _to_the_streets(heights, places[inside], NEAREST_IN_TOWN, ramparts)
        near = from_edge < 25
        if near.any():
            road = heights(x[near], y[near])
            bank = 2.5 + 1.8 * np.abs(z[near] - road)
            z[near] = road + (z[near] - road) * soft_step((from_edge[near] - 0.8) / bank)
        self._keep_rivers(places, z, from_edge)
        z = self.route.tunnel_relief.cover(x, y, z, from_edge)
        return self.route.dam.without_wall(x, y, z)

    def _keep_rivers(self, places, z, from_streets):
        """The bank of a road stops at the water: without this, the river would vanish under it."""
        if self.relief.shore is None:
            return
        shore = self.relief(*places.T, "shore")
        near = np.flatnonzero(shore < RIVER_BANK)
        if not len(near):
            return
        shore, untouched, route = shore[near], self.relief(*places[near].T), self.route
        distance, k = route.axis_tree.query(places[near], workers=search_threads(near))
        from_route = np.where(route.at_grade[k], distance - route.half_width[k], FAR_FROM_STREETS)
        verge = (np.minimum(from_route, from_streets[near]) < VERGE) & (shore > 0)
        share = np.where(verge, 1.0, shore / RIVER_BANK)
        z[near] = np.where(z[near] > untouched, untouched + (z[near] - untouched) * share, z[near])


def _to_the_streets(heights, places, count, ramparts=None):
    """Distance from each place to the edge of the nearest street; ramparts: not those that are behind a wall."""
    distance, nearest = heights.street_tree.query(
        places, count, distance_upper_bound=40, workers=search_threads(places)
    )
    from_edge = from_street_edge(heights, distance, nearest)
    if ramparts:
        found = np.isfinite(distance)
        streets = heights.street_tree.data[nearest[found]]
        from_edge[found] += ramparts.apart(np.repeat(places, found.sum(1), 0), streets) * FAR_FROM_STREETS
    return from_edge.min(1)


def from_street_edge(heights, distance, nearest):
    """Distance to the edge of the streets, from the answer of heights.street_tree.query with an upper bound."""
    found = np.isfinite(distance)
    half_width = heights.street_half_width[np.minimum(nearest, len(heights.street_half_width) - 1)]
    return np.where(found, distance - half_width, FAR_FROM_STREETS)
