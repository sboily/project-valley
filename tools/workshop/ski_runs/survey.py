"""The ski runs as OpenStreetMap knows them (data/ski_runs.json, see download/ski_runs.py)."""

import json
from dataclasses import dataclass

import numpy as np
import shapely

from workshop.download.corridor import to_lambert93
from workshop.download.ski_runs import FILE

DOWNHILL, NORDIC = "downhill", "nordic"
KINDS = {"downhill": DOWNHILL, "connection": DOWNHILL, "snow_park": DOWNHILL, "nordic": NORDIC}
LEVELS = ("novice", "easy", "intermediate", "advanced")  # green, blue, red and black runs
WILD = "freeride"
UNTOUCHED = ("backcountry", "no")  # grooming: the snow is left as it fell
STAIRS = "steps"


@dataclass
class Way:
    """places: (n, 2) in Lambert-93, in the direction of the drawing; nodes: their names on the map, shared by the ways
    that meet there."""

    kind: str
    level: int
    places: np.ndarray
    nodes: list
    groomed: bool = True
    one_way: bool = False


@dataclass
class Survey:
    ways: list
    areas: list  # polygons of the groomed runs
    snow_guns: np.ndarray


def read_survey():
    elements = json.loads(FILE.read_text())
    ways = [_way(e) for e in elements if e["type"] == "way" and _is_run(e) and e["tags"].get("area") != "yes"]
    areas = [
        shapely.make_valid(area)
        for e in elements
        if e["type"] != "node" and _is_run(e) and e["tags"].get("area") == "yes" and _is_groomed(e["tags"])
        for area in _polygons(e)
    ]
    guns = [_places([e])[0] for e in elements if e["type"] == "node"]
    return Survey(ways, areas, np.array(guns))


def _is_run(element):
    tags = element["tags"]
    return tags.get("piste:type") in KINDS and tags.get("highway") != STAIRS


def _is_groomed(tags):
    return tags.get("piste:grooming") not in UNTOUCHED and tags.get("piste:difficulty") != WILD


def _way(element):
    tags = element["tags"]
    level = tags.get("piste:difficulty")
    return Way(
        KINDS[tags["piste:type"]],
        LEVELS.index(level) if level in LEVELS else len(LEVELS) - 1 if level == WILD else 1,
        _places(element["geometry"]),
        element["nodes"],
        _is_groomed(tags),
        tags.get("oneway") == "yes",
    )


def _polygons(element):
    """Of a closed way, or of a relation whose outlines come in pieces."""
    if element["type"] == "way":
        outline = _places(element["geometry"])
        return [shapely.Polygon(outline)] if len(outline) > 3 else []
    sides = {
        role: [_places(m["geometry"]) for m in element["members"] if m["type"] == "way" and m["role"] == role]
        for role in ("outer", "inner")
    }
    inside, holes = (_closed(lines) for lines in (sides["outer"], sides["inner"]))
    return [shapely.difference(inside, holes)]


def _closed(lines):
    return shapely.unary_union(shapely.polygonize([shapely.LineString(line) for line in lines]))


def _places(points):
    return to_lambert93([p["lon"] for p in points], [p["lat"] for p in points])
