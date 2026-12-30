"""Where everything is read and written.

With the environment variable BRANCH, the steps build a side road (download/corridor.py) instead of the route: what they
write is laid over the scenery of the route, in a folder of its own, and none of its files changes.
"""

import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data"  # downloaded data and intermediate files
FREE_ASSETS = DATA / "assets"  # models, photos of materials and skies made by others
RENDERS = DATA / "renders"
MESHES_OF_ROUTE = DATA / "meshes"  # written by the "geometry" step, read by Blender
GAME = ROOT / "godot"
ASSETS_OF_ROUTE = GAME / "assets"  # everything the workshop writes for the game
BRANCHES = ASSETS_OF_ROUTE / "branches"

BRANCH = os.environ.get("BRANCH", "")  # name of the side road being built, if any
MESHES = DATA / f"meshes_{BRANCH}" if BRANCH else MESHES_OF_ROUTE
ASSETS = BRANCHES / BRANCH if BRANCH else ASSETS_OF_ROUTE
TEXTURES = ASSETS / "textures"
TEXTURES_OF_ROUTE = ASSETS_OF_ROUTE / "textures"
ROUTE = ASSETS / "route.json"
SIGN_FONT = GAME / "fonts" / "Overpass.ttf"
SIGN_PLACES = ROOT / "tools" / "workshop" / "signs" / "places.json"  # kept from one version to the next


def photo_of(tile):
    """Aerial photo of a tile: the one taken for the branch if there is one, otherwise that of the route."""
    name = f"{tile[0]}_{tile[1]}.jpg"
    of_branch = TEXTURES / "ground" / name
    return of_branch if of_branch.exists() else TEXTURES_OF_ROUTE / "ground" / name
