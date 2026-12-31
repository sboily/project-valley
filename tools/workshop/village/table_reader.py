"""Reads the tables made by hand (tables/*.txt): facades of the houses, and everything placed along the road.

FACADES, <area>_facades.txt: "building x y length | style | parts". building: number of BD TOPO; x y: middle of the foot
of the wall (Lambert-93); style: wall, shutters, wood = colours, mat = stone, wood or ribbed, plinth = height:colour,
terrace = 1. A line "remove BATIMENT…" leaves out a building drawn in another way (station canopy); a line "cut building
x y x y…" takes this outline off a building.
Parts, separated by ";", in metres from the bottom left corner of the wall seen from outside: "letter u,v,width,height".
  f window · F window with open shutters · S closed shutters · P door · p glazed door · a arched door
  A arched glazed door · W arched bay with a light surround · w small framed window · V shop window · G garage
  N dark loggia · K wood cladding · R stone · B wooden balcony · Y terrace balustrade flush with the wall
  b iron railing · C porch steps · X glazed wooden gallery · L canopy · T blind · E shop sign,text
  J buttress · Q Romanesque portal · M church window · O round tower (u, radius, projection, height)
  Z square tower (u, width, depth, height)

FURNITURE, <area>_furniture.txt (Lambert-93; heading: degrees from north towards which the object faces):
  origin x y                         offset of the coordinates of the next lines
  forecourt GRAVEL x y x y…          drivable ground, with the exact outline (0: asphalt, 1: gravel)
  pavement x y x y…                  raised surface, with a kerb
  zebra STEP HEADING x y x y…        white hatching inside an outline
  stripe x y x y…                    white line painted on a forecourt
  parked x y heading model tint      parked car, see CARS and TINTS in grounds.py
  flat_fill colour x y x y…          painted surface
  place x y x y…                     paved square
  old_town x y x y…                  outline of a town paved from one facade to the other
  square x y x y…                    square of such a town, paved like its streets
  esplanade L|R depth x y x y        paved ground along the road, between two points
  FENCE L|R offset x y x y           fence of the village, along the road: see VILLAGE_FENCES
  seat_wall x y x y…                 low seat made of beams
  line kind x y x y…                 any other fence along points, see furniture/fences.py
  edge kind L|R offset x y x y       the same, parallel to the road
  gantry x y, street_banner x y      above the road
  channel "Street", lanterns "Street"   water in the middle of a street, lanterns on its facades
  station "Name"                     the pumps that follow belong to it
  canopy x y heading length width style   canopy and its pumps; styles: see furniture/canopies.py
  object x y heading [numbers, "texts"]   everything else: see furniture/catalogue.py
"""

import shlex
from pathlib import Path
from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.furniture.catalogue import ROADSIDE_OBJECTS, STREET_OBJECTS
from workshop.village.survey import Facade, Part, Style

TABLES = Path(__file__).resolve().parent / "tables"
VILLAGE_FENCES = ("picket_fence", "wood_wall", "low_wall", "railings", "log_rail")
COORDINATES = {  # where the coordinates are among the values; for an object: the first two
    "forecourt": slice(1, None),
    "pavement": slice(0, None),
    "zebra": slice(2, None),
    "stripe": slice(0, None),
    "parked": slice(0, 2),
    "flat_fill": slice(1, None),
    "place": slice(0, None),
    "old_town": slice(0, None),
    "square": slice(0, None),
    "esplanade": slice(2, None),
    **dict.fromkeys(VILLAGE_FENCES, slice(2, None)),
    "seat_wall": slice(0, None),
    "line": slice(1, None),
    "edge": slice(3, None),
    "gantry": slice(0, 2),
    "street_banner": slice(0, 2),
    "station": slice(0, 0),
    "channel": slice(0, 0),
    "lanterns": slice(0, 0),
    "canopy": slice(0, 2),
    **dict.fromkeys([*STREET_OBJECTS, *ROADSIDE_OBJECTS], slice(0, 2)),
}
WITH_COLOURS = (  # after their heading
    *("banner", "truck", "stack", "mast", "kiosk", "shopfront"),
    *("a_frame_shelter", "timber_shelter", "hut_shelter"),
)


def _lines(file):
    return file.read_text(encoding="utf8").splitlines()


# ---------------------------------------------------------------- facades
def _part(text):
    letter = text[0]
    *numbers, sign = text[1:].split(",", 4) if letter == "E" else (*text[1:].split(","), "")
    return Part(letter, [float(x) for x in numbers[:4]], sign)


def read_facades(area):
    """{building: [Facade]}, the buildings to leave out, and what is cut off others: {building: Polygon}."""
    facades, removed, cuts = {}, set(), {}
    for line in _lines(TABLES / f"{area}_facades.txt"):
        if line.startswith("remove "):
            removed.add(line.split()[1])
        if line.startswith("cut "):
            _, building, *corners = line.split()
            cuts[building] = shapely.Polygon(points(corners))
        if line.startswith("#") or line.count("|") < 2:
            continue
        place, style, parts = line.split("|", 2)
        building, x, y, *_ = place.split()
        parts = [_part(text) for text in (part.strip() for part in parts.split(";")) if text]
        style = Style.read(dict(word.split("=") for word in style.split()))
        facades.setdefault(building, []).append(Facade(np.array([float(x), float(y)]), style, parts))
    return facades, removed, cuts


def read_styles():
    """{last ten digits of a building: {name: value}}; see building_styles.txt."""
    styles = {}
    for line in _lines(TABLES / "building_styles.txt"):
        if line.strip() and not line.startswith("#"):
            building, *words = line.split("#")[0].split()
            styles[building] = dict(word.split("=", 1) for word in words)
    return styles


# ---------------------------------------------------------------- furniture
class Entry(NamedTuple):
    """One line of a table of furniture."""

    kind: str
    values: list  # numbers and texts


def points(values):
    return np.array(values, float).reshape(-1, 2)


def _is_colour(kind, rank, word):
    if kind == "flat_fill":
        return rank == 0
    return rank > 2 and kind in WITH_COLOURS and len(word) == 6 and set(word) <= set("0123456789abcdef")


def _value(kind, rank, word):
    if _is_colour(kind, rank, word):
        return word
    try:
        return float(word)
    except ValueError:
        return word


def read_furniture(area):
    file = TABLES / f"{area}_furniture.txt"
    entries, origin = [], np.zeros(2)
    for line in _lines(file):
        kind, *words = shlex.split(line, comments=True) or [None]
        if kind is None:
            continue
        if kind == "origin":
            origin = np.array(words[:2], float)
            continue
        if kind not in COORDINATES:
            raise ValueError(f"{file.name}: unknown kind {kind!r}")
        values = [_value(kind, rank, word) for rank, word in enumerate(words)]
        places = COORDINATES[kind]
        values[places] = [float(x + origin[k % 2]) for k, x in enumerate(values[places])]
        entries.append(Entry(kind, values))
    return entries
