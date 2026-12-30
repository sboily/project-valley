"""How a building of the valley of Serre Chevalier was built: its age, its kind, its colours, its fittings.

The modern blocks of Le Monêtier and of Briançon as well. The kinds and the colours come from street photos; the table
tables/building_styles.txt gives those of the buildings that were looked at one by one.
"""

from enum import Enum, auto
from typing import NamedTuple

import numpy as np
from scipy.spatial import cKDTree

from workshop.village.drawing.colours import linear
from workshop.village.drawing.wall import Finish

NEIGHBOURS, SAME_ESTATE = 5, 110.0  # number and distance (m) of the dated buildings that tell the age of another one
RECENT = 2005  # a large building that the tax files do not know yet
USUAL_YEAR = 1985
FLATS_AREA, FLATS_HEIGHT, FLATS_DWELLINGS = 230, 7.5, 5  # from which a building is a block of flats

SHOPS = "Commercial et services"  # in BD TOPO; hotels as well
GALLERY_AREA = 150  # from which a low one is a row of shops (m²)


class Kind(Enum):
    FARM = auto()  # old mountain house: thick walls, small windows, wooden galleries
    VILLA = auto()  # single house of 1945 to 1985: light plaster, brown wood
    CHALET = auto()  # later one: stone base, plaster, then wood
    PLAIN = auto()  # block of the fifties and sixties: rows of windows
    DECKS = auto()  # block of the sixties: balconies from one end to the other, between fins
    LOGGIAS = auto()  # block of the seventies: balconies set into a coloured frame
    PLASTERED = auto()  # block of the eighties: plaster, brown balconies
    TIMBERED = auto()  # later one: stone base, wood above, balconies on posts
    STRIPED = auto()  # later one: light plaster, strips of wood behind the balconies
    DARK = auto()  # recent hotel under dark boards
    PAINTED = auto()  # block of a town, of 1950 to 1985: plaster of two colours, small balconies one above the other


MODERN_SINCE = 1945
WING_AREA, WING_HEIGHT = 100, 9.0  # from which an annexe is the wing of a block rather than a garage (m², m)
HALL = "hall"  # in the table: a large hall, which is not drawn here

SINGLE = (Kind.FARM, Kind.VILLA, Kind.CHALET)
MODERN = (Kind.CHALET, Kind.TIMBERED, Kind.STRIPED, Kind.DARK)


class Scheme(NamedTuple):
    """Choices shared by all the walls of a building."""

    kind: Kind
    walls: Finish  # its woodwork: windows, doors and shutters
    wood: np.ndarray  # claddings and balconies
    beams: np.ndarray  # timbers under the roof
    inner: np.ndarray  # wall behind the balconies and in the loggias
    accent: np.ndarray  # second colour of the painted blocks
    stone: float  # height of the stone base, 0 without any (m)
    clad: int  # storey from which the walls are boarded; NEVER
    railing: str  # see timber.parapet
    depth: float  # of the balconies (m)
    balconies: bool  # those of a single house; False: it has none
    posts: bool  # the balconies stand on posts
    truss: bool  # exposed timbers under the gables
    motif: str  # columns of a facade of flats, see flats.py
    bay: float  # width of a column (m)
    shutters: float  # share of the windows that have some
    overhang: float  # of the roof (m)
    roof: str  # its material, when it is not the one seen from above
    shops: bool  # on the ground floor
    sign: str


NEVER = 99


def _colours(codes):
    return [linear(code) for code in codes.split()]


