"""What the mesh of the terrain gives way to: the route, the paved surfaces, the rivers and the streams."""

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.road.tunnels.shape import VAULT_HEIGHT
from workshop.shapes.polygons import between_lines
from workshop.shapes.polylines import runs, search_threads


def nearest(tree, places):
    """Distance and rank of the point of the tree nearest to each place."""
    return tree.query(places, workers=search_threads(places))


class Footprints:
    def __init__(self, route, paving, water, streams):
        """paving: surfaces of the streets; water: polygons of the rivers and lakes."""
        self.route = route
        islands = [island for island, _ in paving.islands]
        self.paved = _prepared(
            shapely.union_all([paving.streets_and_car_parks, paving.pavements, paving.kerbs, *islands])
        )
        self.around_paved = _prepared(self.paved.buffer(2.2, quad_segs=2))
        self.street_decks = _prepared(
            shapely.union_all(
                [
                    shapely.LineString(street.points[:, :2]).buffer(street.half_width + 0.3, cap_style="flat")
                    for street in route.streets
                    if street.level > 0
                ]
            )
        )
        self.around_decks = _prepared(self.street_decks.buffer(1.6, quad_segs=2))
        carried = route.half_width + route.footway
        self.route_decks = _prepared(
            shapely.union_all(
                [
                    between_lines(*(route.axis[a:b] + route.left[a:b] * side * carried[a:b, None] for side in (1, -1)))
                    for a, b in runs(route.on_bridge)
                ]
            )
        )
        gaps = [bridge.gap for bridge in paving.shared_bridges]
        self.between_carriageways = _prepared(shapely.union_all(gaps).buffer(0.15, quad_segs=2))
        self.water = _prepared(water)
        self.shore = _prepared(water.buffer(1.3, quad_segs=2))
        self.bank = _prepared(water.buffer(3.0, quad_segs=2))
        self.stream_tree = cKDTree(np.vstack([s.points for s in streams])) if streams else None
        self.stream_width = np.concatenate([s.half_width for s in streams]) if streams else None

    def beyond_the_ends(self, places, k, margin):
        """Beyond the start or the finish by more than `margin`: no road to cut out. k: nearest point of the route."""
        axis, tangent = self.route.axis, self.route.tangent
        beyond = np.zeros(len(places), bool)
        for stretch in self.route.stretches():
            for end, outwards in ((stretch.start, -1), (stretch.stop - 1, 1)):
                beyond |= (k == end) & (((places - axis[end]) @ tangent[end]) * outwards > margin)
        return beyond

    def under_a_bridge(self, places, k):
        """Past the last point k of the route that touches the ground, below the start of a bridge."""
        route = self.route
        ahead = ((places - route.axis[k]) * route.tangent[k]).sum(1)
        following = route.next_to(k, np.where(ahead > 0, 1, -1))
        return route.on_bridge[following]

    def off_the_route(self, places, margin):
        """More than `margin` metres away from the edge of the route, and out of its tunnels."""
        route = self.route
        distance, k = nearest(route.axis_tree, places)
        on_road = route.at_grade[k] & (distance < route.half_width[k] + margin)
        return ~(on_road | (route.in_closed_tunnel[k] & (distance < route.half_width[k] + 2)))

    def around(self, footprint, places):
        return shapely.contains_xy(footprint, *places.T)

    def near_stream(self, places, margin):
        if self.stream_tree is None:
            return np.zeros(len(places), bool)
        distance, k = nearest(self.stream_tree, places)
        return distance < self.stream_width[k] + margin

    def leave_free(self, places, altitude):
        """The points of the terrain that hinder neither the roads, nor the tunnels, nor the edge of the water."""
        route = self.route
        distance, k = nearest(route.axis_tree, places)
        half_width, road = route.half_width[k], route.altitude[k]
        on_road = route.at_grade[k] & (distance < half_width + 2.9) & ~self.beyond_the_ends(places, k, 1.5)
        in_vault = (altitude < road + VAULT_HEIGHT + 1.0) & (altitude > road - 1.5)
        in_tunnel = route.in_closed_tunnel[k] & (distance < half_width + 2) & in_vault
        beside_deck = half_width + route.footway[k] + 1.5
        on_bridge = route.on_bridge[k] & (distance < beside_deck) & (altitude > road - 1.3)
        on_bank = self.around(self.bank, places) & ~self.around(self.water, places)
        hindering = on_road | in_tunnel | on_bridge | self.around(self.around_paved, places) | on_bank
        return ~hindering & ~self.near_stream(places, 2.2), distance


def _prepared(shape):
    shapely.prepare(shape)
    return shape
