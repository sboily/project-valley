"""Zebra crossings recorded in OpenStreetMap: bands painted on the road, and their signs along the route."""

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download.briancon import STREETS
from workshop.shapes.polylines import distances_along, to_the_left
from workshop.signs.markings import ZEBRA
from workshop.signs.site import widened

BETWEEN_BANDS = 1.0  # m
BEHIND_STOP = 2.9  # from the end of a street to the middle of the crossing that follows its stop line (m)
FROM_EDGE = 5.0  # from the route to a crossing recorded beside it, at most (m)
AT_MOUTH = 9.0  # from a crossing recorded along the edge of the route to the end of its street (m)


def _bands(place, tangent, left, offsets, half_length):
    """Three points along each band, parallel to the road; offsets: of the bands from the axis."""
    along = np.array([-half_length, 0, half_length])[:, None]
    for offset in offsets:
        yield place + left * offset + tangent * along


def cross_route(roadside, paint, crossings):
    """Returns the number of crossings painted on the route. crossings: [MappedSign]."""
    traits, route = roadside.traits, roadside.traits.route
    near_roundabout = widened(route.in_roundabout, 5)
    distance, ranks = route.axis_tree.query(np.array([crossing.place for crossing in crossings]))
    lights = ["signals" in crossing.tags.get("crossing", "") for crossing in crossings]
    islands = shapely.union_all([island.outline for island in route.islands])
    count, last = 0, -99
    for away, k, has_lights in sorted(zip(distance, ranks, lights, strict=True), key=lambda found: found[1]):
        half_width = route.half_width[k]
        if away > half_width + 1.0 or (k - last) * route.step < 9 or not 3 < k < traits.count - 3:
            continue
        around = slice(k - 1, k + 2)
        between_streets = (traits.street_beside[1][around] & traits.street_beside[-1][around]).any()
        if traits.on_structure[k] or near_roundabout[k] or between_streets:
            continue
        last = k
        count += 1
        slope = route.altitude[k + 1] - route.altitude[k - 1]
        altitude = route.altitude[k] + np.array([-1.5, 0, 1.5]) * slope / (2 * route.step)
        offsets = np.arange(-half_width + 0.55, half_width - 0.4, BETWEEN_BANDS)
        on_island = shapely.contains_xy(islands, *(route.axis[k] + route.left[k] * offsets[:, None]).T)
        for points in _bands(route.axis[k], route.tangent[k], route.left[k], offsets[~on_island], 1.5):
            paint.line(points, altitude, ZEBRA)
        if not has_lights:
            for heading in traits.headings(k):
                roadside.plant("zebra_crossing", k - heading, heading)
            if traits.rural[k]:
                for heading in traits.headings(k):
                    roadside.plant("pedestrian", k - heading * 33, heading)
    return count


def cross_mouths(scenery, paint, crossings, street_ends):
    """The crossings that carry the pavements of the route across a street, behind its stop line. Only beside painted
    medians, where they were checked on the aerial photo. Returns their number.
    """
    route = scenery.route
    distance, ranks = route.axis_tree.query(np.array([crossing.place for crossing in crossings]))
    from_edge = distance - route.half_width[ranks]
    beside_route = (from_edge > 0) & (from_edge < FROM_EDGE)
    ends = [end for pair in street_ends for end in pair if end.on_route and end.leaves_junction]
    mouths = np.array([end.at(end.setback)[0] for end in ends])
    count = 0
    for i in np.flatnonzero(beside_route & (route.half_median[ranks] > 0)):
        away = np.hypot(*(mouths - crossings[i].place).T)
        end, half_width = ends[away.argmin()], ends[away.argmin()].street.half_width
        if away.min() > AT_MOUTH:
            continue
        place, tangent, altitude = end.at(end.setback + BEHIND_STOP)
        offsets = np.arange(-half_width + 0.5, half_width - 0.35, BETWEEN_BANDS)
        for points in _bands(place, tangent, to_the_left(tangent[None])[0], offsets, 1.2):
            paint.line(points, scenery.street_height(points, np.full(3, altitude)), ZEBRA)
        count += 1
    return count


def cross_streets(scenery, paint, crossings, street_ends):
    """Returns the number of crossings painted on the streets."""
    route, street_height = scenery.route, scenery.street_height
    streets = route.streets
    places = np.array([crossing.place for crossing in crossings])
    from_route, ranks = route.axis_tree.query(places)
    owner = np.repeat(np.arange(len(streets)), [len(street.points) for street in streets])
    tree = cKDTree(np.vstack([street.points[:, :2] for street in streets]))
    from_street, nearest = tree.query(places)
    painted = []
    for i, place in enumerate(places):
        rank = owner[nearest[i]]
        street, (start, end) = streets[rank], street_ends[rank]
        if from_street[i] > street.half_width + 0.5 or from_route[i] < route.half_width[ranks[i]] + 3:
            continue
        if street.level or street.roundabout or street.private:
            continue
        if any(np.hypot(*(place - other)) < 5 for other in painted[-60:]):
            continue
        k = np.hypot(*(street.points[:, :2] - place).T).argmin()
        along = distances_along(street.points)
        if along[k] < start.setback + 1.8 or along[k] > along[-1] - end.setback - 1.8:
            continue
        painted.append(place)
        offsets = np.arange(-street.half_width + 0.5, street.half_width - 0.35, BETWEEN_BANDS)
        if shapely.contains_xy(STREETS, *street.points[k, :2]):
            # Use the same snapped position for the two ramps and the marking.
            side = street.left[k] * street.half_width
            scenery.surfaces.landings.append(street.points[k, :2] + np.array([-side, side]))
            offsets -= offsets.mean()
        for points in _bands(street.points[k, :2], street.tangent[k], street.left[k], offsets, 1.4):
            paint.line(points, street_height(points, np.full(3, street.altitude[k])), ZEBRA)
    return len(painted)
