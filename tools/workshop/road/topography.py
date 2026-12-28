"""The road segments of IGN's BD TOPO (topo_troncon_de_route.json), as the network of the workshop.

Each segment has its axis, its altitude, its real width and its driving direction. Two segments that meet share a node.
"""

import json

import numpy as np

from workshop.road.model import Street

DRIVABLE = {"Route à 1 chaussée", "Route à 2 chaussées", "Type autoroutier", "Bretelle", "Rond-point"}
NODES_PER_METRE = 5  # ends of segments closer than 20 cm are the same node


def number(value, default):
    """The value as a number, or the default when BD TOPO says nothing."""
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def read_features(file):
    """[(attributes, geometry)] of one of the topo_*.json files."""
    return [(feature["a"], feature["g"]) for feature in json.loads(file.read_text(encoding="utf-8"))]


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


def read_segments(data):
    """Drivable segments, oriented in the driving direction when it is one-way, and the places of the nodes."""
    segments = []
    for attributes, geometry in read_features(data / "topo_troncon_de_route.json"):
        points = np.array(geometry["coordinates"], float)
        in_service = not attributes.get("fictif") and attributes.get("etat_de_l_objet") == "En service"
        if attributes["nature"] in DRIVABLE and in_service and len(points) >= 2:
            segments.append(_segment(attributes, points))
    nodes = {}
    for segment in segments:
        segment.start, segment.end = (
            nodes.setdefault((round(x * NODES_PER_METRE), round(y * NODES_PER_METRE)), len(nodes))
            for x, y in segment.points[[0, -1], :2]
        )
    return segments, np.array(list(nodes), float).reshape(-1, 2) / NODES_PER_METRE
