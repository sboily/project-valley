"""The line of a lift: its pylons, and the loop that the cable makes from one station to the other and back."""

from dataclasses import dataclass

import numpy as np

from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left
from workshop.ski_lifts import ground
from workshop.ski_lifts.survey import CABLE_CAR, CHAIRLIFT, DRAG_LIFT, GONDOLA

PACE = 4.0  # between two points of the loop (m)
SAG = 1 / 11000  # of a cable between two pylons, for the square of their distance (m per m²)
GENTLE, STEEP = 0.15, 0.8  # how fast the pylons grow away from a station, at least and at most (m per m)
STEP = 2.0  # along the line, to look for the ground that comes too close (m)


@dataclass(frozen=True)
class Build:
    """What a kind of lift has in common (m)."""

    gauge: float  # between the cable that goes up and the one that comes down
    usual: float  # height of the cable on a pylon, where nobody knows it
    lowest: float  # on a pylon
    clearance: float  # between the ground and the cable, anywhere
    station: float  # height of the cable where one gets on


BUILDS = {
    GONDOLA: Build(gauge=5.6, usual=14.0, lowest=8.0, clearance=7.0, station=5.2),
    CABLE_CAR: Build(gauge=9.0, usual=20.0, lowest=12.0, clearance=9.0, station=7.0),
    CHAIRLIFT: Build(gauge=5.2, usual=11.0, lowest=7.0, clearance=5.5, station=4.8),
    DRAG_LIFT: Build(gauge=2.6, usual=7.5, lowest=5.5, clearance=4.2, station=3.8),
}


@dataclass
class Line:
    """pylons: x, y, altitude of the ground, height of the cable above it, without the two stations;
    headings: horizontal directions towards the top, one per pylon; slopes: of the cable there;
    ends: the bottom station, then the top one, as (x, y, altitude of the ground, height of the cable);
    axis: middle of the two cables, from the bottom to the top."""

    pylons: np.ndarray
    headings: np.ndarray
    slopes: np.ndarray
    ends: np.ndarray
    axis: np.ndarray


def lay_line(lift):
    build, points = BUILDS[lift.kind], lift.pylons
    soil = ground.altitude(points[:, :2])
    soil = np.where(np.isnan(soil), points[:, 2] - build.usual, soil)
    known = np.isfinite(soil)  # neither the ground nor the cable: between the neighbours
    along = distances_along(points)
    soil = np.interp(along, along[known], soil[known])
    if soil[0] > soil[-1]:
        points, soil, along = points[::-1], soil[::-1], along[-1] - along[::-1]
    height = _heights(build, points, soil, along)
    middle = _axis(points[:, :2], soil + height, along)
    heading = tangents(points)
    slope = np.gradient(soil + height, along)
    whole = np.c_[points[:, :2], soil, height]
    return Line(whole[1:-1], heading[1:-1], slope[1:-1], whole[[0, -1]], middle)


def _heights(build, points, soil, along):
    """Of the cable above the ground, at each pylon and at both stations."""
    height = np.where(np.isnan(points[:, 2]), 0, points[:, 2] - soil)
    guessed = np.isnan(points[:, 2])
    away = np.minimum(along, along[-1] - along)  # near a station, the pylons are as low as the cable there
    lowest = np.minimum(build.lowest, build.station + away * GENTLE)
    height[~guessed] = np.clip(height, lowest, build.station + away * STEEP)[~guessed]
    height[[0, -1]] = build.station
    # a pylon that BD TOPO does not know carries the cable at least as high as its neighbours would
    if guessed[1:-1].any() and not guessed.all():
        held = ~guessed | (np.arange(len(along)) % (len(along) - 1) == 0)
        straight = np.interp(along, along[held], (soil + height)[held]) - soil
        height = np.where(guessed, np.maximum(straight, lowest), height)
        height[[0, -1]] = build.station
    elif guessed.all():
        height[1:-1] = build.usual
    return _raised(build, points, soil, along, height)


def _raised(build, points, soil, along, height):
    """The pylons on both sides of a hump are made taller until the cable clears it."""
    for left in range(len(along) - 1):
        a, b = along[left], along[left + 1]
        t = np.arange(a + STEP, b, STEP)
        if not len(t):
            continue
        share = (t - a) / (b - a)
        places = points[left, :2] + share[:, None] * (points[left + 1, :2] - points[left, :2])
        below = ground.altitude(places)
        cable = np.interp(share, [0, 1], (soil + height)[[left, left + 1]]) - _sag(t - a, b - a)
        away = np.minimum(t, along[-1] - t)
        wanted = np.minimum(build.clearance, build.station - 1 + away * GENTLE)
        missing = np.nanmax(np.r_[0, wanted - (cable - below)])
        for end in (left, left + 1):
            if 0 < end < len(along) - 1:
                height[end] += missing
    return height


def _sag(t, span):
    """Below the straight line between two pylons, t metres after the first one."""
    return 4 * SAG * t * (span - t)


def _axis(places, cable, along):
    """The cable from the bottom to the top, one point every PACE metres or so."""
    points = [np.r_[places[0], cable[0]]]
    for left in range(len(along) - 1):
        span = along[left + 1] - along[left]
        if span < 0.5:
            continue
        share = np.linspace(0, 1, max(2, round(span / PACE) + 1))[1:, None]
        a, b = np.r_[places[left], cable[left]], np.r_[places[left + 1], cable[left + 1]]
        piece = a + share * (b - a)
        piece[:, 2] -= _sag(share[:, 0] * span, span)
        points += list(piece)
    return np.array(points)


def loop_around(axis, gauge, inside):
    """The way of the cable: up on the right, half a turn around the wheel, down on the left, half a turn. The last
    point is the first one. inside: how far the wheels are beyond the ends of the axis (m), bottom and top."""
    outwards = [end - near for end, near in ((axis[0], axis[2]), (axis[-1], axis[-3]))]
    wheels = [
        np.r_[end[:2] + away[:2] / np.hypot(*away[:2]) * further, end[2]]
        for end, away, further in zip(axis[[0, -1]], outwards, inside, strict=True)
    ]
    axis = np.vstack([wheels[0]] * int(inside[0] > 0) + [axis] + [wheels[1]] * int(inside[1] > 0))
    aside = to_the_left(tangents(axis)) * gauge / 2
    up, down = axis - np.c_[aside, np.zeros(len(axis))], axis + np.c_[aside, np.zeros(len(axis))]
    loop = np.vstack([up, _turn(axis[-1], up[-1], gauge), down[::-1], _turn(axis[0], down[0], gauge), up[:1]])
    return resample(loop, PACE)


def _turn(centre, start, gauge):
    """Half a circle, counterclockwise, without its ends."""
    first = np.arctan2(*(start - centre)[1::-1])
    angles = first + np.linspace(0, np.pi, 7)[1:-1]
    return np.c_[centre[:2] + gauge / 2 * np.c_[np.cos(angles), np.sin(angles)], np.full(len(angles), centre[2])]
