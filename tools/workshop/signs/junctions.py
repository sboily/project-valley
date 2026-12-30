"""Junctions: traffic lights, stops and give-ways at the end of the streets, crossroads and directions along the route.

The stops, give-ways and traffic lights come from OpenStreetMap; where nothing is recorded, the usual rules apply
(priority to the main road, give-way at roundabouts…).
"""

from collections import defaultdict

import numpy as np
from scipy.spatial import cKDTree

from workshop.road.model import TrafficLight
from workshop.signs import panels
from workshop.signs.markings import GIVE_WAY, STOP, TRAFFIC_LIGHT
from workshop.signs.site import INWARD, OUTWARD, widened

ON_ROUTE, ON_STREET = 0, 1  # groups of lights that are green in turn
ROUNDABOUT, LIGHT, STOP_SIGN, YIELD = "circular", "traffic_light", "stop", "yield"

TUNNEL_OF_GALIBIER = 7.64  # where it leaves the climb of the pass (km)
DESTINATIONS = {
    "D526a": ["ALLEMOND", "Col du Glandon"],
    "D526b": ["COL D'ORNON", "Valbonnais"],
    "D530": ["LA BÉRARDE", "Vénosc"],
    "D220": ["MONT-DE-LANS", "Bons"],
    "D211A": ["AURIS"],
    "D213": ["LES DEUX ALPES"],
    "D25": ["MIZOËN", "Besse", "Clavans"],
    "D33": ["LES TERRASSES", "Le Chazelet"],
    "D902": ["VALLOIRE", "Col du Galibier"],
    "D902t": ["VALLOIRE", "Tunnel du Galibier"],
    "D234": ["SAINT-CHAFFREY", "Col du Granon"],
    "D64": ["CHAMPAGNIER"],
    "N85": ["GAP", "La Mure"],
    "D211": ["L'ALPE D'HUEZ"],
    "D1091B": ["LE BOURG-D'OISANS", "Centre"],
    "D1091A": ["SÉCHILIENNE", "Centre"],
    "D524": ["URIAGE"],
}


def _phase(rank):
    """Offset of the cycle of a junction, 0 to 1."""
    return (rank % 97) / 97


class TrafficLights:
    """Lights recorded in OpenStreetMap, near the junctions of the route."""

    REACH = 45  # beyond, a light does not belong to a junction but to a crossing (m)
    APART = 22  # shortest distance between two lights for the same drivers (m)

    def __init__(self, traits, mapped):
        """mapped: [MappedSign]"""
        self.traits = traits
        self.places = np.array([sign.place for sign in mapped])
        self.tree = cKDTree(self.places) if mapped else None
        route = traits.route
        nodes = route.axis_tree.query(np.array([route.node_places[node] for node in route.axis_nodes]))[1]
        self.junctions = np.array([k for k in np.sort(nodes) if traits.street_joins(k, 3)])

    def _nearest_junction(self, rank):
        return self.junctions[np.abs(self.junctions - rank).argmin()] if len(self.junctions) else -99

    def phase_near(self, rank):
        return _phase(self._nearest_junction(rank)) if len(self.junctions) else 0.0

    def near(self, place):
        return self.tree is not None and self.tree.query(place)[0] < 17

    def _stop_rank(self, rank, junction, heading):
        """Where the drivers stop: before the junction, and not in the middle of the street that joins there."""
        traits = self.traits
        if abs(rank - junction) * traits.route.step >= self.REACH:
            return traits.clamp(rank - heading)
        stop = traits.clamp(min(rank, junction - 3) if heading == OUTWARD else max(rank, junction + 3))
        while traits.street_joins(stop, 0) and 0 < stop < traits.count - 1 and abs(stop - junction) < 8:
            stop = traits.clamp(stop - heading)
        return stop

    def place_on_route(self, posts, paint):
        """Posts and stop lines on the route; notes the lights in route.traffic_lights."""
        traits, route = self.traits, self.traits.route
        route.traffic_lights = []
        if self.tree is None:
            return
        stops = {OUTWARD: [], INWARD: []}
        distance, ranks = route.axis_tree.query(self.places)
        for away, rank in sorted(zip(distance, ranks, strict=True), key=lambda light: light[1]):
            if away > route.half_width[rank] + 2.5 or traits.on_structure[rank]:
                continue
            junction = self._nearest_junction(rank)
            at_junction = abs(rank - junction) * route.step < self.REACH
            phase = _phase(junction if at_junction else rank)
            for heading in traits.headings(rank):
                if at_junction and heading * (rank - junction) > 2:
                    continue  # past the junction: this light is for the others
                stop = self._stop_rank(rank, junction, heading)
                if any(abs(stop - other) * route.step < self.APART for other in stops[heading]):
                    continue
                stops[heading].append(stop)
                route.traffic_lights.append(TrafficLight(int(stop), heading, phase))
                self._equip_stop(posts, paint, stop, heading, phase)

    def _equip_stop(self, posts, paint, stop, heading, phase):
        traits, route = self.traits, self.traits.route
        altitude, half_road = route.altitude[stop], route.full_width[stop] / 2
        post = traits.right_side(stop, heading, 0.75)
        posts.plant_traffic_light(post, altitude, traits.facing(stop, heading), ON_ROUTE, phase)
        across = np.linspace(0.12 if traits.two_way[stop] else half_road, -half_road, 5)[:, None]
        stop_line = route.axis[stop] + route.tangent[stop] * heading * 1.2 - route.left[stop] * heading * -across
        paint.line(stop_line, altitude, TRAFFIC_LIGHT)