HONEY = _colours("a5683a b5793f 9b6236 a9703c 8e5630 b06e3c")
BROWN = _colours("5a3422 6b4028 4a2c1e 63402c 55301f 7a4a2a")
WEATHERED = _colours("6b5138 5a4634 7b6a55 4a3a2c 8a7358 8f857a")
MIXED = [*HONEY, *HONEY, *BROWN[1:4], *WEATHERED[:3]]
WALLS = {
    Kind.FARM: _colours("b5a68c c4b59a a99c86 cbbfa6 d6cbb5 beb09a 9f937f e0d6c0 d2bf9c"),
    Kind.VILLA: _colours("efe8d8 e8dcc2 dcc9a3 e9d3ac f1ede3 d9bf95 e3cfb4 cfc3ad"),
    Kind.CHALET: _colours("f0ebe0 e9dfca e2d2b4 f4f1ea d9cdb8 e6d3a8 cdbfa8"),
    Kind.PLAIN: _colours("e6dfcf d8ccb2 cfc6b4 e9ddc0 d9b98c"),
    Kind.DECKS: _colours("efe9dc f3f0e8 e4dac6"),
    Kind.LOGGIAS: _colours("d99a63 e0b27a efe6d2 d8a878 c9b899 e8dfcb"),
    Kind.PLASTERED: _colours("d8ccb2 cfc0a2 e2d3b2 e6dac2 d9b98c c9b795"),
    Kind.TIMBERED: _colours("f2eee4 ece4d4 e4d8c0 d8d2c6 e6d7b0"),
    Kind.STRIPED: _colours("f4f1ea f2eee4 ebe3d2 e8dcc0"),
    Kind.DARK: _colours("2e2825 3a302a 26272a"),
    Kind.PAINTED: _colours("efe6d2 ead9b4 e9d9c4 ddc9ae e6c9a4 e2c3ae d8cdb8 f0e8da"),
}
ACCENTS = _colours("d99e62 cf9a7c c98f5e b9a284 d8b06a c58a70 a8a08c e0b878")
WOOD = {
    Kind.FARM: WEATHERED,
    Kind.VILLA: BROWN,
    Kind.CHALET: MIXED,
    Kind.PLAIN: BROWN,
    Kind.DECKS: _colours("9a5c34 84492a a9693c"),
    Kind.LOGGIAS: _colours("3c241a 4a2c1e 55301f"),
    Kind.PLASTERED: BROWN,
    Kind.TIMBERED: [*HONEY, *BROWN[:2]],
    Kind.STRIPED: HONEY,
    Kind.DARK: _colours("2e2825 3a302a 26272a"),
    Kind.PAINTED: _colours("9fb0a2 c9c6ba 7f8a88 8a9a9c b8a48a 6f7a70"),  # painted metal
}
GREYING = 0.12
MOTIFS = {
    Kind.PLAIN: ("WWW", "WNW", "WWB"),
    Kind.DECKS: ("BBB",),
    Kind.LOGGIAS: ("LLL", "LLN", "LL"),
    Kind.PLASTERED: ("WBW", "BWW", "WB", "BWB"),
    Kind.TIMBERED: ("BBW", "BWB", "BB", "WBBW"),
    Kind.STRIPED: ("WBW", "BW", "WBBW", "BWNW"),
    Kind.DARK: ("WWW",),
    Kind.PAINTED: ("WBW", "WWB", "WBNB", "WBWW"),
}
RAILINGS = {
    Kind.FARM: ("bars",),
    Kind.VILLA: ("bars", "panel", "planks", "diagonal"),
    Kind.CHALET: ("bars", "planks", "planks", "panel"),
    Kind.PLAIN: ("planks", "panel"),
    Kind.DECKS: ("slits",),
    Kind.LOGGIAS: ("diagonal", "planks", "slits"),
    Kind.PLASTERED: ("planks", "panel", "bars"),
    Kind.TIMBERED: ("planks", "planks", "bars"),
    Kind.STRIPED: ("planks", "masonry", "bars"),
    Kind.DARK: ("planks",),
    Kind.PAINTED: ("panel", "bars", "bars"),
}


# ---------------------------------------------------------------- age
def _written_year(house):
    return int((house.topo["date_d_apparition"] or "0")[:4])


