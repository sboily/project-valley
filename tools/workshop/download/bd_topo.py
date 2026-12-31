"""Roads, water, bridges and municipalities of IGN's database BD TOPO.

- data/topo_<layer>_<leg>.json: objects near the route, in Lambert-93, with the useful properties only;
- the same roads and water dressed as OpenStreetMap objects, when Overpass does not answer.
"""

import json
from functools import partial

import numpy as np
from scipy.spatial import cKDTree

from workshop.download import briancon, client, ign
from workshop.download.corridor import SURVEYED, Area, axis, distances_along, file_of, points_at, to_lambert93
from workshop.download.files import whole_file

LAYERS = (
    "troncon_de_route",
    "surface_hydrographique",
    "troncon_hydrographique",
    "construction_lineaire",
    "commune",
)
PROPERTIES = {
    "nature",
    "importance",
    "fictif",
    "position_par_rapport_au_sol",
    "etat_de_l_objet",
    "nombre_de_voies",
    "largeur_de_chaussee",
    "prive",
    "sens_de_circulation",
    "urbain",
    "vitesse_moyenne_vl",
    "acces_vehicule_leger",
    "insee_commune_gauche",
    "insee_commune_droite",
    "cpx_numero",
    "cpx_toponyme_route_nommee",
    "nom_voie_ban_gauche",
    "nom_voie_ban_droite",
    "persistance",
    "classe_de_largeur",
    "sens_de_l_ecoulement",
    "cpx_toponyme_de_cours_d_eau",
    "nom_officiel",
    "code_insee",
    "toponyme",
    "reseau_principal_coulant",
    "bras",
}
PIECE = 300  # points of the axis asked for at a time
REACH = 750  # around these points (m)
# nature of a road in BD TOPO -> "highway" of OpenStreetMap; the others depend on their importance
HIGHWAYS = {
    "Chemin": "track",
    "Route empierrée": "track",
    "Sentier": "path",
    "Escalier": "steps",
    "Bretelle": "primary_link",
    "Type autoroutier": "motorway",
}
HIGHWAYS_BY_IMPORTANCE = {"1": "secondary", "2": "secondary", "3": "secondary", "4": "tertiary"}


def _around(points, margin):
    west, south, east, north = *(points.min(0) - margin), *(points.max(0) + margin)
    return Area(west, south, east, north).rounded()


def _objects_near(layer, line, start):
    return ign.objects(f"BDTOPO_V3:{layer}", _around(line[start : start + PIECE + 1], REACH))


def download_layers():
    for leg in SURVEYED:
        _layers_along(leg)
    briancon.download(PROPERTIES)


def _layers_along(leg):
    line = axis([leg])
    for layer in LAYERS:
        file = file_of(f"topo_{layer}", leg)
        if file.exists():
            continue
        pieces = client.in_parallel(partial(_objects_near, layer, line), range(0, len(line), PIECE))
        found = {}
        for item in (item for piece in pieces for item in piece):
            properties = {k: v for k, v in item["properties"].items() if k in PROPERTIES and v not in (None, "")}
            found[item["id"]] = dict(id=item["id"], a=properties, g=item["geometry"])
        with whole_file(file) as out:
            out.write(json.dumps(list(found.values()), ensure_ascii=False).encode())
        print("topo", leg.name, layer, len(found), "objects", flush=True)


def _tags(layer, properties):
    """Tags that OpenStreetMap would give to this object, or None if it does not exist on the ground."""
    level = str(properties.get("position_par_rapport_au_sol") or "0")
    if layer == "surface_hydrographique":
        return {"natural": "water"}
    if properties.get("fictif") or level.startswith("-"):
        return None
    if layer == "troncon_hydrographique":
        return {"waterway": "stream"}
    if properties.get("etat_de_l_objet") != "En service":
        return None
    by_importance = HIGHWAYS_BY_IMPORTANCE.get(str(properties.get("importance")), "residential")
    tags = {"highway": HIGHWAYS.get(properties.get("nature"), by_importance)}
    return tags if level == "0" else tags | {"bridge": "yes"}


def _is_the_route(line, route_axis):
    """The road of the route is already modelled: its line in BD TOPO, a few metres off, must be left out."""
    plan = np.array(line)[:, :2]
    plan = to_lambert93(plan[:, 0], plan[:, 1])
    points = points_at(np.arange(0, distances_along(plan)[-1] + 1, 5.0), plan)
    return (route_axis.query(points)[0] < 7).mean() > 0.6


def like_openstreetmap(route, points):
    """Roads and water less than 500 m from these points, in the format of Overpass, by identifier and part."""
    route_axis = cKDTree(points_at(np.arange(0, route.length, 3.0), route.plan))
    area = _around(points, 500)
    found = {}
    for layer in ("troncon_de_route", "surface_hydrographique", "troncon_hydrographique"):
        for item in ign.objects(f"BDTOPO_V3:{layer}", area, frame="EPSG:4326"):
            tags, shape = _tags(layer, item["properties"]), item["geometry"]
            if tags is None:
                continue
            parts = shape["coordinates"] if shape["type"].startswith("Multi") else [shape["coordinates"]]
            for rank, part in enumerate(parts):
                line = part[0] if "Polygon" in shape["type"] else part  # of a polygon: its outer edge
                if layer == "troncon_de_route" and _is_the_route(line, route_axis):
                    continue
                geometry = [dict(lon=point[0], lat=point[1]) for point in line]
                found[(item["id"], rank)] = dict(type="way", id=f"{item['id']}/{rank}", tags=tags, geometry=geometry)
    return found