class StreetMouths:
    """What waits for the drivers at the end of each street."""

    def __init__(self, scenery, posts, paint, lights, mapped):
        """mapped: {kind: [MappedSign]}"""
        self.route = scenery.route
        self.street_height = scenery.street_height
        self.posts = posts
        self.paint = paint
        self.lights = lights
        self.trees = {
            kind: cKDTree(np.array([sign.place for sign in mapped[kind]]))
            for kind in ("stop", "give_way")
            if mapped[kind]
        }
        self.count = defaultdict(int)

    def _rule(self, end, place):
        """What the drivers who leave the street must do; None if there is no sign."""
        if end.on_roundabout:
            return ROUNDABOUT
        if self.lights.near(place):
            return LIGHT
        distance, kind = min(((tree.query(place)[0], kind) for kind, tree in self.trees.items()), default=(99, None))
        if distance < 13:
            return STOP_SIGN if kind == "stop" else YIELD
        street = end.street
        others = sorted(other.importance for other in end.others)
        gives_way = end.on_route or (len(others) >= 2 and others[1] < street.importance)
        if not gives_way or street.private or street.importance >= 6 or len(street.points) < 7:
            return None
        if street.importance == 5 and not street.one_way:
            draw = np.random.default_rng(int(place[0] * 10) ^ int(place[1] * 7)).random()
            return STOP_SIGN if draw < 0.4 else YIELD
        return YIELD

    def _paint_line(self, end, place, tangent, altitude, rule):
        street = end.street
        right = np.array([tangent[1], -tangent[0]])
        first = 0.0 if not street.one_way and street.full_width >= 3.4 else -street.full_width / 2
        line = place + right * np.linspace(first, street.full_width / 2 + 0.1, 5)[:, None]
        style = {STOP_SIGN: STOP, LIGHT: TRAFFIC_LIGHT}.get(rule, GIVE_WAY)
        self.paint.line(line, self.street_height(line, np.full(5, altitude)), style)

    def equip(self, end):
        street, route = end.street, self.route
        leaves_only = street.one_way and end.at_start
        mere_link = end.degree < 3 and not end.on_route
        if leaves_only or end.setback < 2 or not end.leaves_junction or mere_link:
            return
        place, tangent, altitude = end.at(end.setback + 0.4)
        rule = self._rule(end, place)
        if rule is None:
            return
        self._paint_line(end, place, tangent, altitude, rule)
        self.count[rule] += 1
        rank = route.axis_tree.query(place)[1]
        place, tangent, altitude = end.at(end.setback + 1.2)
        place = place + np.array([tangent[1], -tangent[0]]) * (street.half_width + 0.75)
        if route.axis_tree.query(place)[0] < route.half_width[rank] + 0.4:
            return
        if rule == LIGHT:
            phase = self.lights.phase_near(rank)
            self.posts.plant_traffic_light(place, altitude, -tangent, ON_STREET, phase)
            return
        planted = self.posts.plant(STOP_SIGN if rule == STOP_SIGN else YIELD, place, altitude, -tangent, 2.0)
        if rule == ROUNDABOUT and planted is not None:
            self.posts.plates.hang("priority", planted, altitude, -tangent, 1.66)


def equip_street_mouths(mouths, street_ends):
    for pair in street_ends:
        if not pair[0].street.level and not pair[0].street.roundabout:
            for end in pair:
                mouths.equip(end)


def announce_crossroads(roadside, street_ends):
    """Along the route: warning of a crossroads in the country, and directions of the numbered roads."""
    traits, route = roadside.traits, roadside.traits.route
    near_roundabout = widened(route.in_roundabout, 45)
    warned, directed = [], []
    for end in (end for pair in street_ends for end in pair):
        street = end.street
        leads_here = street.one_way and not end.at_start
        if not end.on_route or street.roundabout or leads_here or street.importance > 4:
            continue
        if end.node >= len(route.node_places):
            continue
        rank = int(route.axis_tree.query(route.node_places[end.node])[1])
        if near_roundabout[rank]:
            continue
        side = np.sign((end.at(14.0)[0] - route.axis[rank]) @ route.left[rank])
        key = street.number
        if key == "D526":  # two different roads on both sides of the valley
            key = "D526a" if traits.kilometre(rank) < 45 else "D526b"
        if (
            key == "D902" and rank >= route.starts[-1] > 0
        ):  # from the climb of the pass, what is left of it is the tunnel
            key = "D902t" if abs(traits.kilometre(rank - route.starts[-1]) - TUNNEL_OF_GALIBIER) < 0.2 else ""
        for heading in traits.headings(rank):
            if traits.rural[rank] and not any(abs(rank - k) < 40 and h == heading for k, h in warned):
                roadside.plant("crossroads", rank - heading * 50, heading)
            warned.append((rank, heading))
            if key in DESTINATIONS and not any(abs(rank - k) < 100 and h == (heading, key) for k, h in directed):
                directed.append((rank, (heading, key)))
                left = side * heading > 0
                name = f"dir|{key}|{'l' if left else 'r'}"
                sign = panels.direction(roadside.plates.atlas, name, DESTINATIONS[key], street.number, left)
                roadside.plant(sign, rank - heading * 28, heading, 1.4, 2.0)
