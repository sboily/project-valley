"""Colours and materials of a building: those of its survey, else plausible ones. The order of the draws matters."""

from typing import NamedTuple

import numpy as np

from workshop.village.character import WITH_BLOCKS, Character
from workshop.village.drawing.colours import (
    LIGHT_STONE,
    METAL_SHEETS,
    PLASTERS,
    SHUTTERS,
    STONE,
    TOWN_PLASTERS,
    WOODS,
    linear,
)
from workshop.village.drawing.wall import Finish, Plinth
from workshop.village.houses.alpine.scheme import HALL, NEVER, Kind
from workshop.village.houses.church import CHURCH
from workshop.village.survey import MATERIALS

SHELTERS = ("BATIMENT0000002494003732",)  # open on all sides
BUSINESS = ("Commercial et services", "Industriel")
LOW = 4.6  # height under which an outbuilding is a shed or a garage (m)
GARAGES_AREA, GARAGES_HEIGHT = 150, 5.5  # of the rows of garages beside the modern blocks: more than, less than (m², m)


class Nature(NamedTuple):
    """What a building is; several may be true at the same time."""

    church: bool
    chapel: bool
    annex: bool  # shed, garage
    workshop: bool  # business premises: cladding, sectional doors
    shelter: bool
    garages: bool  # annex with a row of doors

    @classmethod
    def of(cls, house, character):
        topo, area = house.topo, house.footprint.area
        usage = topo["usage_1"] or ""
        church = house.key == CHURCH
        annex = bool(usage == "Annexe" or area < 32 or topo["construction_legere"])
        if house.block:
            annex = workshop = False
        elif character == Character.OLD_VILLAGE:
            workshop = house.written.get("kind") == HALL
        elif character == Character.FORTIFIED_TOWN:  # large buildings are flats or barracks there
            workshop = topo["nature"].startswith("Industriel") and usage in BUSINESS and area > 250
        elif character == Character.VALLEY:  # hotels, shops and flats are business premises as well there
            low = (topo["hauteur"] or 9) < LOW and area < 90
            annex = bool(area < 32 or topo["construction_legere"] or (usage == "Annexe" and low)) and not house.written
            hall = topo["nature"].startswith("Industriel") and area > 150
            workshop = house.written["kind"] == HALL if house.written else hall and not annex
        else:
            workshop = character == Character.BUSINESS and not annex and (area > 170 or usage in BUSINESS)
        chapel = topo["nature"] in ("Eglise", "Chapelle") and not church
        large = area > GARAGES_AREA and (topo["hauteur"] or GARAGES_HEIGHT) < GARAGES_HEIGHT
        garages = annex and large and character in WITH_BLOCKS and not (house.facades or topo["construction_legere"])
        return cls(church, chapel, annex, workshop, house.key in SHELTERS, garages)

    @property
    def sacred(self):
        return self.church or self.chapel


class Looks(NamedTuple):
    walls: Finish
    plinth: Plinth
    roof_material: str
    roof_colour: np.ndarray
    roof_edge: np.ndarray
    steps: Finish | None = None  # small walls between two roofs, when they are not like the others

    def in_stone(self):
        """The same with bare stone walls."""
        return self._replace(
            walls=self.walls._replace(colour=LIGHT_STONE * 0.85, material="v_stone"), plinth=Plinth(0, STONE)
        )


def _pick(rng, choices):
    return choices[rng.integers(len(choices))]


def _town_walls(nature, rng):
    """Coloured plaster, shutters painted or not."""
    if nature.annex and rng.random() < 0.3:
        return STONE, _pick(rng, WOODS), "v_stone"
    return _pick(rng, TOWN_PLASTERS), _pick(rng, SHUTTERS), "v_plaster"


def _walls(house, nature, rng):
    style = house.facades[0].style if house.facades else None
    colour = style.wall if style else None
    if colour is None:
        colour = _pick(rng, WOODS if nature.annex and not nature.garages and rng.random() < 0.55 else PLASTERS)
    woodwork = _pick(rng, WOODS if style is None or style.shutters is None else [style.shutters])
    if style:
        return colour, woodwork, style.material or "v_plaster"
    material = "v_plaster"
    if nature.annex and any(np.allclose(colour, wood) for wood in WOODS):
        material = "v_wood"
    elif not nature.church and rng.random() < 0.06:
        material, colour = "v_stone", STONE
    if nature.workshop:
        material, colour, woodwork = "v_metal", _pick(rng, METAL_SHEETS), linear("3c4044")
        if "wall" in house.written:
            material, colour = MATERIALS[house.written["mat"]], linear(house.written["wall"])
    return colour, woodwork, material


def _roofing(house, annex, rng):
    """Material and colour, from the aerial photo and BD TOPO."""
    c = np.clip(house.roof_tint * 0.5, 0.02, 0.75)
    redness, light = c[0] / max(c[2], 0.01), c.mean()
    if redness > 1.75:
        return "v_metal", np.clip(c * [1.0, 0.8, 0.72], 0.04, 0.4)
    if annex and rng.random() < 0.5:
        return "v_metal", np.clip(c, 0.1, 0.4)
    if redness > 1.25 and light < 0.22:
        return "v_shingle", np.clip(c, 0.08, 0.35)
    slate = str(house.topo["materiaux_de_la_toiture"] or "").startswith("2")
    if light < 0.06 or slate:
        return "v_slate", np.array([0.088, 0.096, 0.108]) * np.clip(light * 20, 0.75, 1.6)
    return "v_ribbed", np.clip(c * [0.88, 0.83, 0.75], 0.08, 0.30)


def valley_looks(house, dressing, rng):
    """Of a house, a chalet or a block of flats of the valley: its scheme decides."""
    scheme = dressing.scheme
    material, colour = _roofing(house, False, rng)
    edge = scheme.wood * 0.7 if scheme.kind != Kind.DARK else scheme.wood
    boarded = Finish(scheme.wood, scheme.walls.woodwork, "v_wood")
    return Looks(
        scheme.walls,
        dressing.plinth,
        scheme.roof or material,
        colour,
        edge,
        boarded if scheme.clad < NEVER else scheme.walls,
    )


def choose_looks(house, nature, rng):
    if house.in_old_town and not house.facades and not nature.sacred:
        colour, woodwork, material = _town_walls(nature, rng)
    else:
        colour, woodwork, material = _walls(house, nature, rng)
    if nature.church:
        colour = linear("a89a80")
    if house.facades and house.facades[0].style.plinth:
        plinth = house.facades[0].style.plinth
    elif rng.random() < 0.55 and material == "v_plaster":
        plinth = Plinth(0.75, colour * 0.72)
    else:
        plinth = Plinth(0, colour)
    roof_material, roof_colour = _roofing(house, nature.annex, rng)
    if nature.workshop and roof_material == "v_ribbed":
        roof_material = "v_metal"
    if nature.sacred:
        roof_material, roof_colour = "v_shingle", linear("6f6a62") if nature.church else linear("7a7468")
    if nature.shelter:
        roof_material, roof_colour = "v_shingle", linear("7a7064")
        colour, woodwork = linear("8a5230"), linear("7a4a2a")
    edge = linear("1d5c48") if nature.church else linear("5d4630")
    return Looks(Finish(colour, woodwork, material), plinth, roof_material, roof_colour, edge)
