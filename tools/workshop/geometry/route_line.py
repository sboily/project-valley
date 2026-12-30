"""Plan of the route: its axis, drawn from the segments of BD TOPO that it follows, then its width and its lanes.

The segments are put end to end, smoothed as a road is, and cut every STEP metres.
"""

from dataclasses import dataclass

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d, median_filter
from scipy.spatial import cKDTree

from workshop.geometry import measured_bends
from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left

# standard deviations of the smoothing, in points 1 m apart
SMOOTH, SMOOTH_IN_ROUNDABOUT, SMOOTH_SHARP_BEND = 6, 2.2, 9.5
SMOOTH_HAIRPIN = 3  # of a mountain pass: the road does turn as short as that
SHARP_BEND = 11  # radius under which a bend is widened: a car could not take it without touching the pavement (m)
LINK_REACH = 14  # length taken from both carriageways to link them (m)
LANE = 3.6  # usual width of a lane, from which the number of lanes is deduced (m)
NARROWEST = 5.8  # two-way roadway, for cars that meet (m)
NARROW_ROADS = {"granon": 4.9}  # side roads where it is less: this one is 4 m wide in reality (m)
SHOULDER = 0.9  # paved width added to the width given by BD TOPO, for both sides together (m)
# Between two points of the axis: STEP, but for a hair (m). This is what came out of the first route published. With any
# other value all the points would slide a little, and players would have to download everything again.
SPACING = 3.0000271015923747
HAIRPIN = 13  # radius under which the road of a pass is wider (m)
WIDER_IN_HAIRPIN = 3.2  # by this much (m)
FLARE = 1.25  # widening of each half of the road at the entrance of a roundabout (m)


@dataclass
class RouteLine:
    """One value every STEP metres along the route."""

    axis: np.ndarray  # (n, 2) places
    tangent: np.ndarray
    left: np.ndarray
    segment: np.ndarray  # rank of the BD TOPO segment it lies on
    tree: cKDTree  # of the axis

    def beside(self, offset):
        """Line `offset` metres to the left of the axis: a number, or a value for each point."""
        return self.axis + self.left * np.broadcast_to(offset, len(self.axis))[:, None]


@dataclass
class CrossSection:
    """What the road is like from one side to the other, at each point of the route."""

    full_width: np.ndarray  # of the roadway (m)
    lanes: np.ndarray
    one_way: np.ndarray
    in_roundabout: np.ndarray
    half_width: np.ndarray  # of what is paved (m)


def draw_line(segments, path, mountain_pass=False):
    """Axis of the route; path: (rank of the segment, 1 or -1: direction in which it is followed)."""
    raw, numbers = _end_to_end(segments, path)
    if mountain_pass:
        raw, numbers = measured_bends.redraw(raw, numbers)
    in_roundabout = np.array([float(segments[n].roundabout) for n in numbers])
    line = _smoothed(raw, in_roundabout, SMOOTH_HAIRPIN if mountain_pass else SMOOTH_SHARP_BEND)
    done = distances_along(line)
    wanted = np.arange(int(done[-1] / SPACING) + 1) * SPACING  # what is left at the end, less than a step, is dropped
    axis = np.stack([np.interp(wanted, done, line[:, k]) for k in (0, 1)], 1)
    nearest = np.clip(np.searchsorted(done, wanted), 0, len(numbers) - 1)
    tangent = tangents(axis)
    return RouteLine(axis, tangent, to_the_left(tangent), numbers[nearest], cKDTree(axis))


def moved_to(axis, line):
    """The same line, whose points have been moved to `axis`."""
    tangent = tangents(axis)
    return RouteLine(axis, tangent, to_the_left(tangent), line.segment, cKDTree(axis))


def _end_to_end(segments, path):
    """The segments of the path, one point per metre, and the rank of the segment of each point."""
    pieces, numbers = [], []
    for n, direction in path:
        piece = resample(segments[n].points[::direction, :2], 1.0)[:-1]
        pieces.append(piece)
        numbers.append(np.full(len(piece), n))
    for m, (n, _) in enumerate(path):
        if segments[n].nature == "Liaison" and 0 < m < len(pieces) - 1:
            _link_carriageways(pieces, numbers, m, n)
    return np.vstack(pieces), np.concatenate(numbers)


def _link_carriageways(pieces, numbers, m, n):
    """Link between two neighbouring carriageways (piece m, segment n), lengthened into a U-turn that can be driven."""
    for neighbour, kept in ((m - 1, slice(None, -LINK_REACH)), (m + 1, slice(LINK_REACH, None))):
        if len(pieces[neighbour]) > 30:
            pieces[neighbour], numbers[neighbour] = pieces[neighbour][kept], numbers[neighbour][kept]
    start, end = pieces[m - 1][-1], pieces[m + 1][0]
    count = max(2, int(np.hypot(*(end - start))))
    pieces[m] = start + (end - start) * (np.arange(1, count) / count)[:, None]
    numbers[m] = np.full(count - 1, n)


