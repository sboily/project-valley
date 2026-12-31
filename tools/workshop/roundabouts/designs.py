"""What stands on the island of each roundabout of the valley, measured on aerial and street photos.

Places are in metres from the centre of the roundabout, towards the east and towards the north. Names of plants: see
workshop/gardens/species.py; of sculptures: sculptures.py.
"""

from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely

NEAR = 6.0  # a design is for the roundabout whose centre is this close (m)


class Bed(NamedTuple):
    """Earth planted with flowers."""

    outline: shapely.Polygon
    flowers: tuple
    edged: bool = False  # with a low stone wall, on the side of the lawn
    spacing: float = 0.42  # between two clumps (m)


class Plant(NamedTuple):
    kind: str
    east: float
    north: float
    height: float  # m


class Sculpture(NamedTuple):
    kind: str
    east: float = 0.0
    north: float = 0.0
    heading: float = 0.0  # where it faces, in degrees from the north


@dataclass(frozen=True)
class Design:
    name: str
    centre: tuple  # Lambert-93
    radius: float | None = None  # of the island, when the maps are wrong about it (m)
    ring: float = 1.6  # width of the paved ring around the lawn (m); 0: everything is paved
    paving: str = "pavement"  # material of the ring
    mound: float | None = None  # height of the lawn in the middle (m); None: from its size
    lawn: shapely.Polygon | None = None  # when it does not fill the ring
    wall: float = 0.0  # height of the low stone wall around the lawn (m)
    beds: tuple = ()
    plants: tuple = ()
    sculptures: tuple = ()
    heart: shapely.Polygon | None = None  # the lawn once it is laid, in Lambert-93


def disc(east, north, radius, across=None, turn=0.0):
    """Circle, or ellipse: across, its other half axis; turn: of the first one, in degrees from the east."""
    circle = shapely.affinity.scale(shapely.Point(0, 0).buffer(1), radius, across or radius)
    return shapely.affinity.translate(shapely.affinity.rotate(circle, turn, origin=(0, 0)), east, north)


def ring(outer, inner):
    return disc(0, 0, outer).difference(disc(0, 0, inner))


def segment(radius, start, end, bulge=0.0):
    """Between a circle and the curve that joins two of its points, given by their bearings (degrees). bulge: of this
    curve towards the centre (m)."""
    bearings = np.radians(np.linspace(start, end, 24))
    circle = np.c_[np.sin(bearings), np.cos(bearings)] * radius
    a, b = circle[-1], circle[0]
    share = np.linspace(0, 1, 12)[1:-1, None]
    middle = (a + b) / 2
    curve = a * (1 - share) + b * share - middle / np.hypot(*middle) * bulge * np.sin(share * np.pi)
    return shapely.Polygon([*circle, *curve])


PERENNIALS = ("lavender", "cosmos", "rudbeckia", "lupins", "pink_mound", "yellow_mound", "meadow")
ORANGE_AND_RED = ("yellow_mound", "red_mound")