def date_houses(houses):
    """Gives a year to all the buildings: that of the tax files, else that of the buildings around."""
    dated = [house for house in houses if _written_year(house)]
    years = np.array([_written_year(house) for house in dated])
    tree = cKDTree([house.footprint.centroid.coords[0] for house in dated]) if dated else None
    for house in houses:
        house.year = _written_year(house)
        if house.year:
            continue
        unknown = house.topo["nombre_d_etages"] is None and house.topo["usage_1"] == "Indifférencié"
        if unknown and _is_large(house):
            house.year = RECENT
            continue
        house.year = USUAL_YEAR
        if tree is not None:
            found, k = tree.query(house.footprint.centroid.coords[0], NEIGHBOURS, distance_upper_bound=SAME_ESTATE)
            if np.isfinite(found).any():
                house.year = int(np.median(years[k[np.isfinite(found)]]))


# ---------------------------------------------------------------- kind
def _is_large(house):
    return house.footprint.area > FLATS_AREA and (house.topo["hauteur"] or 0) > FLATS_HEIGHT


def is_block(house):
    """Whether a building of an old village or town is modern and large, or has a line in the table."""
    topo = house.topo
    if house.written:
        return house.written.get("kind") != HALL
    if house.facades or topo["nature"] != "Indifférenciée" or topo["construction_legere"]:
        return False
    flats = _is_large(house) or (topo["nombre_de_logements"] or 0) >= FLATS_DWELLINGS
    wing = topo["usage_1"] == "Annexe" and (topo["hauteur"] or 0) > WING_HEIGHT and house.footprint.area > WING_AREA
    return (flats or wing) and house.year >= MODERN_SINCE


def _town_kind(year, draw):
    """Of a block of Briançon."""
    if year < 1984:
        return Kind.PAINTED if draw < 0.8 else Kind.LOGGIAS
    if year < 1997:
        return Kind.PAINTED if draw < 0.4 else Kind.PLASTERED
    return Kind.PLASTERED if draw < 0.4 else Kind.TIMBERED if draw < 0.7 else Kind.STRIPED


def _kind(house, in_town, rng):
    year, draw = house.year, rng.random()
    if in_town:
        return _town_kind(year, draw)
    if house.topo["usage_1"] == SHOPS and house.footprint.area > GALLERY_AREA and year > 1945:
        return Kind.PLASTERED if year < 1997 else Kind.TIMBERED
    if not _is_large(house) and (house.topo["nombre_de_logements"] or 0) < FLATS_DWELLINGS:
        return Kind.FARM if year < 1945 else Kind.VILLA if year < 1985 else Kind.CHALET
    if year < 1945:
        return Kind.FARM
    if year < 1964:
        return Kind.PLAIN if draw < 0.6 else Kind.DECKS
    if year < 1984:
        return Kind.LOGGIAS if draw < 0.45 else Kind.DECKS if draw < 0.75 else Kind.PLASTERED
    if year < 1997:
        return Kind.PLASTERED if draw < 0.7 else Kind.TIMBERED
    return Kind.TIMBERED if draw < 0.55 else Kind.STRIPED


def _pick(rng, choices):
    return choices[rng.integers(len(choices))]


def _clad(kind, storeys, rng):
    """Storey from which the walls are boarded."""
    if kind == Kind.DARK:
        return 0
    if kind == Kind.TIMBERED:
        return max(1, storeys - int(rng.integers(1, 3)))
    if kind == Kind.CHALET:
        return int(rng.choice([0, 1, 1, 1, 2, NEVER]))
    if kind == Kind.PLASTERED:
        return max(1, storeys - 1) if rng.random() < 0.5 else NEVER
    if kind == Kind.FARM:
        return max(1, storeys - 1) if rng.random() < 0.22 else NEVER
    if kind == Kind.VILLA:
        return 1 if rng.random() < 0.2 else NEVER
    return NEVER


