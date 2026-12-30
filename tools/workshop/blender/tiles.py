"""Meshes of the "geometry" step, turned into objects of Blender: tiles of 512 m, distant and simplified relief."""

import numpy as np

from workshop.blender.meshes import Part, build_object
from workshop.paths import MESHES, TEXTURES_OF_ROUTE

# group of the meshes -> name of the object. Godot reads the suffixes: -col, with collisions; -colonly, invisible.
GROUPS = dict(
    terrain="terrain-col",
    mountain="mountain_terrain",
    road="road-col",
    streets="streets-col",
    parkings="parkings-col",
    pavements="pavements-col",
    road_marking="road_marking",
    signs="signs",
    water="water",
    structures="structures-col",
    guardrails="guardrails",
    wall="wall-colonly",
    tunnels="tunnels",
    clearance="clearance-colonly",
    buildings="buildings-col",
    backdrop="backdrop",
    village="village",
)
INVISIBLE = ("wall", "clearance")
# groups in which the colour of the vertices carries data for the shaders of the game
COLOURED = {
    "tunnels",
    "buildings",
    "backdrop",
    "village",
    "terrain",
    "mountain",
    "road",
    "streets",
    "parkings",
    "road_marking",
    "signs",
    "structures",
    "water",
}
# real size of the photos (m); in the game, the material takes care of it
PHOTO_SIZES = dict(v_plaster=3.0, v_wood=2.0, v_stone=2.5, v_metal=3.0, v_ribbed=4.0, v_shingle=3.2, v_slate=3.0)
TUNNEL_PHOTO_SIZE = 4


def _read(tile):
    """group -> material -> v, f, u, n, c: vertices, triangles, texture coordinates, normals, colours."""
    groups = {}
    with np.load(MESHES / f"{tile}.npz") as meshes:
        for key in meshes.files:
            group, material, what = key.split("|")
            groups.setdefault(group, {}).setdefault(material, {})[what] = meshes[key]
    return groups


def _photo_size(material):
    return TUNNEL_PHOTO_SIZE if material.startswith("tun_") else PHOTO_SIZES.get(material, 1)


def build_tile(tile, collection, materials, for_game=True, place=(0, 0, 0)):
    """One object per group of meshes, by group. Without the invisible ones, unless they are for the game."""
    objects = {}
    for group, meshes in _read(tile).items():
        if group in INVISIBLE and not for_game:
            continue
        parts = [
            Part(
                materials.of_mesh(material, tile),
                mesh["v"],
                mesh["f"],
                mesh["u"] if for_game else mesh["u"] / _photo_size(material),
                mesh.get("n"),
                mesh["c"] if group in COLOURED else None,
            )
            for material, mesh in meshes.items()
            if len(mesh["f"])
        ]
        if parts:
            name = f"{tile}_{GROUPS[group] if for_game else group}"
            objects[group] = build_object(name, parts, collection, place)
    return objects


def build_distance(file, collection, prefix, materials):
    """Relief seen from afar: one object per piece, dressed with the aerial photo of its square of 8 km."""
    with np.load(MESHES / file) as meshes:
        for piece in sorted({key.split("|")[0] for key in meshes.files}):
            square = "{}_{}".format(*meshes[f"{piece}|t"])
            photo = materials.get(f"far_{square}", image=TEXTURES_OF_ROUTE / "far" / f"{square}.jpg", roughness=1.0)
            vertices, triangles, uv, normals = (meshes[f"{piece}|{what}"] for what in "vfun")
            build_object(f"{prefix}{piece}", [Part(photo, vertices, triangles, uv, normals)], collection)