DESIGNS = (
    # Laid in 2025: no photo shows it finished. An alpine garden, like those of the other entrances of the village.
    Design(
        "Le Monêtier",
        (977325, 6436561),
        paving="setts",
        mound=1.1,
        wall=0.35,
        beds=(
            Bed(disc(-4.5, 2.5, 3.0, 1.7, 30), ("lupins", "cosmos", "lavender")),
            Bed(disc(4.2, -3.4, 2.8, 1.5, 25), ("lavender", "rudbeckia", "pink_mound")),
            Bed(disc(2.8, 5.2, 2.2, 1.3, -20), ("red_mound", "pink_mound", "yellow_mound")),
            Bed(segment(10.2, 200, 250, 0.4), ("meadow", "meadow", "cosmos")),
        ),
        plants=(
            Plant("spruce", -1.6, 5.4, 6.5),
            Plant("mountain_pine", 5.8, 2.4, 1.6),
            Plant("mountain_pine", -6.6, -2.2, 1.4),
            Plant("mountain_pine", 0.8, -6.6, 1.5),
            Plant("birch", 1.6, 0.6, 7.5),
            Plant("birch", 0.4, 2.0, 6.4),
        ),
        sculptures=(Sculpture("rocks", -2.4, -1.4, 40), Sculpture("rocks", 3.4, 2.0, 200)),
    ),
    Design(
        "Villeneuve, Le Pontillas bridge",
        (980372, 6433955),
        radius=5.4,
        ring=1.4,
        mound=0.35,
        beds=(Bed(disc(0, 0, 3.2), ("lavender", "pink_mound", "meadow", "yellow_mound"), spacing=0.5),),
        plants=(
            Plant("mountain_pine", 0.6, 0.8, 1.2),
            Plant("yellow_shrub", -1.6, -0.6, 0.9),
            Plant("purple_shrub", 1.2, -1.6, 1.0),
        ),
    ),
    Design(
        "Villeneuve, Pré Long",
        (980773, 6433702),
        ring=0.0,
        mound=2.1,
        beds=(
            Bed(disc(4.2, 1.2, 2.4, 1.2, 10), ("meadow", "cosmos", "lavender")),
            Bed(disc(6.8, 4.6, 1.5, 1.0, 60), ("yellow_mound", "red_mound", "cosmos")),
        ),
        plants=(
            Plant("pine", 1.4, 13.0, 13.0),
            Plant("pine", -12.0, 7.6, 11.0),
            Plant("birch", -5.0, 5.6, 13.5),
            Plant("birch", -8.0, 3.6, 11.5),
            Plant("maple", 10.0, 8.4, 9.5),
            Plant("maple", 6.4, 11.0, 9.0),
            Plant("pine", 2.6, -3.4, 12.5),
            Plant("birch", 5.8, -2.6, 11.0),
            Plant("pine", -2.0, -7.8, 13.5),
            Plant("birch", 0.6, -6.2, 12.0),
            Plant("maple", -3.4, -12.6, 9.0),
            Plant("purple_ball_tree", 11.6, 0.6, 3.4),
            Plant("purple_ball_tree", 12.8, -1.6, 3.0),
            Plant("clipped_bush", -0.4, 1.8, 1.4),
            Plant("clipped_bush", 6.4, 0.4, 1.1),
            Plant("clipped_bush", -5.8, 0.6, 1.5),
            Plant("purple_shrub", 1.6, 6.4, 1.8),
            Plant("purple_shrub", 8.2, 2.6, 1.2),
            Plant("mountain_pine", 3.4, -6.2, 1.5),
            Plant("yellow_shrub", -8.8, -1.0, 1.4),
        ),
        sculptures=(Sculpture("flower_cart", 4.2, 4.2, 235),),
    ),
    Design(
        "Villeneuve, L'Aravet",
        (980532, 6433821),
        ring=0.0,
        mound=0.0,
        sculptures=(Sculpture("planter", -1.2, 1.2, 40), Sculpture("planter", 1.3, -0.7, 40)),
    ),
    Design(
        "Chantemerle",
        (983411, 6432156),
        ring=1.5,
        mound=1.0,
        beds=(
            Bed(disc(0.4, 0.2, 1.7), ("rudbeckia", "lupins", "cosmos"), spacing=0.36),
            Bed(disc(3.0, 1.6, 1.5, 0.8, 20), ("rudbeckia", "cosmos", "pink_mound"), spacing=0.36),
            Bed(disc(-2.6, 2.4, 1.3, 0.8, -40), ("rudbeckia", "lupins", "yellow_mound"), spacing=0.36),
        ),
        plants=(Plant("clipped_bush", 4.4, 2.6, 1.0), Plant("clipped_bush", -3.8, 3.4, 0.9)),
        sculptures=(Sculpture("bouquet"), Sculpture("ribbons")),
    ),
    Design(
        "Saint-Chaffrey",
        (984935, 6431326),
        ring=0.7,
        mound=1.5,
        beds=(
            Bed(segment(15.6, 14, 76, 0.6), PERENNIALS, edged=True, spacing=0.46),
            Bed(segment(15.6, 204, 268, 0.8), PERENNIALS, edged=True, spacing=0.46),
            Bed(disc(-0.6, 2.4, 2.6, 1.3, 70), ("rudbeckia", "yellow_mound", "lavender")),
            Bed(disc(-7.6, 2.0, 2.2, 1.0, 100), ("yellow_mound", "red_mound", "meadow")),
        ),
        plants=(
            Plant("mountain_pine", -8.4, 4.4, 2.6),
            Plant("maple", -9.2, -0.6, 3.6),
            Plant("clipped_bush", -7.6, -2.2, 1.3),
            Plant("mountain_pine", 2.8, -6.2, 2.0),
            Plant("mountain_pine", 6.2, -7.4, 2.4),
            Plant("clipped_bush", 4.6, -9.2, 1.5),
            Plant("purple_shrub", 11.0, -2.2, 1.6),
            Plant("clipped_bush", 0.6, -12.6, 1.2),
            Plant("yellow_shrub", -5.0, -12.2, 1.3),
        ),
        sculptures=(Sculpture("horns"),),
    ),
    Design(
        "Saint-Chaffrey, Chantoiseau",
        (985565, 6430741),
        ring=0.0,
        mound=0.0,
        sculptures=(Sculpture("posts"),),
    ),
    Design(
        "Entrance of Briançon",
        (986297, 6429501),
        ring=1.3,
        paving="setts",
        mound=0.7,
        wall=0.4,
        beds=(
            Bed(disc(-2.6, 7.2, 1.9, 1.0, 35), ("rudbeckia", "yellow_mound"), spacing=0.36),
            Bed(disc(-6.4, 5.4, 1.7, 0.9, 45), ORANGE_AND_RED, spacing=0.34),
            Bed(disc(-8.6, 2.4, 1.2, 0.7, 60), ("lavender",), spacing=0.32),
            Bed(disc(-9.4, -1.6, 2.0, 0.5, 100), ORANGE_AND_RED, spacing=0.34),
            Bed(disc(7.6, -4.6, 1.8, 0.9, 40), ("cosmos", "yellow_mound", "pink_mound"), spacing=0.36),
        ),
        plants=(
            Plant("maple", 4.9, 5.5, 11.0),
            Plant("maple", 1.0, 8.6, 11.5),
            Plant("cedar", -5.2, -1.6, 13.0),
            Plant("dark_spruce", -0.8, -4.6, 13.5),
            Plant("dark_spruce", 2.8, -6.4, 11.5),
            Plant("yellow_shrub", 5.8, -7.4, 1.9),
            Plant("yellow_shrub", 8.4, -2.0, 1.3),
            Plant("mountain_pine", 4.4, -1.0, 1.7),
            Plant("clipped_bush", -1.2, 4.0, 1.6),
            Plant("purple_shrub", 2.4, 2.0, 1.8),
        ),
        sculptures=(Sculpture("mast_of_floodlights", -0.4, 0.2),),
    ),
    Design(
        "Briançon, Les Escartons",
        (987530, 6429110),
        ring=0.6,
        mound=0.35,
        lawn=disc(0.6, 2.4, 7.2, 4.6),
        beds=(
            Bed(disc(1.6, -0.9, 3.6, 1.1, 4), ("yellow_mound", "yellow_mound", "red_mound"), spacing=0.34),
            Bed(disc(1.4, 0.9, 3.4, 0.9, 4), ("pink_mound", "pink_mound", "red_mound"), spacing=0.34),
            Bed(disc(1.4, 2.4, 3.2, 0.7, 4), ("lavender",), spacing=0.32),
        ),
        plants=(
            Plant("maple", 2.6, 5.4, 6.8),
            Plant("maple", 4.8, 4.2, 6.2),
            Plant("maple", -0.6, 5.8, 6.4),
            Plant("thuja", -3.0, 3.6, 5.2),
            Plant("clipped_bush", -1.6, 1.8, 1.2),
            Plant("purple_shrub", -4.4, 2.8, 2.0),
        ),
        sculptures=(Sculpture("statue", -4.2, 0.2, 240), Sculpture("mast_of_lanterns", 0.2, 3.4)),
    ),
    Design(
        "Briançon, car park",
        (986323, 6429340),
        ring=0.0,
        mound=0.0,
        sculptures=(Sculpture("rocks", 0.5, -0.4, 30), Sculpture("planter", -1.0, 0.6, 120)),
    ),
    Design(
        "Briançon, La Bérard",
        (986448, 6429284),
        ring=1.2,
        mound=0.5,
        lawn=shapely.union_all([disc(0.4, -0.6, 7.7, 6.0, -25), disc(-1.6, -1.0, 6.0)]),
        beds=(
            Bed(ring(2.3, 1.75), ("yellow_mound",), spacing=0.32),
            Bed(ring(1.75, 0.95), ("red_mound",), spacing=0.32),
            Bed(disc(0, 0, 0.95), ("yellow_mound", "rudbeckia"), spacing=0.32),
        ),
    ),
)


def design_at(centre):
    """The design of the roundabout whose centre is there, None for those that have nothing special."""
    return next((design for design in DESIGNS if np.hypot(*(np.asarray(centre) - design.centre)) < NEAR), None)
