"""The lifts as BD TOPO and OpenStreetMap know them (data/ski_lifts.json, see download/ski_lifts.py)."""

import json
from dataclasses import dataclass

import numpy as np

from workshop.download.corridor import to_lambert93
from workshop.download.ski_lifts import FILE
from workshop.shapes.polylines import distances_along

GONDOLA, CABLE_CAR, CHAIRLIFT, DRAG_LIFT = "gondola", "cable_car", "chairlift", "drag_lift"
MAPPED_KINDS = dict(gondola=GONDOLA, cable_car=CABLE_CAR, chair_lift=CHAIRLIFT, platter=DRAG_LIFT, drag_lift=DRAG_LIFT)
IN_USE = "En service"
GROUND_ROPE = "Télécorde"  # a rope that one holds, at the height of the hand: nothing to see from afar
SAME_LIFT = 120  # between the ends of a lift on both maps, added up (m)
NEW_PYLON = 25  # a pylon of OpenStreetMap this far from those of BD TOPO is one more (m)
STRAIGHT = 8  # a cable can only bend on its pylons sideways by accident: below this, the survey is wrong (m)


@dataclass
class Lift:
    """pylons: x, y and altitude of the cable, from the bottom station to the top one, both included; the altitude is
    not a number where nobody knows it. duration: of the ride (s), or None."""

    name: str
    kind: str
    pylons: np.ndarray
    seats: int = 1
    capacity: float = 0  # passengers per hour, 0 when unknown
    duration: float | None = None
    summer: bool = False  # open in summer too, for walkers and mountain bikes

    @property
    def length(self):
        return distances_along(self.pylons)[-1]


def read_lifts():
    content = json.loads(FILE.read_text())
    mapped = [way for way in map(_mapped_way, content["map"]) if way]
    return sorted((lift for cable in content["topo"] if (lift := _lift(cable, mapped))), key=lambda lift: lift.name)


def _mapped_way(element):
    """Kind, tags and points of a lift of OpenStreetMap, or None."""
    tags = element.get("tags", {})
    if tags.get("aerialway") not in MAPPED_KINDS or "geometry" not in element:
        return None
    points = to_lambert93(*zip(*((node["lon"], node["lat"]) for node in element["geometry"]), strict=True))
    return MAPPED_KINDS[tags["aerialway"]], tags, points


def _lift(cable, mapped):
    facts, points = cable["properties"], np.array(cable["geometry"]["coordinates"], float)
    name = facts["toponyme"] or ""
    kind = {"Télésiège": CHAIRLIFT, "Téléski": DRAG_LIFT, "Télécabine, téléphérique": GONDOLA}.get(facts["nature"])
    if facts["etat_de_l_objet"] != IN_USE or kind is None or name.startswith(GROUND_ROPE):
        return None
    points[points[:, 2] < 0, 2] = np.nan
    way = min(mapped, key=lambda way: _gap(way[2], points), default=None)
    if way is None or _gap(way[2], points) > SAME_LIFT:
        return Lift(name, kind, _straightened(points))
    kind, tags, places = way
    lift = Lift(name, kind, _straightened(_with_missing_pylons(points, places)))
    lift.seats = int(tags.get("aerialway:occupancy", 1))
    lift.capacity = float(tags.get("aerialway:capacity", 0))
    lift.duration = _seconds(tags.get("aerialway:duration"))
    lift.summer = tags.get("aerialway:bicycle") == "summer"
    return lift


def _gap(a, b):
    """Distance between the ends of two lines, whatever their directions."""
    first, last = b[0, :2], b[-1, :2]
    return min(
        np.hypot(*(a[0] - first)) + np.hypot(*(a[-1] - last)), np.hypot(*(a[0] - last)) + np.hypot(*(a[-1] - first))
    )


def _seconds(duration):
    """ "9", "9:30" or "1 min 20sec" in OpenStreetMap."""
    try:
        minutes, _, seconds = (duration or "").partition(":")
        return float(minutes) * 60 + float(seconds or 0)
    except ValueError:
        return None


def _with_missing_pylons(points, places):
    known = distances_along(points)
    direction = (points[-1, :2] - points[0, :2]) / np.hypot(*(points[-1, :2] - points[0, :2]))
    along = (places - points[0, :2]) @ direction
    across = np.abs((places - points[0, :2]) @ (-direction[1], direction[0]))
    new = [
        (t, *place, np.nan)
        for t, place, aside in zip(along, places, across, strict=True)
        if aside < NEW_PYLON and NEW_PYLON < t < known[-1] - NEW_PYLON and np.abs(known - t).min() > NEW_PYLON
    ]
    every = [(t, *point) for t, point in zip(known, points, strict=True)] + new
    return np.array(sorted(every))[:, 1:]


def _straightened(points):
    """From above, a cable is a straight line, except for a few drag lifts that turn a corner."""
    start, end = points[0, :2], points[-1, :2]
    direction = (end - start) / np.hypot(*(end - start))
    offset = points[:, :2] - start
    along = np.clip(offset @ direction, 0, np.hypot(*(end - start)))
    if np.abs(offset @ (-direction[1], direction[0])).max() > STRAIGHT:
        return points
    return np.c_[start + along[:, None] * direction, points[:, 2]][np.argsort(along, kind="stable")]
