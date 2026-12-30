"""What the street photos show and the maps do not say: how the guardrails are made, where the road has no lines.

A stretch goes from one place of the route to another, in km. Everywhere else, the guardrails are made of steel, or are
railings where people walk.
"""

from typing import NamedTuple

import numpy as np

from workshop.frame import STEP
from workshop.paths import BRANCH

STEEL, RAILING, LOGS = "steel", "railing", "logs"
PARAPET, STONE_WALL, BLOCKS = "parapet", "stone wall", "stone blocks"
LEFT, RIGHT = 1, -1


class Stretch(NamedTuple):
    start: float
    end: float
    style: str


GUARDRAILS = {
    LEFT: (
        Stretch(14.80, 14.95, PARAPET),
        Stretch(17.85, 18.20, PARAPET),
        Stretch(29.53, 29.95, PARAPET),
        Stretch(36.50, 36.76, PARAPET),
        # the climb to the Chambon dam, above the gorge of the Romanche
        Stretch(54.40, 55.07, PARAPET),
        Stretch(55.07, 55.20, LOGS),
        Stretch(55.50, 55.88, PARAPET),
        Stretch(55.88, 56.27, BLOCKS),
        Stretch(56.27, 56.63, LOGS),
        Stretch(56.63, 56.70, PARAPET),
        Stretch(56.70, 58.05, LOGS),
        Stretch(58.05, 58.67, PARAPET),
        Stretch(58.67, 58.72, LOGS),
        Stretch(58.72, 58.90, PARAPET),
        Stretch(58.90, 58.95, BLOCKS),
        Stretch(58.95, 59.03, LOGS),
        Stretch(59.03, 59.15, BLOCKS),
        Stretch(59.15, 59.30, STONE_WALL),
        Stretch(59.48, 59.57, PARAPET),
        Stretch(59.57, 59.78, BLOCKS),
        Stretch(59.78, 59.92, PARAPET),
        Stretch(59.92, 60.08, BLOCKS),
        Stretch(60.08, 60.13, PARAPET),
        Stretch(60.13, 60.40, BLOCKS),
        Stretch(61.60, 62.78, LOGS),
        Stretch(62.78, 62.87, PARAPET),
        # after the lake
        Stretch(78.20, 78.36, STONE_WALL),
        Stretch(90.70, 90.80, PARAPET),
        Stretch(97.79, 97.88, PARAPET),
    ),
    RIGHT: (
        Stretch(14.80, 15.28, PARAPET),
        Stretch(15.77, 15.98, PARAPET),
        Stretch(22.95, 23.55, PARAPET),
        Stretch(24.50, 25.90, PARAPET),
        Stretch(25.93, 26.20, PARAPET),
        Stretch(29.50, 29.90, PARAPET),
        Stretch(36.55, 36.86, PARAPET),
        Stretch(50.50, 52.32, PARAPET),
        Stretch(61.48, 61.70, LOGS),
        # along the lake, then up the valley
        Stretch(63.47, 63.80, PARAPET),
        Stretch(64.70, 65.76, PARAPET),
        Stretch(66.02, 66.11, PARAPET),
        Stretch(66.65, 67.10, PARAPET),
        Stretch(67.42, 67.60, PARAPET),
        Stretch(69.95, 71.03, PARAPET),
        Stretch(73.13, 73.50, PARAPET),
        Stretch(74.38, 74.62, PARAPET),
        Stretch(74.73, 74.92, PARAPET),
        Stretch(75.04, 75.20, PARAPET),
        Stretch(77.84, 78.36, STONE_WALL),
        Stretch(78.36, 78.60, PARAPET),
        Stretch(82.76, 82.82, PARAPET),
        Stretch(93.45, 93.92, PARAPET),
        Stretch(96.28, 96.42, PARAPET),
        Stretch(97.22, 97.36, PARAPET),
        Stretch(99.55, 99.97, PARAPET),
        Stretch(101.95, 102.20, LOGS),
        Stretch(106.50, 106.74, LOGS),
    ),
}


ON_BRANCH = {
    "galibier": {LEFT: (), RIGHT: ()},
    # the only real one, below Villard-Laté, is made of logs; the others, that the game adds, look like it
    "granon": {LEFT: (Stretch(0, 12, LOGS),), RIGHT: (Stretch(0, 12, LOGS),)},
}  # km from the start of the branch
UNPAINTED = {"granon": (0.43, 12)}  # km from the start of the branch


def styles_along(side, route):
    """The style of the guardrail from each point of the route to the next, on one side."""
    styles = np.full(len(route.axis), STEEL, object)
    for stretch, rails in zip(route.stretches(), (GUARDRAILS, ON_BRANCH.get(BRANCH)), strict=False):
        for start, end, style in rails[side]:
            styles[stretch][round(start * 1000 / STEP) : round(end * 1000 / STEP)] = style
    return styles


def painted(route):
    """For each point of the route, whether lines are painted on the road there."""
    lines = np.ones(len(route.axis), bool)
    if BRANCH in UNPAINTED:
        start, end = (round(km * 1000 / STEP) for km in UNPAINTED[BRANCH])
        lines[route.stretches()[-1]][start:end] = False
    return lines
