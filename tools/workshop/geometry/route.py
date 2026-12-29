"""The route and the streets around it: line, profile, structures, and the ground reshaped by all that.

The route follows the segments of BD TOPO nearest to the computed itinerary. The other segments nearby become the
streets.
"""

import numpy as np
import shapely

from workshop.download import corridor
from workshop.frame import STEP, TILE
from workshop.geometry import route_line, route_profile, route_tags
from workshop.geometry.earthworks import Earthworks
from workshop.road import graph, medians, street_heights, topography
from workshop.road.dam import Dam
from workshop.road.model import Route
from workshop.road.tunnels.relief import TunnelRelief
from workshop.shapes.polylines import resample, runs, tangents, to_the_left

FLARED_LENGTH = 17  # of a street that joins a roundabout: number of points 1 m apart
NARROWEST_WITH_ISLAND = 4  # width of the streets that get a splitter island (m)


def build_route(relief, ways, villages, say):
    """The route and its streets. ways: roads of OpenStreetMap; villages: areas surveyed up close."""
    segments, places = topography.read_segments(villages.walled_town)
    roundabouts = graph.find_roundabouts(segments)
    path = graph.find_route(segments, places, corridor.axis())
    line = route_line.draw_line(segments, path)
    axis, found = medians.bring_together(segments, path, line)
    line = route_line.moved_to(axis, line)
    section = route_line.cross_section(segments, line)
    half_median = medians.widen(section, found)
    section.half_width = route_line.paved_half_width(section.full_width)
    islands = route_line.cross_roundabouts(line, section, roundabouts)
    tags = route_tags.read_along(line, ways)
    say(
        f"route: {len(path)} IGN segments, median distance to the OSM ways {np.median(tags.distance):.2f} m, "
        f"99th percentile {np.percentile(tags.distance, 99):.1f} m"
    )
    profile = route_profile.draw_profile(relief, segments, path, line, tags, say)
    route = _assemble(line, section, tags, profile, (segments, places, roundabouts, islands))
    route.medians, route.half_median = found, half_median
    route.kerbs = np.zeros(len(route.axis), bool)
    route.islands = medians.find_islands(route)
    _describe(route, say)
    earthworks = Earthworks(relief, route, profile.in_gallery, profile.fill())
    followed = {n for n, _ in path}.union(*(median.segments for median in found))
    _add_streets(route, followed, earthworks, villages, say)
    route.ground_along_road, route.ground = earthworks.along_route, earthworks.ground
    route.tunnel_relief = TunnelRelief(route)
    route.dam = Dam(route, relief, TILE)
    return route


def _assemble(line, section, tags, profile, network):
    """The route before its streets. network: segments of BD TOPO, places of their nodes, roundabouts, islands."""
    segments, places, roundabouts, islands = network
    speed_limit = tags.speed_limits()
    return Route(
        step=STEP,
        axis=line.axis,
        tangent=line.tangent,
        left=line.left,
        axis_tree=line.tree,
        half_width=section.half_width,
        full_width=section.full_width,
        lanes=section.lanes,
        one_way=section.one_way,
        in_roundabout=section.in_roundabout,
        altitude=profile.altitude,
        in_tunnel=profile.in_tunnel,
        in_closed_tunnel=profile.in_closed_tunnel,
        on_bridge=profile.on_bridge,
        at_grade=profile.at_grade,
        tunnels=profile.tunnels,
        speed_limit=speed_limit,
        speed=np.where(section.in_roundabout, 50, speed_limit),
        names=tags.names,
        refs=tags.refs,
        numbers=[segments[n].number for n in line.segment],
        segments=segments,
        node_places=places,
        roundabouts=roundabouts,
        splitter_islands=islands,
    )


def _describe(route, say):
    altitude = route.altitude
    say(
        f"road: {len(altitude) * STEP / 1000:.1f} km, altitude {altitude.min():.0f} to {altitude.max():.0f} m, "
        f"steepest slope {100 * np.abs(np.gradient(altitude, STEP)).max():.1f} %, {len(route.tunnels)} tunnels, "
        f"{len(runs(route.on_bridge))} bridges, {sum(r.on_route for r in route.roundabouts)} roundabouts on the route"
    )
    for tunnel in route.tunnels:
        say(
            f"   tunnel km {tunnel.start * STEP / 1000:.1f} : {(tunnel.end - tunnel.start) * STEP:.0f} m  {tunnel.name}"
        )


def _add_streets(route, followed, earthworks, villages, say):
    """Streets around the route: line, then altitude. followed: segments of the route."""
    streets, route.node_degree = graph.join_streets(route.segments, followed, route.axis_tree, villages.walled_town)
    route.axis_nodes = {node for n in followed for node in (route.segments[n].start, route.segments[n].end)}
    moved, left_out = villages.make_room(route.axis, route.left, route.half_width)
    say(
        f"villages: {moved} buildings moved a few decimetres off the road, {left_out} left out, "
        f"{villages.narrow_alleys(streets)} alleys narrowed"
    )
    for roundabout in route.roundabouts:
        for street in streets:
            _join_roundabout(route, roundabout, street)
    route.ramparts = earthworks.relief.ramparts = villages.raise_ramparts(route, streets, say)
    ground = earthworks.along_route
    street_heights.level_streets(streets, route, ground, route.axis_nodes)
    if route.ramparts:
        route.ramparts.find_gate_altitudes()
    route.streets = street_heights.lay_ramps_on_ground(streets, ground)
    squares = street_heights.square_points(villages.town_squares, ground)
    route.street_height = street_heights.StreetHeight(route.streets, route, squares)
    slopes = [np.abs(np.gradient(s.altitude, graph.STREET_STEP)) for s in route.streets if len(s.altitude) > 3]
    say(
        f"streets: {len(route.streets)}, "
        f"{sum(len(s.points) for s in route.streets) * graph.STREET_STEP / 1000:.0f} km; "
        f"99th percentile slope {100 * np.percentile(np.concatenate(slopes), 99):.0f} %"
    )


def _join_roundabout(route, roundabout, street):
    """Same flares as on the route, and same splitter islands, at the ends of a street that join a roundabout."""
    if street.roundabout or street.one_way or street.level or street.private:
        return
    for node, line in ((street.start, street.points), (street.end, street.points[::-1])):
        if node not in roundabout.nodes or len(line) < 7:
            continue
        line = resample(line[:, :2], 1.0)
        edge = roundabout.radius + roundabout.full_width / 2
        line = line[np.hypot(*(line - roundabout.centre).T) > edge - 0.5][:FLARED_LENGTH]
        if len(line) < FLARED_LENGTH - 1:
            continue
        left = to_the_left(tangents(line))
        route.flares.append(_tapered(line, left, street.half_width + np.linspace(1.5, 0, len(line))).buffer(0))
        if street.full_width >= NARROWEST_WITH_ISLAND:
            island = slice(2, 12, 3)
            half = np.linspace(0.85, 0.28, len(line[island]))
            route.splitter_islands.append(_tapered(line[island], left[island], half))


def _tapered(line, left, half_width):
    """Surface around a line, half_width metres on each side of each point."""
    offset = left * half_width[:, None]
    return shapely.Polygon(np.vstack([line + offset, (line - offset)[::-1]]))
