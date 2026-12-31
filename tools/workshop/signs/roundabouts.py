"""Signs of the roundabouts of the route: give-way, warning, advance directions, arrows of the central island."""

import math
from collections import defaultdict

import numpy as np
import shapely

from workshop.signs import panels
from workshop.signs.junctions import DESTINATIONS
from workshop.signs.markings import GIVE_WAY
from workshop.signs.site import INWARD, OUTWARD

TOWNS = [  # kilometre, name: destinations of the route itself
    (0, "GRENOBLE"),
    (17.8, "VIZILLE"),
    (26, "SÉCHILIENNE"),
    (49.8, "LE BOURG-D'OISANS"),
    (77.4, "LA GRAVE"),
    (88.1, "COL DU LAUTARET"),
    (101.2, "LE MONÊTIER-LES-BAINS"),
    (115, "BRIANÇON"),
]
BRANCHES = 4  # on an advance direction sign


def _towns_ahead(kilometre, heading):
    """The next town and the last one; the first of the two lines is the furthest outwards, the nearest inwards."""
    ahead = [name for km, name in TOWNS[::heading] if (km - kilometre) * heading > 1.5]
    lines = [ahead[0], *ahead[-1:]] if len(ahead) > 1 else ahead
    return lines[::-1] if heading == OUTWARD else lines


def _turn(place, centre, bearing):
    """Direction of a place seen from the centre, for those who arrive with this bearing.

    In degrees, 0 = straight on, positive to the right.
    """
    away = place - centre
    turn = np.arctan2(away[1], away[0]) - bearing
    return -math.degrees((turn + np.pi) % (2 * np.pi) - np.pi)


def _exits(traits, roundabout, rank, heading, ends_at_node):
    """What the advance direction sign shows. rank: entrance of the route in the roundabout."""
    route = traits.route
    bearing = np.arctan2(*(route.tangent[traits.clamp(rank - 8 * heading)] * heading)[::-1])
    centre = roundabout.centre
    way_out = roundabout.exit if heading == OUTWARD else roundabout.entry
    beyond = traits.clamp(way_out + heading * 10)
    towns = _towns_ahead(traits.kilometre(way_out), heading)
    exits = [panels.Exit(_turn(route.axis[beyond], centre, bearing), towns, route.numbers[beyond], True)]
    for end in (end for node in roundabout.nodes for end in ends_at_node[node]):
        street = end.street
        arrives_only = street.one_way and not end.at_start
        if street.roundabout or street.private or arrives_only or street.importance > 5:
            continue
        angle = _turn(end.at(12.0)[0], centre, bearing)
        if abs(angle) > 150 or any(abs(angle - other.angle) < 28 for other in exits):
            continue
        town = route.municipalities.get(street.municipality)
        destinations = DESTINATIONS.get(street.number) or ([town.upper()] if street.number and town else [])
        exits.append(panels.Exit(angle, destinations, street.number, False))
    return exits[:BRANCHES]


def _sign_entrance(roadside, paint, roundabout, rank, heading, name, ends_at_node):
    """What the drivers of the route meet when they arrive. rank: point of the axis where it touches the ring."""
    traits, route = roadside.traits, roadside.traits.route
    edge = roundabout.radius + roundabout.full_width / 2 + 0.8
    while 0 < rank < traits.count - 1 and np.hypot(*(route.axis[rank] - roundabout.centre)) < edge:
        rank -= heading
    rank = traits.clamp(rank)
    # The road may already be two-way at the advance diagram, yet still
    # divided here. The other carriageway gets its own priority line.
    if heading == OUTWARD or not route.one_way[rank]:
        half_road = route.full_width[rank] / 2
        across = np.linspace(-half_road if route.one_way[rank] else 0, half_road + 0.1, 5)[:, None]
        paint.line(route.axis[rank] - route.left[rank] * heading * across, route.altitude[rank], GIVE_WAY)
        planted = roadside.plant("yield", rank - heading, heading)
        roadside.hang_below("priority", planted, rank - heading, heading, 1.66)
    roadside.plant("roundabout", rank - heading * 50, heading)
    exits = _exits(traits, roundabout, rank, heading, ends_at_node)
    diagram = panels.roundabout_diagram(roadside.plates.atlas, name, exits)
    roadside.plant(diagram, rank - heading * 33, heading, 1.5, 2.2)


def _sign_central_island(posts, route, roundabout):
    """Arrows, and chevrons on the large ones, facing each entrance."""
    for node in roundabout.nodes:
        away = route.node_places[node] - roundabout.centre
        angle = np.arctan2(away[1], away[0])
        facing = np.array([np.cos(angle), np.sin(angle)])
        inner_edge = roundabout.radius - roundabout.full_width / 2
        place = roundabout.centre + facing * max(inner_edge - 1.6, 0.4)
        altitude = float(route.street_height(place[:1], place[1:])[0]) + 0.15
        posts.plant("turn", place, altitude, facing, 1.0)
        if roundabout.radius > 9:
            along = np.array([-facing[1], facing[0]])
            for side in (-1, 1):
                posts.plant("chevron_r", place + along * side * 1.1 - facing * 0.1, altitude, facing, 0.45)


def sign_roundabouts(roadside, paint, street_ends):
    traits, route, posts = roadside.traits, roadside.traits.route, roadside.posts
    ends_at_node = defaultdict(list)
    for end in (end for pair in street_ends for end in pair):
        ends_at_node[end.node].append(end)
    for number, roundabout in enumerate(route.roundabouts):
        if not roundabout.on_route:
            continue
        for heading, rank in ((OUTWARD, roundabout.entry), (INWARD, roundabout.exit)):
            if heading == OUTWARD or traits.two_way[traits.clamp(rank + 12)]:
                name = f"circle|{number}|{heading}"
                _sign_entrance(roadside, paint, roundabout, rank, heading, name, ends_at_node)
        _sign_central_island(posts, route, roundabout)


def sign_splitter_islands(posts, route):
    """At the head of each splitter island."""
    for island in route.splitter_islands:
        outline = shapely.get_coordinates(island)[:-1]
        half = len(outline) // 2
        foot, head = (outline[0] + outline[-1]) / 2, (outline[half - 1] + outline[half]) / 2
        facing = (head - foot) / max(np.hypot(*(head - foot)), 1e-6)
        place = head - facing * 1.0
        altitude = float(route.street_height(place[:1], place[1:])[0])
        posts.plant("island", place, altitude + 0.12, facing, 0.55)
