"""Zebra crossings recorded in OpenStreetMap: bands painted on the road, and their signs along the route."""

import numpy as np
from scipy.spatial import cKDTree

from workshop.shapes.polylines import distances_along
from workshop.signs.markings import ZEBRA
from workshop.signs.site import widened

BETWEEN_BANDS = 1.0  # m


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
        for points in _bands(route.axis[k], route.tangent[k], route.left[k], offsets, 1.5):
            paint.line(points, altitude, ZEBRA)
        if not has_lights:
            for heading in traits.headings(k):
                roadside.plant("zebra_crossing", k - heading, heading)
            if traits.rural[k]:
                for heading in traits.headings(k):
                    roadside.plant("pedestrian", k - heading * 33, heading)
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
        for points in _bands(street.points[k, :2], street.tangent[k], street.left[k], offsets, 1.4):
            paint.line(points, street_height(points, np.full(3, street.altitude[k])), ZEBRA)
    return len(painted)
