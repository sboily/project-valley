"""Lanes followed by the traffic, one per direction.

The outward lane is the right-hand lane of the route. The inward one takes the other carriageway where the directions
are separated, and the other side of the roundabouts: it is the shortest path of IGN's road network in the allowed
direction. Those of a branch that starts at a roundabout join the inward lane of the route there (ring_lanes.py).

Writes traffic.bin: two counts, then for each point (every 3 m) east, altitude, south and pace in m/s; finally the
traffic lights: two counts, then place of the stop line on the lane (m) and offset of the cycle.
"""

from dataclasses import dataclass

import numpy as np
from scipy.ndimage import gaussian_filter1d, median_filter
from scipy.spatial import cKDTree

from workshop.paths import ASSETS_OF_ROUTE
from workshop.road import ring_lanes
from workshop.road.graph import find_route
from workshop.shapes.polylines import distances_along, resample, smoothed

STEP = 3.0  # between two points of a lane, as on the route (m)
SIDEWAYS, BRAKING = 2.6, 1.6  # accelerations accepted by the drivers (m/s²)
SLOWEST, FASTEST = 4.5, 31.0  # m/s
IN_ROUNDABOUTS, ELSEWHERE = 40.0, 50.0  # speed limits, off the route (km/h)
ON_BRIDGE = 2.0  # from the points of a street bridge to the axis of a lane that follows it (m)
STOP_BEFORE = 1.2  # from the point of the route of a traffic light to its stop line (m)


@dataclass
class Lane:
    points: np.ndarray  # middle of the lane: Lambert-93 and altitude
    pace: np.ndarray  # m/s


def _curvature(points, slowest_step):
    """1/m, whatever the side. slowest_step: shortest distance between two points that is believed (m)."""
    step = np.gradient(points, axis=0)
    heading = np.unwrap(np.arctan2(step[:, 1], step[:, 0]))
    return np.abs(np.gradient(gaussian_filter1d(heading, 1.5))) / np.maximum(np.hypot(*step.T), slowest_step)


def _pace(points, limit):
    """Speed that can be held (m/s): limit (km/h), bends, and gentle braking before them."""
    curvature = _curvature(smoothed(points, 2.5), 0.3)
    in_bends = np.sqrt(SIDEWAYS / np.maximum(curvature, 1e-4))
    pace = np.clip(np.minimum(limit / 3.6 * 0.97, in_bends), SLOWEST, FASTEST)
    step = np.diff(distances_along(points))
    for i in range(len(pace) - 2, -1, -1):
        pace[i] = min(pace[i], (pace[i + 1] ** 2 + 2 * BRAKING * step[i]) ** 0.5)
    return pace


def _right_hand_lane(axis, full_width, one_way, in_roundabout, lanes, half_median):
    """Middle of the lane: at a quarter of a two-way road, in the right-hand lane of a one-way road.

    half_median: half width of what separates both directions of a two-way road (m).
    """
    tangent = np.gradient(axis, axis=0)
    tangent /= np.maximum(np.hypot(*tangent.T), 1e-6)[:, None]
    rightmost = np.where(lanes > 1, full_width / 2 - full_width / np.maximum(lanes, 1) / 2, 0.0)
    beside_median = np.where(half_median > 0, half_median / 2 + full_width / 4, 0)
    offset = np.where(one_way, rightmost, np.maximum(np.minimum(full_width / 4, 1.9), beside_median))
    offset = gaussian_filter1d(np.where(in_roundabout, 0.0, offset), 5, mode="nearest")
    return axis + np.c_[tangent[:, 1], -tangent[:, 0]] * offset[:, None]


# ---------------------------------------------------------------- inward
def _spread(mask, width, sigma):
    """Weight of 1 around the points of the mask, then down to 0."""
    return gaussian_filter1d(np.convolve(mask, np.ones(width), "same").clip(0, 1), sigma)


def _without_sharp_angles(points, in_roundabout):
    """Smooths a path of the network, less in the roundabouts, more at the sharp angles of the junctions."""
    ring = _spread(in_roundabout, 9, 4)[:, None]
    path = smoothed(points, 6) * (1 - ring) + smoothed(points, 2.2) * ring
    for sigma, tightest in ((9.5, 12.0), (14.0, 8.0)):  # second value: radius of the bends to widen (m)
        sharp = (_curvature(path, 0.2) > 1 / tightest) & (ring[:, 0] < 0.02)
        share = _spread(sharp, 55, 7)[:, None] * (1 - ring)
        path = path * (1 - share) + smoothed(points, sigma) * share
    return path


