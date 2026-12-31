"""What was surveyed about an area: its buildings (BD TOPO), their facades (tables/) and the laser model at 50 cm."""

import json
from dataclasses import dataclass, field
from typing import NamedTuple

import numpy as np
import shapely
from shapely.affinity import translate

from workshop.shapes.polygons import largest, polygons_of
from workshop.village.drawing.colours import linear
from workshop.village.drawing.wall import Finish, Plinth

MATERIALS = {"stone": "v_stone", "wood": "v_wood", "ribbed": "v_metal", "metal": "v_metal"}  # of the tables
WOODWORK = "5a3a28"  # when the table does not tell
SMALLEST = 8  # footprint of a building (m²)
UNKNOWN_TINT = np.array([0.25, 0.25, 0.25])


# ---------------------------------------------------------------- facades
class Part(NamedTuple):
    """Something on a facade: letter of the grammar, numbers, text of the shop signs. See table_reader.py."""

    letter: str
    values: list
    text: str


class Style(NamedTuple):
    """Colours and materials of a facade; None: the table does not tell."""

    wall: np.ndarray | None
    shutters: np.ndarray | None
    wood: np.ndarray | None  # of the claddings
    material: str | None
    plinth: Plinth | None
    terrace: bool  # cluttered roof terrace, to be drawn flat

    @classmethod
    def read(cls, words):
        """words: {"wall": "rrggbb", "mat": "wood", "plinth": "height:rrggbb"…}"""
        colours = [linear(words[k]) if k in words else None for k in ("wall", "shutters", "wood")]
        material = MATERIALS.get(words["mat"], "v_plaster") if "mat" in words else None
        plinth = None
        if "plinth" in words:
            height, colour = words["plinth"].split(":")
            plinth = Plinth(float(height), linear(colour))
        return cls(*colours, material, plinth, "terrace" in words)


class Facade(NamedTuple):
    middle: np.ndarray  # of the foot of the wall
    style: Style
    parts: list

    def finish(self, colour, material="v_plaster"):
        """colour, material: of the building, when the facade has none of its own."""
        style = self.style
        return Finish(
            colour if style.wall is None else style.wall,
            linear(WOODWORK) if style.shutters is None else style.shutters,
            style.material or material,
        )


def facade_near(facades, place, distance):
    """The surveyed facade whose middle is there, or None."""
    return next((f for f in facades if np.hypot(*(f.middle - place)) < distance), None)


# ---------------------------------------------------------------- buildings
@dataclass
class House:
    """Any building of BD TOPO."""

    key: str
    footprint: shapely.Polygon
    topo: dict  # fields of BD TOPO
    facades: list
    roof_tint: np.ndarray  # median linear colour in the aerial photo
    recess: np.ndarray = field(default_factory=lambda: np.zeros(2))  # moved by this much, away from the road
    detailed: bool = False  # close to the road, or in an old town
    in_old_town: bool = False
    year: int = 0  # when it was built, see houses/alpine/scheme.py
    galleries: list = field(default_factory=list)  # (footprint, height) of its roofed balconies, see galleries.py
    shop_fronts: list = field(default_factory=list)  # wall centre and top of the fascia, before the house is drawn
    written: dict = field(default_factory=dict)  # its line of tables/building_styles.txt
    block: bool = False  # modern block around an old village or town, drawn like those of the valley
    rank: int = 0  # in its area: the random draws of the old houses start from it

    @property
    def moved_footprint(self):
        return translate(self.footprint, *self.recess)


def read_houses(folder, facades, removed, cuts):
    """The buildings of an area, and the footprints of what the tables remove or cut off."""
    with np.load(folder / "roofs.npz") as roofs:
        tints = dict(zip(roofs["key"].tolist(), roofs["tint"], strict=True))
    houses, left_out = [], []
    for feature in json.loads((folder / "buildings.json").read_text())["features"]:
        key = feature["properties"]["cleabs"]
        for rings in feature["geometry"]["coordinates"]:
            p = shapely.Polygon(np.array(rings[0])[:, :2])
            p = p if p.is_valid else p.buffer(0)
            if p.geom_type != "Polygon" or p.area <= SMALLEST:
                continue
            p = shapely.geometry.polygon.orient(p.simplify(0.4))
            if key in removed:
                left_out.append(p)
                continue
            if key in cuts:
                left_out.append(p.intersection(cuts[key]))
                rest = largest(polygons_of(p.difference(cuts[key])))
                p = shapely.geometry.polygon.orient(rest.simplify(0.4))
            tint = tints.get(key, UNKNOWN_TINT)
            houses.append(House(key, p, feature["properties"], facades.get(key, []), tint))
    return sorted(houses, key=lambda house: house.key), left_out


# ---------------------------------------------------------------- laser model
@dataclass
class Scan:
    """Laser model around a building: one value per cell of 50 cm, from north to south and from west to east."""

    x: np.ndarray
    y: np.ndarray
    surface: np.ndarray  # altitude of the roofs and the trees
    ground: np.ndarray


class Laser:
    def __init__(self, file):
        with np.load(file) as d:
            self.ground, self.surface = (d[k].astype("f4") / 100 + float(d["z0"]) for k in ("ground", "surface"))
            self.west, self.north = float(d["x0"]), float(d["y1"])

    def zone(self, margin):
        """Rectangle covered by the survey, without its edge."""
        rows, columns = self.ground.shape
        east, south = self.west + columns / 2, self.north - rows / 2
        return shapely.box(self.west + margin, south + margin, east - margin, self.north - margin)

    def surface_at(self, x, y):
        """Altitude of what the laser saw there: roofs, trees or ground."""
        row, column = int((self.north - y) * 2), int((x - self.west) * 2)
        rows, columns = self.surface.shape
        return float(self.surface[min(max(row, 0), rows - 1), min(max(column, 0), columns - 1)])

    def around(self, bounds, margin=1.0):
        x0, y0, x1, y1 = bounds
        first_row, last_row = max(0, int((self.north - y1 - margin) * 2)), int((self.north - y0 + margin) * 2) + 1
        first, last = max(0, int((x0 - margin - self.west) * 2)), int((x1 + margin - self.west) * 2) + 1
        cut = slice(first_row, last_row), slice(first, last)
        surface, ground = self.surface[cut].astype(float), self.ground[cut].astype(float)
        rows, columns = surface.shape
        x, y = np.meshgrid(
            self.west + (np.arange(first, first + columns) + 0.5) / 2,
            self.north - (np.arange(first_row, first_row + rows) + 0.5) / 2,
        )
        return Scan(x, y, surface, ground)
