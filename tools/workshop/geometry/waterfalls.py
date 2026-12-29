"""The waterfalls seen from the route: the sheets of water that the game sets in motion (src/world/waterfalls.gd).

Writes waterfalls.json. The water leaves the lip, falls as a thrown stone does, and slides wherever it touches the rock.
A sheet is a grid of points, from the lip down to the foot.
"""

import json
from typing import NamedTuple

import numpy as np

from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.paths import ASSETS
from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left

FILE = ASSETS / "waterfalls.json"
STEP = 0.5  # along the path, seen from above (m)
ROW = 3.0  # between two rows of points, along the water (m)
COLUMN = 1.6  # between two columns, where the sheet is at its widest (m)
OFF_THE_ROCK = 0.55  # thickness of the water where it slides (m)
SPEED = 2.4  # of the water, horizontally, when it leaves the rock (m/s)
GRAVITY = 9.81
BULGE = 0.5  # of the middle of a sheet compared with its edges (m)


class Sheet(NamedTuple):
    path: tuple  # seen from above, from the lip to the foot (Lambert-93)
    widths: tuple  # at the lip, at the foot (m)
    strength: float  # 1: a white sheet; much less: threads of water on the wet rock


class Waterfall(NamedTuple):
    name: str
    sheets: tuple


WATERFALLS = (
    Waterfall(  # 250 m high, km 67.5; it opens like a veil
        "Le Voile de la Mariée",
        (
            Sheet(
                ((950795, 6443199), (950788, 6443178), (950782, 6443155), (950784, 6443125), (950788, 6443097)),
                (5, 21),
                1,
            ),
            Sheet(((950796, 6443197), (950793, 6443170), (950795, 6443140), (950801, 6443110)), (4, 17), 0.6),
            Sheet(((950797, 6443196), (950801, 6443166), (950811, 6443136), (950823, 6443108)), (3, 20), 0.35),
        ),
    ),
    Waterfall(  # at the bottom of its gorge, above Les Fréaux, km 75.6
        "Le Saut de la Pucelle",
        (Sheet(((958498, 6443986), (958500, 6443940), (958502, 6443895), (958509, 6443846)), (5, 9), 0.85),),
    ),
)


def write_waterfalls(ground, say):
    """ground: altitude of the soil of the game at some places."""
    content = []
    for waterfall in WATERFALLS:
        sheets = [_lay(sheet, ground) for sheet in waterfall.sheets]
        content.append(dict(name=waterfall.name, sheets=sheets))
        altitudes = [row[1][1] for sheet in sheets for row in (sheet["points"][0], sheet["points"][-1])]
        say(f"{waterfall.name}: {max(altitudes) - min(altitudes):.0f} m high")
    FILE.write_text(json.dumps(content, ensure_ascii=False, separators=(",", ":")))


def _lay(sheet, ground):
    """The points of a sheet, row by row, and how far the water has fallen at each row."""
    path = resample(np.array(sheet.path, float), STEP)
    path = np.stack([np.convolve(np.pad(axis, 8, "edge"), np.ones(17) / 17, "valid") for axis in path.T], 1)
    across = to_the_left(tangents(path))
    down = distances_along(path) / distances_along(path)[-1]
    half_width = np.interp(down, [0, 0.12, 1], [sheet.widths[0], np.mean(sheet.widths), sheet.widths[1]]) / 2
    shares = np.linspace(-1, 1, max(3, int(np.ceil(max(sheet.widths) / COLUMN))) + 1)
    columns = [path + across * (share * half_width)[:, None] for share in shares]
    rocks = np.stack([ground(*column.T) for column in columns], 1)
    heights = np.stack([_fall(rock) for rock in rocks.T], 1)
    # the columns fall together, each at least as high as the rock
    together = np.stack([np.convolve(np.pad(row, 1, "edge"), (0.25, 0.5, 0.25), "valid") for row in heights])
    heights = np.maximum(together, rocks + OFF_THE_ROCK) + BULGE * (1 - shares**2)
    middle = np.c_[path, heights.mean(1)]
    fallen = np.r_[0, np.cumsum(np.linalg.norm(np.diff(middle, axis=0), axis=1))]
    wanted = np.linspace(0, fallen[-1], int(fallen[-1] / ROW) + 1)
    ranks = np.interp(wanted, fallen, np.arange(len(fallen)))
    # row, column, (x, y, altitude)
    points = np.stack([_between(np.c_[column, heights[:, n]], ranks) for n, column in enumerate(columns)], 1)
    in_game = np.stack([points[..., 0] - ORIGIN_EAST, points[..., 2], ORIGIN_NORTH - points[..., 1]], -1)
    return dict(
        strength=sheet.strength,
        fallen=np.round(wanted, 1).tolist(),
        width=np.round(np.interp(ranks, np.arange(len(path)), 2 * half_width), 1).tolist(),
        points=np.round(in_game, 2).tolist(),
    )


def _between(points, ranks):
    known = np.arange(len(points))
    return np.stack([np.interp(ranks, known, axis) for axis in points.T], 1)


def _fall(rock):
    """Height of the water above each step of the path: on the rock, or thrown off it."""
    water = np.empty(len(rock))
    left, start = 0, rock[0] + OFF_THE_ROCK  # where the water last touched the rock
    for k, height in enumerate(rock + OFF_THE_ROCK):
        time = (k - left) * STEP / SPEED
        water[k] = start - GRAVITY / 2 * time**2
        if water[k] <= height:
            water[k], left, start = height, k, height
    return water