def _inward_path(route, itinerary):
    """Axis of the roads followed, every STEP metres, and segment of each point."""
    segments = list(route.segments)  # find_route adds its own to it
    pieces, owners = [], []
    for rank, direction in find_route(segments, route.node_places, itinerary[::-1]):
        piece = resample(segments[rank].points[::direction, :2], 1.0)[:-1]
        pieces.append(piece)
        owners += [segments[rank]] * len(piece)
    path = _without_sharp_angles(np.vstack(pieces), np.array([segment.roundabout for segment in owners]))
    known = distances_along(path)
    wanted = np.linspace(0, known[-1], int(known[-1] / STEP) + 1)
    axis = np.stack([np.interp(wanted, known, path[:, k]) for k in (0, 1)], 1)
    return axis, [owners[k] for k in np.clip(np.searchsorted(known, wanted), 0, len(owners) - 1)]


def _along_bridges(route, axis, on_bridge):
    """Altitude of the street bridges that a lane follows beside the route; NaN elsewhere."""
    altitude = np.full(len(axis), np.nan)
    bridges = [np.c_[street.points[:, :2], street.altitude] for street in route.streets if street.level > 0]
    if bridges and on_bridge.any():
        points = np.vstack([resample(bridge, 0.5) for bridge in bridges])
        distance, k = cKDTree(points[:, :2]).query(axis)
        found = on_bridge & (distance < ON_BRIDGE)
        altitude[found] = points[k[found], 2]
    return altitude


def _inward_altitude(route, axis, points, level):
    """Altitude of the points of the lane; level: of the segments followed, 1 on a bridge, -1 underground."""
    distance, k = route.axis_tree.query(axis)
    along = ((axis - route.axis[k]) * route.tangent[k]).sum(1)
    of_route = np.interp(k + along / STEP, np.arange(len(route.axis)), route.altitude)
    aside = distance > route.half_width[k] + 0.5
    level_with_route = ~aside | ((level != 0) & ~route.at_grade[k] & (distance < 25))
    altitude = np.where(level_with_route, of_route, route.street_height(*points.T))
    of_bridge = _along_bridges(route, axis, aside & (level > 0))
    return _without_jolts(np.where(np.isfinite(of_bridge), of_bridge, altitude))


def _without_jolts(altitude):
    """Smoothed, more where the slope is not that of a road."""
    altitude = gaussian_filter1d(altitude, 1.5, mode="nearest")
    steep = _spread(np.abs(np.gradient(altitude, STEP)) > 0.15, 13, 3)
    return altitude * (1 - steep) + gaussian_filter1d(altitude, 7, mode="nearest") * steep


def _inward_lane(route, itinerary):
    """The lane, and the points where it follows the axis of the route."""
    axis, segments = _inward_path(route, itinerary)
    one_way = np.array([segment.one_way for segment in segments]).astype(int)
    one_way = median_filter(one_way, 9, mode="nearest").astype(bool)
    in_roundabout = np.array([segment.roundabout for segment in segments])
    full_width = median_filter(np.array([segment.full_width for segment in segments]), 9, mode="nearest")
    distance, k = route.axis_tree.query(axis)
    away, tangent = axis - route.axis[k], route.tangent[k]
    beside = np.abs((away * route.left[k]).sum(1))
    along = (away * tangent).sum(1)
    on_route = (beside < 1.2) & (distance < 2.5) & ~one_way & ~route.one_way[k]
    axis = np.where(on_route[:, None], route.axis[k] + tangent * along[:, None], axis)
    elsewhere = np.where(one_way, np.maximum(full_width, 3.8), np.maximum(full_width, 5.8))
    full_width = np.where(on_route, route.full_width[k], elsewhere)
    lanes = np.where(one_way, np.clip(np.round(full_width / 3.6), 1, 3), 2).astype(int)
    half_median = np.where(on_route, route.half_median[k], 0)
    points = _right_hand_lane(axis, full_width, one_way, in_roundabout, lanes, half_median)
    altitude = _inward_altitude(route, axis, points, np.array([segment.level for segment in segments]))
    limit = np.where(in_roundabout, IN_ROUNDABOUTS, np.where(distance < 80, route.speed[k], ELSEWHERE))
    return Lane(np.c_[points, altitude], _pace(points, limit)), on_route


