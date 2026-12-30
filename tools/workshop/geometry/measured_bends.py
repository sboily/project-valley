"""Bends where BD TOPO leaves the road: their centre line, measured on the aerial photographs (Lambert 93)."""

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree

from workshop.shapes.polylines import distances_along, resample

BENDS = [
    # the three hairpins below the summit, where BD TOPO cuts the corners
    [
        (968438.1, 6446145.7),
        (968444.5, 6446141.7),
        (968448.3, 6446138.1),
        (968449.7, 6446134.5),
        (968447.7, 6446131.2),
        (968443.1, 6446129.8),
        (968439.1, 6446130.5),
        (968434.3, 6446132.1),
    ],
    [
        (968405.0, 6446154.4),
        (968399.4, 6446154.4),
        (968395.2, 6446155.8),
        (968392.4, 6446159.6),
        (968392.8, 6446163.9),
        (968395.9, 6446166.9),
        (968401.0, 6446168.5),
        (968405.4, 6446169.0),
    ],
    [
        (968438.4, 6446163.3),
        (968446.2, 6446161.2),
        (968451.9, 6446162.0),
        (968454.7, 6446165.7),
        (968454.8, 6446169.1),
        (968452.6, 6446173.7),
        (968448.3, 6446177.3),
        (968444.0, 6446179.7),
        (968437.9, 6446182.5),
    ],
    # the last hairpin of the Col du Galibier: BD TOPO goes round through its car park
    [
        (968167.4, 6446337.5),
        (968158.8, 6446337.1),
        (968153.5, 6446336.0),
        (968148.4, 6446332.8),
        (968145.8, 6446327.4),
        (968147.1, 6446319.7),
        (968152.9, 6446315.4),
        (968162.3, 6446311.7),
        (968169.4, 6446309.3),
    ],
    # where the road of the Col du Granon leaves the one of Chantemerle: BD TOPO goes on to the middle of the junction
    [
        (983814.0, 6432026.6),
        (983818.5, 6432025.1),
        (983823.3, 6432025.8),
        (983827.3, 6432028.3),
        (983829.8, 6432032.3),
        (983830.4, 6432037.8),
    ],
]


def redraw(line, numbers):
    """line: one point per metre; numbers: what goes with each of them. The same, following the measured bends."""
    for bend in BENDS:
        bend = np.array(bend)
        (first, last), away = _nearest(line, bend[[0, -1]])
        if max(away) > 5:
            continue  # this road does not go there
        if first > last:
            first, last, bend = last, first, bend[::-1]
        points = np.vstack([line[first], bend[1:-1], line[last]])
        done = distances_along(points)
        curve = CubicSpline(done, points)(np.linspace(0, done[-1], 20 * len(points)))
        curve = resample(curve, 1.0)[:-1]
        nearest = first + _nearest(line[first:last], curve)[0]
        line = np.vstack([line[:first], curve, line[last:]])
        numbers = np.concatenate([numbers[:first], numbers[nearest], numbers[last:]])
    return line, numbers


def _nearest(line, places):
    away, ranks = cKDTree(line).query(places)
    return ranks, away
