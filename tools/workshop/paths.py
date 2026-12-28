"""Where everything is read and written."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data"  # downloaded data and intermediate files
FREE_ASSETS = DATA / "assets"  # models, photos of materials and skies made by others
RENDERS = DATA / "renders"
MESHES = DATA / "meshes"  # written by the "geometry" step, read by Blender
GAME = ROOT / "godot"
ASSETS = GAME / "assets"  # everything the workshop writes for the game
TEXTURES = ASSETS / "textures"
ROUTE = ASSETS / "route.json"
SIGN_FONT = GAME / "fonts" / "Overpass.ttf"
SIGN_PLACES = ROOT / "tools" / "workshop" / "signs" / "places.json"  # kept from one version to the next