def find_lanes(route, itinerary, say):
    """The outward lane and the inward one. itinerary: points of the computed itinerary, from Grenoble."""
    points = _right_hand_lane(
        route.axis, route.full_width, route.one_way, route.in_roundabout, route.lanes, route.half_median
    )
    outward = Lane(np.c_[points, route.altitude], _pace(points, route.speed.astype(float)))
    inward, on_route = _inward_lane(route, itinerary)
    steepest = np.abs(np.diff(inward.points[:, 2]) / STEP).max()
    lengths = [count * STEP / 1000 for count in (len(outward.points), len(inward.points), (~on_route).sum())]
    say(
        f"traffic: outward {lengths[0]:.1f} km, inward {lengths[1]:.1f} km of which {lengths[2]:.1f} km off the route, "
        f"steepest slope inward {100 * steepest:.0f} %"
    )
    return outward, inward


def _join_roundabout(route, lanes, origin):
    """The lanes of a branch, longer at the end where it meets the route."""
    data = (ASSETS_OF_ROUTE / "traffic.bin").read_bytes()
    outward_count, inward_count = np.frombuffer(data, "<i4", 2)
    of_route = np.frombuffer(data, "<f4", 4 * inward_count, 8 + 16 * outward_count).reshape(-1, 4).astype(float)
    of_route = np.c_[of_route[:, 0] + origin[0], origin[1] - of_route[:, 2], of_route[:, 1]]
    ends = lanes[0].points[0, :2], lanes[1].points[-1, :2]
    start, end = ring_lanes.start_and_end(of_route[:, :2], route.arm, *ends, STEP)
    tree, joined = cKDTree(of_route[:, :2]), []
    for lane, before, after in zip(lanes, (start, end[:0]), (start[:0], end), strict=True):
        added = np.vstack([before, after])
        altitude = route.street_height(*added.T)
        away, k = tree.query(added)
        altitude = np.where(away < 0.01, of_route[k, 2], altitude)
        points = np.vstack([np.c_[before, altitude[: len(before)]], lane.points, np.c_[after, altitude[len(before) :]]])
        pace = np.r_[np.full(len(before), FASTEST), lane.pace, np.full(len(after), FASTEST)]
        joined.append(Lane(points, np.minimum(pace, _pace(points, np.full(len(points), IN_ROUNDABOUTS)))))
    return joined


# ---------------------------------------------------------------- traffic lights
def _lights_on_lanes(route, inward):
    """Traffic lights that each lane obeys: [(place of the stop line on the lane, phase)], outward then inward."""
    on_outward = [(light.rank * STEP + STOP_BEFORE, light.phase) for light in route.traffic_lights if light.heading > 0]
    on_inward = []
    tree = cKDTree(inward.points[:, :2])
    for rank, heading, phase in route.traffic_lights:
        if heading > 0:
            continue
        stop = route.axis[rank] - route.tangent[rank] * STOP_BEFORE
        distance, nearest = tree.query(stop + route.left[rank] * route.full_width[rank] / 4)
        if distance < 4:
            on_inward.append((nearest * STEP, phase))
    return sorted(on_outward), sorted(on_inward)


def write_traffic(route, itinerary, file, origin, say):
    """origin: of the world of the game, east and north in Lambert-93."""
    lanes = find_lanes(route, itinerary, say)
    if route.arm is not None:
        lanes = _join_roundabout(route, lanes, origin)
    east, north = origin
    content = np.array([len(lane.points) for lane in lanes], "<i4").tobytes()
    for lane in lanes:
        x, y, altitude = lane.points.T
        content += np.c_[x - east, altitude, north - y, lane.pace].astype("<f4").tobytes()
    lights = _lights_on_lanes(route, lanes[1])
    content += np.array([len(of_lane) for of_lane in lights], "<i4").tobytes()
    content += np.array([light for of_lane in lights for light in of_lane], "<f4").tobytes()
    say(f"traffic lights obeyed: {len(lights[0])} outward, {len(lights[1])} inward")
    file.write_bytes(content)
