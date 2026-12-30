"""Command "assets": models, photos and skies made by others, into data/assets/.

- materials, trees, rocks, sky: Poly Haven (CC0);
- stars (Yale), Milky Way and Moon (NASA);
- cars: "Car Concept" of Khronos (CC BY 4.0) and those of Stunt Rally 3 (licences in their about.txt files);
- passers-by and their motions: Microsoft Rocketbox (MIT).

What is already there and intact is not downloaded again. The list of the files of Poly Haven, with their fingerprints,
is asked at each run: one small request per model.
"""

from pathlib import Path
from typing import NamedTuple

import requests

from workshop.download import client
from workshop.download.files import inside
from workshop.paths import FREE_ASSETS

SURFACES = [
    "asphalt_02",
    "clean_asphalt",
    "leafy_grass",
    "sparse_grass",
    "aerial_grass_rock",
    "forest_leaves_02",
    "gravel_floor_02",
    "rocky_gravel",
    "rock_face",
    "aerial_rocks_02",
    "concrete_pavement",
    "cobblestone_pavement",
    "clay_roof_tiles_02",
    "roof_slates_02",
    "painted_plaster_wall",
    "concrete_wall_008",
    "castle_wall_slates",
    "concrete_slab_wall",
    "long_white_tiles",
    "marble_cliff_05",
    "japanese_stone_wall",
    "rough_concrete",
    "brown_planks_03",
    "weathered_brown_planks",
    "gray_rocks",
    "rocks_ground_02",
    "white_stucco_02",
    "raw_plank_wall",
    "rustic_stone_wall_02",
    "corrugated_iron_02",
]
# name of a picture at Poly Haven -> name of the file here
PICTURES = {"Diffuse": "diff", "nor_gl": "nor", "Rough": "rough", "AO": "ao", "Displacement": "disp"}
TREES = [
    "fir_tree_01",
    "fir_sapling_medium",
    "pine_tree_01",
    "jacaranda_tree",
    "island_tree_01",
    "island_tree_02",
]
SMALL_MODELS = [  # their pictures are only needed at 1024 pixels
    "grass_medium_01",
    "grass_medium_02",
    "searsia_lucida",
    "searsia_burchellii",
    "dandelion_01",
    "weed_plant_02",
    "nettle_plant",
    "boulder_01",
    "namaqualand_boulder_03",
    "namaqualand_boulder_05",
    "namaqualand_boulder_06",
    "moon_rock_02",
    "rock_moss_set_02",
]
SKIES = ["kloofendal_48d_partly_cloudy_puresky"]
CAR = "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/CarConcept/glTF-Binary/CarConcept.glb"
GARAGE = "https://raw.githubusercontent.com/stuntrally/stuntrally3/d1e5d522e8f89199e9d10a6b83e8704864000701/data/cars/"
# The files of the figures weigh 0.8 GB, and give 11 MB of shapes and motions.
PEOPLE = (
    "https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/"
)
# Milky Way of the "Deep Star Maps 2020" and Moon of the "CGI Moon Kit" (NASA/Goddard, Scientific Visualization Studio),
# stars of the Bright Star Catalogue (Yale)
NASA = "https://svs.gsfc.nasa.gov/vis/a000000/"


class Wanted(NamedTuple):
    url: str
    file: Path
    fingerprint: str | None = None  # SHA-256 or MD5


NIGHT = [
    Wanted(
        NASA + "a004800/a004851/milkyway_2020_4k.exr",
        FREE_ASSETS / "night" / "milkyway_2020_4k.exr",
        "2eb802d6e68d170b410f766c7fec07f7518619f6b6708fdc81e9302d93e74fdb",
    ),
    Wanted(
        "http://tdc-www.harvard.edu/catalogs/bsc5.dat.gz",
        FREE_ASSETS / "night" / "bsc5.dat.gz",
        "0471ced07fc241e625613baa689b2fa5f4b59fd733f731003e57d2d436036cdb",
    ),
    Wanted(NASA + "a004700/a004720/lroc_color_poles_2k.tif", FREE_ASSETS / "night" / "moon.jpg"),
]


def _published_files(name):
    """What Poly Haven offers for a model, a material or a sky: address and MD5 fingerprint, by kind and size."""
    answer = client.get_once(f"https://api.polyhaven.com/files/{name}")
    answer.raise_for_status()
    return answer.json()


def _material(name):
    try:
        published = _published_files(name)
    except requests.HTTPError:
        print("missing:", name, flush=True)
        return []
    pictures = [(PICTURES[kind], published[kind]["2k"]["jpg"]) for kind in PICTURES if kind in published]
    folder = FREE_ASSETS / "surfaces" / name
    return [Wanted(picture["url"], folder / f"{short}.jpg", picture["md5"]) for short, picture in pictures]


def _model(name):
    """The model and the files it refers to."""
    size = "1k" if name in SMALL_MODELS else "2k"
    model = _published_files(name)["gltf"][size]["gltf"]
    folder = FREE_ASSETS / "models" / name
    parts = [Wanted(part["url"], inside(folder, path), part["md5"]) for path, part in model["include"].items()]
    return [Wanted(model["url"], folder / f"{name}.gltf", model["md5"]), *parts]


def _sky(name):
    picture = _published_files(name)["hdri"]["4k"]["hdr"]
    return [Wanted(picture["url"], FREE_ASSETS / "sky" / f"{name}.hdr", picture["md5"])]


def _listed(source, folder):
    """Files at a fixed version, whose fingerprints are in <folder>.sha256."""
    lines = Path(__file__).with_name(f"{folder}.sha256").read_text().splitlines()
    return [Wanted(source + path, FREE_ASSETS / folder / path, digest) for digest, path in map(str.split, lines)]


def main():
    wanted = [
        Wanted(CAR, FREE_ASSETS / "car" / "CarConcept.glb"),
        *NIGHT,
        *_listed(GARAGE, "garage"),
        *_listed(PEOPLE, "people"),
    ]
    for find, names in ((_material, SURFACES), (_model, TREES + SMALL_MODELS), (_sky, SKIES)):
        for files in client.in_parallel(find, names, client.FILE_THREADS):
            wanted += files
    client.in_parallel(lambda file: client.download_file(*file), wanted, client.FILE_THREADS)
    size = sum(file.stat().st_size for file in FREE_ASSETS.rglob("*") if file.is_file())
    print(len(wanted), "files,", size // 2**20, "MB")
