"""Colours and materials of a building: those of its survey, else plausible ones. The order of the draws matters."""

from typing import NamedTuple

import numpy as np

from workshop.village.drawing.colours import METAL_SHEETS, PLASTERS, STONE, WOODS, linear
from workshop.village.drawing.wall import Finish, Plinth
from workshop.village.houses.church import CHURCH

SHELTERS = ("BATIMENT0000002494003732",)  # open on all sides
BUSINESS = ("Commercial et services", "Industriel")


class Nature(NamedTuple):
    """What a building is; several may be true at the same time."""

    church: bool
    chapel: bool
    annex: bool  # shed, garage
    workshop: bool  # business premises: cladding, sectional doors
    shelter: bool

    @classmethod
    def of(cls, house, business_area):
        topo, area = house.topo, house.footprint.area
        usage = topo["usage_1"] or ""
        church = house.key == CHURCH
        annex = bool(usage == "Annexe" or area < 32 or topo["construction_legere"])
        workshop = business_area and not annex and (area > 170 or usage in BUSINESS)
        chapel = topo["nature"] in ("Eglise", "Chapelle") and not church
        return cls(church, chapel, annex, workshop, house.key in SHELTERS)

    @property
    def sacred(self):
        return self.church or self.chapel


class Looks(NamedTuple):
    walls: Finish
    plinth: Plinth
    roof_material: str
    roof_colour: np.ndarray
    roof_edge: np.ndarray


def _pick(rng, choices):
    return choices[rng.integers(len(choices))]


def _walls(house, nature, rng):
    style = house.facades[0].style if house.facades else None
    colour = style.wall if style else None
    if colour is None:
        colour = _pick(rng, WOODS if nature.annex and rng.random() < 0.55 else PLASTERS)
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


def choose_looks(house, nature, rng):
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
