"""The road segments of IGN's BD TOPO (layer "troncon_de_route"), as the network of the workshop.

Each segment has its axis, its altitude, its real width and its driving direction. Two segments that meet share a node.
"""

import json

import numpy as np
import shapely

from workshop.download import corridor
from workshop.road.aerial_photo import OPEN_BOTH_WAYS
from workshop.road.model import Street

DRIVABLE = {"Route à 1 chaussée", "Route à 2 chaussées", "Type autoroutier", "Bretelle", "Rond-point"}
UNPAVED = "Route empierrée"  # only used inside the ramparts of a town
NODES_PER_METRE = 5  # ends of segments closer than 20 cm are the same node


def number(value, default):
    """The value as a number, or the default when BD TOPO says nothing."""
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def read_features(layer):
    """[(attributes, geometry)] of a layer of BD TOPO, all along the route."""
    found = {}
    for file in corridor.files_of(f"topo_{layer}"):
        for feature in json.loads(file.read_text(encoding="utf-8")):
            found.setdefault(feature["id"], (feature["a"], feature["g"]))
    return list(found.values())


def _segment(attributes, points):
    direction = attributes.get("sens_de_circulation")
    importance = int(number(attributes.get("importance"), 6))
    roundabout = attributes["nature"] == "Rond-point"
    if direction == "Sens inverse":
        points = points[::-1]
    points[:, 2] = np.where(points[:, 2] < 50, np.nan, points[:, 2])  # altitude not surveyed
    full_width = number(attributes.get("largeur_de_chaussee"), 3.2 if importance < 6 else 3.0)
    return Street(
        points=points,
        full_width=float(np.clip(full_width, 3.0, 14.0)),
        lanes=int(number(attributes.get("nombre_de_voies"), 1)),
        one_way=direction in ("Sens direct", "Sens inverse") or roundabout,
        importance=importance,
        nature=attributes["nature"],
        roundabout=roundabout,
        level=int(number(attributes.get("position_par_rapport_au_sol"), 0)),
        urban=bool(attributes.get("urbain")),
        private=bool(attributes.get("prive")) or attributes.get("acces_vehicule_leger") not in ("Libre", None),
        number=attributes.get("cpx_numero") or "",
        name=attributes.get("nom_voie_ban_droite")
        or attributes.get("nom_voie_ban_gauche")
        or attributes.get("cpx_toponyme_route_nommee")
        or "",
        municipality=attributes.get("insee_commune_droite") or "",
    )


def read_segments(town):
    """Drivable segments, oriented in the driving direction when it is one-way, and the places of the nodes.

    town: where the unpaved roads are open too, as well as the streets closed to most cars: one can visit it.
    """
    segments = []
    for attributes, geometry in read_features("troncon_de_route"):
        points = np.array(geometry["coordinates"], float)
        in_service = not attributes.get("fictif") and attributes.get("etat_de_l_objet") == "En service"
        if not in_service or len(points) < 2:
            continue
        in_town = shapely.contains_xy(town, *points[0, :2])
        if attributes["nature"] in DRIVABLE or attributes["nature"] == UNPAVED and in_town:
            segments.append(_segment(attributes, points))
            segments[-1].private &= not in_town
    lines = shapely.STRtree([shapely.LineString(segment.points[:, :2]) for segment in segments])
    for place in OPEN_BOTH_WAYS:
        segments[lines.nearest(shapely.Point(place))].one_way = False
    nodes = {}
    for segment in segments:
        segment.start, segment.end = (
            nodes.setdefault((round(x * NODES_PER_METRE), round(y * NODES_PER_METRE)), len(nodes))
            for x, y in segment.points[[0, -1], :2]
        )
    return segments, np.array(list(nodes), float).reshape(-1, 2) / NODES_PER_METRE
