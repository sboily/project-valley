"""What OpenStreetMap knows about the route and BD TOPO does not: speed limits, names, tunnels and bridges."""

from dataclasses import dataclass
from functools import cached_property

import numpy as np
from scipy.ndimage import median_filter
from scipy.spatial import cKDTree

from workshop.geometry import open_street_map
from workshop.shapes.polylines import resample

DRIVABLE = {
    "motorway",
    "motorway_link",
    "trunk",
    "trunk_link",
    "primary",
    "primary_link",
    "secondary",
    "secondary_link",
    "tertiary",
    "tertiary_link",
    "unclassified",
    "residential",
    "living_street",
}
SLOW = ("residential", "tertiary", "motorway_link")  # 50 km/h when nothing is written, 80 km/h elsewhere
SAME_ROAD = 14  # a way further than that from the route says nothing about its tunnels and bridges (m)


@dataclass
class RouteTags:
    """One value for each point of the route."""

    tags: list  # tags of the nearest way that goes in the same direction
    distance: np.ndarray  # to that way (m)

    @cached_property
    def names(self):
        return [t.get("tunnel:name") or t.get("name") or "" for t in self.tags]

    @cached_property
    def refs(self):
        return [t.get("ref", "") for t in self.tags]

    def marked(self, key, values):
        """Where the way, if it is really the route, has one of these values."""
        return np.array([t.get(key) in values for t in self.tags]) & ~(self.distance > SAME_ROAD)

    def speed_limits(self):
        """km/h; the isolated values are errors of matching."""
        return median_filter(np.array([_speed_limit(t) for t in self.tags]), 81, mode="nearest")


def _speed_limit(tags):
    if tags.get("maxspeed", "").isdigit():
        return int(tags["maxspeed"])
    return 50 if tags["highway"] in SLOW else 80


def read_along(line, ways):
    """Finds, for each point of the route, the way that is the nearest and has the same direction."""
    drivable = [way for way in ways.values() if way["tags"]["highway"] in DRIVABLE]
    points, directions, numbers = [], [], []
    for n, way in enumerate(drivable):
        p = resample(open_street_map.lambert93(way["geometry"]), 3.0)
        points.append(p)
        t = np.gradient(p, axis=0)
        directions.append(t / np.maximum(np.hypot(*t.T), 1e-6)[:, None])
        numbers.append(np.full(len(p), n))
    points, directions, numbers = np.vstack(points), np.vstack(directions), np.concatenate(numbers)
    distance, near = cKDTree(points).query(line.axis, 14)
    cosine = np.einsum("ijk,ik->ij", directions[near], line.tangent)
    one_way = np.array([way["tags"].get("oneway") == "yes" for way in drivable])
    cost = distance + 8 * (1 - np.where(one_way[numbers[near]], cosine, np.abs(cosine)))
    each = np.arange(len(line.axis))
    best = cost.argmin(1)
    return RouteTags([drivable[n]["tags"] for n in numbers[near][each, best]], distance[each, best])
