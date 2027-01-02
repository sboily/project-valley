"""The route and the streets around it: line, profile, structures, and the ground reshaped by all that.

The route follows the segments of BD TOPO nearest to the computed itinerary, and so does the branch if one is built. The
other segments nearby become the streets.
"""

from dataclasses import dataclass, fields

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download import corridor
from workshop.download.briancon import STREETS
from workshop.frame import STEP, TILE
from workshop.geometry import route_line, route_profile, route_tags
from workshop.geometry.earthworks import Earthworks
from workshop.paths import BRANCH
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
    itinerary, *branches = corridor.axes()
    path = graph.find_route(segments, places, itinerary)
    stretches = [_follow(relief, ways, segments, path, roundabouts, False, say)]
    arm = None
    for branch in branches:
        whole = graph.find_route(segments, places, branch)
        path = graph.leave_junction(segments, whole)
        arm = _arm_of_roundabout(segments, whole[: len(whole) - len(path)], roundabouts)
        stretches.append(_follow(relief, ways, segments, path, [], True, say))
    route = _assemble(stretches, (segments, places, roundabouts))
    route.arm = arm
    route.kerbs = np.zeros(len(route.axis), bool)
    route.islands = medians.find_islands(route)
    _describe(route, say)
    galleries, fill = (np.concatenate(values) for values in zip(*(s.earthworks() for s in stretches), strict=True))
    earthworks = Earthworks(relief, route, galleries, fill)
    followed = {n for stretch in stretches for n, _ in stretch.path}
    followed = followed.union(*(median.segments for median in route.medians))
    route.ends_of_branch = {node for stretch in stretches[1:] for node in graph.ends_of(segments, stretch.path)}
    _add_streets(route, followed, earthworks, villages, say)
    route.ground_along_road, route.ground = earthworks.along_route, earthworks.ground
    route.tunnel_relief = TunnelRelief(route)
    route.dam = Dam(route, relief, TILE)
    return route


def _arm_of_roundabout(segments, path, roundabouts):
    """The line of these segments, where a branch leaves the route, if they start on a roundabout."""
    if not any(graph.ends_of(segments, path)[0] in roundabout.nodes for roundabout in roundabouts):
        return None
    lines = [segments[n].points[::direction, :2] for n, direction in path]
    return np.vstack([lines[0], *(line[1:] for line in lines[1:])])


@dataclass
class _Stretch:
    """The route itself, or the branch, before they are put one after the other."""

    path: list  # segments followed: see graph.find_route
    line: route_line.RouteLine
    section: route_line.CrossSection
    tags: route_tags.RouteTags
    profile: route_profile.Profile
    medians: list
    half_median: np.ndarray
    splitter_islands: list

    def earthworks(self):
        return self.profile.in_gallery, self.profile.fill()


def _follow(relief, ways, segments, path, roundabouts, mountain_pass, say):
    """What is known along these segments. roundabouts: those that this road may meet."""
    line = route_line.draw_line(segments, path, mountain_pass)
    found = []
    if roundabouts:  # neither roundabouts nor medians along a branch
        axis, found = medians.bring_together(segments, path, line)
        line = route_line.moved_to(axis, line)
    narrowest = route_line.NARROW_ROADS.get(BRANCH) if mountain_pass else None
    section = route_line.cross_section(segments, line, narrowest or route_line.NARROWEST)
    half_median = medians.widen(section, found)
    section.half_width = route_line.paved_half_width(section.full_width)
    if mountain_pass:
        route_line.widen_hairpins(line, section)
    islands = route_line.cross_roundabouts(line, section, roundabouts)
    tags = route_tags.read_along(line, ways)
    say(
        f"route: {len(path)} IGN segments, median distance to the OSM ways {np.median(tags.distance):.2f} m, "
        f"99th percentile {np.percentile(tags.distance, 99):.1f} m"
    )
    profile = route_profile.draw_profile(relief, segments, path, line, tags, say)
    return _Stretch(path, line, section, tags, profile, found, half_median, islands)


def _end_to_end(kind, parts):
    """One object of this kind, whose arrays are those of the parts put one after the other."""
    values = {field.name: [getattr(part, field.name) for part in parts] for field in fields(kind)}
    return {name: np.concatenate(lists) for name, lists in values.items() if isinstance(lists[0], np.ndarray)}


def _assemble(stretches, network):
    """The route before its streets. network: segments of BD TOPO, places of their nodes, roundabouts."""
    segments, places, roundabouts = network
    starts = np.cumsum([0, *(len(s.line.axis) for s in stretches)])[:-1].tolist()
    line = route_line.RouteLine(**_end_to_end(route_line.RouteLine, [s.line for s in stretches]), tree=None)
    section = route_line.CrossSection(**_end_to_end(route_line.CrossSection, [s.section for s in stretches]))
    tunnels = [
        tunnel._replace(start=tunnel.start + start, end=tunnel.end + start)
        for start, stretch in zip(starts, stretches, strict=True)
        for tunnel in stretch.profile.tunnels
    ]
    profile = route_profile.Profile(
        **_end_to_end(route_profile.Profile, [s.profile for s in stretches]), tunnels=tunnels
    )
    speed_limit = np.concatenate([s.tags.speed_limits() for s in stretches])
    return Route(
        step=STEP,
        axis=line.axis,
        tangent=line.tangent,
        left=line.left,
        axis_tree=cKDTree(line.axis),
        starts=tuple(starts),
        medians=stretches[0].medians,
        half_median=np.concatenate([s.half_median for s in stretches]),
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
        names=[name for s in stretches for name in s.tags.names],
        refs=[ref for s in stretches for ref in s.tags.refs],
        numbers=[segments[n].number for n in line.segment],
        segments=segments,
        node_places=places,
        roundabouts=roundabouts,
        splitter_islands=[island for s in stretches for island in s.splitter_islands],
    )


def _describe(route, say):
    altitude = route.altitude
    slope = max(np.abs(np.gradient(altitude[stretch], STEP)).max() for stretch in route.stretches())
    say(
        f"road: {len(altitude) * STEP / 1000:.1f} km, altitude {altitude.min():.0f} to {altitude.max():.0f} m, "
        f"steepest slope {100 * slope:.1f} %, {len(route.tunnels)} tunnels, "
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
    # In Briançon the surveyed arms meet the ring directly. Their corners are
    # rounded with the surrounding block. A standard 17 m flare and a raised
    # wedge here would run through the zebra crossings and side entrances.
    if shapely.contains_xy(STREETS, *roundabout.centre):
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
