"""Roads, buildings and places of OpenStreetMap along the route, saved by the "download" step (data/osm_*.json)."""

import json
from dataclasses import dataclass, field

from workshop.download import corridor
from workshop.frame import STEP
from workshop.paths import DATA

TOWNS = ("city", "town", "village")
AROUND_TOWN, AROUND_PLACE = 900, 220  # distance to the route up to which a town, or another place, is named (m)


@dataclass
class OpenStreetMap:
    """Elements as Overpass returns them, with their "tags" and "geometry"."""

    ways: dict = field(default_factory=dict)  # roads: {identifier: element}
    buildings: dict = field(default_factory=dict)  # {(kind, identifier): element}
    places: dict = field(default_factory=dict)  # towns and passes: {identifier: element}


def elements(pattern):
    """All the elements of the downloaded files, in order."""
    for file in sorted(DATA.glob(pattern)):
        yield from json.loads(file.read_text())["elements"]


def read():
    osm = OpenStreetMap()
    for element in elements("osm_*.json"):
        tags = element.get("tags", {})
        if element["type"] == "node":
            osm.places[element["id"]] = element
        elif "building" in tags:
            osm.buildings[element["type"], element["id"]] = element
        elif "highway" in tags:
            osm.ways[element["id"]] = element
    return osm


def lambert93(geometry):
    """(n, 2) places, in Lambert-93, of a list of points given by their "lon" and "lat"."""
    return corridor.to_lambert93([p["lon"] for p in geometry], [p["lat"] for p in geometry])


def places_along(route, places):
    """Towns and passes near the route, from the start to the finish."""
    along = []
    for element in places.values():
        tags = element["tags"]
        distance, nearest = route.axis_tree.query(lambert93([element])[0])
        if tags.get("name") and distance < (AROUND_TOWN if tags.get("place") in TOWNS else AROUND_PLACE):
            along.append(
                dict(
                    name=tags["name"],
                    type=tags.get("place") or "col",
                    km=round(nearest * STEP / 1000, 2),
                    point=int(nearest // 2),
                )
            )
    return sorted(along, key=lambda place: place["km"])