def _smoothed(raw, in_roundabout, sharp_bend):
    """Smoothed line, but true to the circle in the roundabouts; sharp_bend: smoothing of the sharp angles."""

    def smoothed(deviation):
        return np.stack([gaussian_filter1d(raw[:, k], deviation, mode="nearest") for k in (0, 1)], 1)

    circle = gaussian_filter1d(np.convolve(in_roundabout, np.ones(9), "same").clip(0, 1), 4)[:, None]
    line = smoothed(SMOOTH) * (1 - circle) + smoothed(SMOOTH_IN_ROUNDABOUT) * circle
    sharp = (_curvature(line) > 1 / SHARP_BEND) & (circle[:, 0] < 0.02)
    wide = gaussian_filter1d(np.convolve(sharp, np.ones(45), "same").clip(0, 1), 6)[:, None] * (1 - circle)
    return line * (1 - wide) + smoothed(sharp_bend) * wide


def _curvature(line):
    speed = np.gradient(line, axis=0)
    heading = np.unwrap(np.arctan2(speed[:, 1], speed[:, 0]))
    return np.abs(np.gradient(gaussian_filter1d(heading, 1.5))) / np.maximum(np.hypot(*speed.T), 0.2)


def widen_hairpins(line, section):
    """Two cars need more room to meet in a hairpin than on a straight road."""
    turning = (_curvature(line.axis) > 1 / HAIRPIN).astype(float)
    wider = WIDER_IN_HAIRPIN * gaussian_filter1d(np.convolve(turning, np.ones(3), "same").clip(0, 1), 1.5)
    section.full_width = section.full_width + wider
    section.half_width = section.half_width + wider / 2


def cross_section(segments, line, narrowest=NARROWEST):
    """Widths and lanes given by BD TOPO, without the brief changes and never too narrow to be driven."""
    along = [segments[n] for n in line.segment]
    full_width = median_filter(np.array([s.full_width for s in along]), 9, mode="nearest")
    one_way = median_filter(np.array([s.one_way for s in along]).astype(int), 9, mode="nearest").astype(bool)
    in_roundabout = np.array([s.roundabout for s in along])
    full_width = np.where(
        in_roundabout,
        np.maximum(full_width + 0.4, 6.2),
        np.where(one_way, np.maximum(full_width, 3.8), np.maximum(full_width, narrowest)),
    )
    two_way_lanes = np.where(full_width > 9.4, 3, 2)
    one_way_lanes = np.clip(np.round(full_width / LANE), 1, 3)
    lanes = np.where(in_roundabout, 1, np.where(one_way, one_way_lanes, two_way_lanes)).astype(int)
    return CrossSection(full_width, lanes, one_way, in_roundabout, paved_half_width(full_width))


def paved_half_width(full_width):
    return gaussian_filter1d(full_width + SHOULDER, 5) / 2


def cross_roundabouts(line, section, roundabouts):
    """Notes where the route meets each roundabout, widens the road at the entrances; returns the splitter islands."""
    islands = []
    for roundabout in roundabouts:
        from_centre = np.hypot(*(line.axis - roundabout.centre).T)
        roundabout.on_axis = np.flatnonzero(np.abs(from_centre - roundabout.radius) < 1.6)
        roundabout.on_route = len(roundabout.on_axis) > 3 and section.in_roundabout[roundabout.on_axis].any()
        if not roundabout.on_route:
            continue
        roundabout.entry, roundabout.exit = int(roundabout.on_axis.min()), int(roundabout.on_axis.max())
        for k, direction in ((roundabout.entry, -1), (roundabout.exit, 1)):
            island = _flare(line, section, roundabout, k, direction)
            if island is not None:
                islands.append(island)
    return islands


def _flare(line, section, roundabout, k, direction):
    """Widens the road from the edge of the ring, going away from it (direction: -1 or 1) from the point k. Returns the
    splitter island, or None where there is no room for one.
    """
    n = len(line.axis)
    edge = roundabout.radius + roundabout.full_width / 2
    while 0 < k < n - 1 and np.hypot(*(line.axis[k] - roundabout.centre)) < edge + 1.2:
        k += direction
    if not 12 < k < n - 12 or section.one_way[k] or section.one_way[k + 4 * direction]:
        return None
    flared = np.arange(k - 2 * direction, k + 11 * direction, direction)
    section.half_width[flared] += np.r_[np.full(6, FLARE), np.linspace(FLARE, 0, 7)]
    i = np.arange(k, k + 6 * direction, direction)
    half = np.linspace(1.05, 0.3, 6)[:, None]
    return shapely.Polygon(np.vstack([line.axis[i] + line.left[i] * half, (line.axis[i] - line.left[i] * half)[::-1]]))
