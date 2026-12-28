"""Facades surveyed one by one along the road: each part of the table is placed on the real wall."""

import numpy as np

from workshop.village.drawing.colours import STONE, linear
from workshop.village.drawing.sign_sheet import shop_sign
from workshop.village.houses import church, openings, projections, towers

FIXTURES = {  # letter of the grammar, see table_reader.py: (wall, numbers) -> drawing
    "f": lambda wall, q: openings.window(wall, *q),
    "F": lambda wall, q: openings.window(wall, *q, shutters=True),
    "S": lambda wall, q: openings.closed_shutters(wall, *q),
    "P": lambda wall, q: openings.door(wall, *q),
    "p": lambda wall, q: openings.door(wall, *q, glazed=True),
    "w": lambda wall, q: openings.window(wall, *q, framed=True, rise=q[2] * 0.22),
    "V": lambda wall, q: openings.shop_window(wall, *q),
    "G": lambda wall, q: openings.garage(wall, *q),
    "N": lambda wall, q: openings.loggia(wall, *q),
    "a": lambda wall, q: openings.arched_door(wall, *q),
    "A": lambda wall, q: openings.arched_door(wall, *q, glazed=True),
    "W": lambda wall, q: openings.arched_bay(wall, *q),
    "B": lambda wall, q: projections.balcony(wall, *q[:3]),
    "b": lambda wall, q: projections.iron_balcony(wall, *q[:3]),
    "C": lambda wall, q: projections.porch(wall, *q[:3]),
    "X": lambda wall, q: projections.gallery(wall, *q),
    "L": lambda wall, q: projections.canopy(wall, *q[:3]),
    "T": lambda wall, q: projections.blind(wall, *q[:3]),
    "Y": lambda wall, q: projections.railing(wall, (q[0], q[0] + q[2]), q[1], 0.1, linear("4a372a")),
    "O": lambda wall, q: towers.round_tower(wall, *q),
    "Z": lambda wall, q: towers.square_tower(wall, *q),
    "J": lambda wall, q: church.buttress(wall, *q[:3]),
    "Q": lambda wall, q: church.portal(wall, *q[:2]),
    "M": lambda wall, q: church.splayed_window(wall, *q),
}
CLADDINGS = "KR"
OPENINGS = "fFSPpaAWwVGN"  # they must stay inside the wall
RIGID = "OJQMZ"  # their height is not adapted to that of the wall
MEASURING = "fFSPpwVA"  # openings whose top tells whether the survey is too tall for the wall


def _squeeze(facade, profile, length):
    """Factor that brings the heights of the survey back under the real roof."""
    factors = [
        (profile.height(min(max(q[0] + q[2] / 2, 0), length)) - 0.2) / (q[1] + q[3])
        for letter, q, _ in facade.parts
        if letter in MEASURING and len(q) > 3 and q[1] > 1.5
    ]
    return float(np.clip(min(factors, default=1), 0.72, 1))


def _fit(place, squeeze, profile, length, lowest):
    """Opening moved and shortened so as to hold in the wall; None when it cannot."""
    u, v, width, height = place
    u = max(0.12, min(u, length - width - 0.12))
    under_roof = min(profile.height(x) for x in (u + 0.05, u + width - 0.05, u + width / 2)) - 0.12
    height *= max(squeeze, 0.88)
    if width > length - 0.24 or v + min(height, 0.7) > under_roof:
        return None
    return [u, max(v, lowest), width, min(height, under_roof - v)]


def dress(wall, facade, profile, bottom):
    """bottom: height of the foot of the wall, in its frame."""
    squeeze = _squeeze(facade, profile, wall.length)
    wood = np.clip(wall.woodwork * 1.35, 0, 0.6) if facade.style.wood is None else facade.style.wood
    for letter, values, text in sorted(facade.parts, key=lambda part: part.letter not in CLADDINGS):
        place = list(values)
        if letter not in RIGID:
            place[1] *= squeeze
        if letter == "K":
            wall.clad(*place, "v_wood", wood, profile.outline)
        elif letter == "R":
            wall.clad(*place, "v_stone", STONE, profile.outline)
        elif letter == "E":
            shop_sign(wall, *place, text)
        else:
            if letter in OPENINGS:
                place = _fit(place, squeeze, profile, wall.length, bottom + 0.3)
            if place:
                FIXTURES[letter](wall, place)
