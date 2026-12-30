"""What goes into each pack: cars and materials, what the whole route needs, one per stretch of route, and the music."""

import itertools
import json
from dataclasses import dataclass, field

import numpy as np

from workshop.paths import ASSETS, ROUTE

# Where the route is cut (km): just after a town, so that each stretch reaches the town it is named after.
CUTS = {
    0: "Grenoble",
    19: "Vizille",
    35: "Rioupéroux",
    52: "Le Bourg-d'Oisans",
    78.6: "La Grave",  # between two tunnels
    103: "Le Monêtier-les-Bains",
    116: "Briançon",
}
CORE = ("garage", "car", "cockpit", "people", "sounds", "sky", "textures/materials", "textures/surfaces")
MAP = ("scenery", "seasons", "textures/far", "textures/far_relief")
MAP_FILES = (
    "route.json",
    "road_network.bin",
    "traffic.bin",
    "driving_lines.bin",
    "street_lamps.bin",
    "walkways.bin",
    "waterfalls.json",
    "ski_lifts.json",
    "ski_runs.json",
    "ski_runs.bin",
    "ski_runs.png",
    "textures/control/neutral.png",
)
# folder, extension: a tile has at most one file in each
TILE_FILES = (
    ("tiles", "gltf"),
    ("textures/ground", "jpg"),
    ("textures/relief", "png"),
    ("textures/control", "png"),
    ("trees", "trees"),
    ("bushes", "bushes"),
    ("grass", "grass"),
    ("rocks", "rocks"),
    ("objects", "objects"),
    ("snow", "snow"),
)
MUSIC = ("radio", "radio/jazz", "radio/blues", "radio/rock", "radio/techno")
TILE_SIDE = 512  # m


@dataclass(frozen=True)
class Pack:
    key: str
    title: str
    paths: list  # of the files, from the root of the game
    description: dict = field(default_factory=dict)  # more for the manifest
    tiles: list | None = None  # only for a stretch of route
    extra: bool = False  # the route does without it: listed apart, games before version 0.5.0 do not know such packs


def _folder(name):
    """The useful files of a folder; the .bin of a .gltf is already in what Godot made of it."""
    files = {file.name for file in (ASSETS / name).iterdir() if file.is_file() and not file.name.startswith(".")}
    in_models = {file.removesuffix(".gltf") + ".bin" for file in files if file.endswith(".gltf")}
    return [f"assets/{name}/{file}" for file in sorted(files - in_models) if not file.endswith((".import", ".uid"))]


def _tiles_by_stretch():
    """Each tile goes with the nearest point of the route."""
    route = json.loads(ROUTE.read_text())
    points, step, origin = np.array(route["points"]), route["step"] / 1000, route["tile_origin"]
    stretches = {stretch: [] for stretch in itertools.pairwise(CUTS)}
    last = list(CUTS)[-1]
    for i, j in route["tiles"] + route["off_corridor"]:
        x, z = (i - origin[0] + 0.5) * TILE_SIDE, -(j - origin[1] + 0.5) * TILE_SIDE
        km = int(np.argmin(np.hypot(points[:, 0] - x, points[:, 2] - z))) * step
        stretch = next((start, end) for start, end in stretches if km < end or end == last)
        stretches[stretch].append(f"{i}_{j}")
    return stretches


def _stretch(start, end, tiles):
    tiles = sorted(tiles)
    files = [f"{folder}/{tile}.{extension}" for tile in tiles for folder, extension in TILE_FILES]
    return Pack(
        key=f"km-{start:03.0f}-{end:03.0f}",
        title=f"{CUTS[start]} – {CUTS[end]}",
        paths=[f"assets/{file}" for file in files if (ASSETS / file).exists()],
        description={"from": round(start), "to": round(end)},
        tiles=tiles,
    )


def all_packs():
    """In the order in which the game shows them."""
    core = [file for name in CORE for file in _folder(name)]
    whole_route = [f"assets/{file}" for file in MAP_FILES] + [file for name in MAP for file in _folder(name)]
    return [
        Pack("core", "Cars, sounds and materials", core),
        Pack("map", "The whole route and the distant mountains", whole_route),
        *(_stretch(start, end, tiles) for (start, end), tiles in _tiles_by_stretch().items()),
        Pack("music", "Stations of the car radio", [file for name in MUSIC for file in _folder(name)], extra=True),
    ]