def _stone(kind, rng):
    """Height of the stone base."""
    share, low, high = {
        Kind.CHALET: (0.55, 0.6, 2.5),
        Kind.TIMBERED: (0.8, 0.6, 2.6),
        Kind.STRIPED: (0.6, 0.5, 1.1),
        Kind.DECKS: (0.4, 0.6, 1.0),
        Kind.PLASTERED: (0.25, 0.5, 1.0),
        Kind.VILLA: (0.25, 0.5, 2.4),
    }.get(kind, (0, 0, 1))
    height = rng.uniform(low, high)
    return height if rng.random() < share else 0.0


def _seasoned(wood):
    """A little greyer: the grain of the boards adds to the warmth of their colour."""
    return wood * (1 - GREYING) + wood.mean() * GREYING


# ---------------------------------------------------------------- everything
def choose_scheme(house, storeys, written, in_town, rng):
    """storeys: above the ground, of the building; written: its line of building_styles.txt, or an empty dictionary;
    in_town: in Briançon, where the blocks are more colourful and their shops rare.
    """
    kind = Kind[written["kind"].upper()] if "kind" in written else _kind(house, in_town, rng)
    shade = rng.uniform(0.92, 1.05)

    def colour(name, choices):
        drawn = _pick(rng, choices) * shade
        return linear(written[name]) if name in written else drawn

    wall, wood = colour("wall", WALLS[kind]), _seasoned(colour("wood", WOOD[kind]))
    woodwork = colour("shutters", [wood, wood * 0.8, *BROWN[1:3]] if kind != Kind.STRIPED else [wood * 1.05])
    if kind == Kind.FARM and rng.random() < 0.15 and "wall" not in written:
        walls = Finish(linear("b0a48e"), woodwork, "v_stone")
    else:
        walls = Finish(wall, woodwork)
    light = np.maximum(wall, linear("ece6da")) if kind == Kind.LOGGIAS else wall
    clad, stone, railing = _clad(kind, storeys, rng), _stone(kind, rng), _pick(rng, RAILINGS[kind])
    motif = _pick(rng, MOTIFS.get(kind, ("W",)))
    shops = house.topo["usage_1"] == SHOPS and kind != Kind.FARM and not in_town
    posts = kind in (Kind.TIMBERED, Kind.FARM) or (kind == Kind.CHALET and rng.random() < 0.6)
    return Scheme(
        kind=kind,
        walls=walls,
        wood=wood,
        beams=linear(written["beams"]) if "beams" in written else wood * 0.85,
        inner=light,
        accent=colour("accent", ACCENTS) if kind == Kind.PAINTED else wall,
        stone=float(written.get("stone", stone)),
        clad=int(written.get("clad", clad)),
        railing=written.get("railing", railing),
        depth=float({Kind.FARM: 0.95, Kind.VILLA: 1.1}.get(kind, rng.uniform(1.3, 1.7))),
        balconies=written.get("balconies") != "0",
        posts=bool(int(written.get("posts", posts))),
        truss=kind == Kind.TIMBERED or (kind in (Kind.CHALET, Kind.STRIPED) and rng.random() < 0.4),
        motif=written.get("motif", motif),
        bay=float({Kind.LOGGIAS: 4.2, Kind.DECKS: 3.7, Kind.PLAIN: 3.0, Kind.DARK: 2.7}.get(kind, 3.4)),
        shutters=float(
            {
                Kind.DECKS: 0.1,
                Kind.DARK: 0.0,
                Kind.LOGGIAS: 0.2,
                Kind.TIMBERED: 0.6,
                Kind.PLAIN: 0.45,
                Kind.PAINTED: 0.15,
            }.get(kind, 0.85)
        ),
        overhang={Kind.CHALET: 1.15, Kind.TIMBERED: 1.35, Kind.STRIPED: 1.1, Kind.DARK: 0.3, Kind.PAINTED: 0.5}.get(
            kind, 0.9
        ),
        roof=written.get("roof", ""),
        shops=bool(int(written.get("shops", shops))),
        sign=written.get("sign", "").replace("_", " "),
    )
