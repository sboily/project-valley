"""How the traffic takes a branch that starts at a roundabout of the route, and comes back from it.

A car of the route goes round as usual, takes the exit on its right, and comes back by the same arm of the roundabout.
The lanes of the branch start and end on the lane of the route: their first points, and their last ones, are points of
the latter. That is how the game recognises them (turn_offs.gd), and makes no bend of its own there.
"""

import numpy as np
from scipy.spatial import cKDTree

from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left

SHARED = 3  # points of the lane of the route before the place where the cars leave it, or after their return
LEAVING = 14.0  # from that place to the arm of the roundabout, along the lane of the route (m)
RETURNING = 11.0  # the same, on the way back (m)
ON_ARM = 9.0  # from the ring to the place where the cars are in their lane of the arm (m)
OFF_AXIS = 1.6  # from the axis of the arm to the middle of its lanes (m)
ROUNDNESS = 0.45  # of the bend between two directions: share of the distance


def start_and_end(route_lane, arm, first, last, step):
    """What comes before the outward lane of the branch, and after its inward lane: (n, 2) places, `step` metres apart.

    route_lane: (n, 2) places of the lane of the route that passes in front of the arm; arm: axis of the road, from the
    ring to the start of the branch; first: place where the outward lane starts; last: where the inward one ends.
    """
    at_arm = int(cKDTree(route_lane).query(arm[0])[1])
    leaving, returning = at_arm - round(LEAVING / step), at_arm + round(RETURNING / step)
    arm = resample(arm, 1.0)
    left = to_the_left(tangents(arm))
    along = distances_along(arm)
    on_arm = (along >= ON_ARM) & (along < along[-1] - step)
    out, back = (arm - left * OFF_AXIS)[on_arm], (arm + left * OFF_AXIS)[on_arm][::-1]
    before, after = route_lane[leaving - SHARED : leaving + 1], route_lane[returning : returning + SHARED + 1]
    return (
        np.vstack([before, _spaced(np.vstack([before[-1:], _bend(before, out), out, first[None]]), step)]),
        np.vstack([_spaced(np.vstack([last[None], back, _bend(back, after), after[:1]]), step), after]),
    )


def _bend(before, after):
    """From the end of a line to the start of another one, in their directions, without either."""
    a, b = before[-1], after[0]
    reach = np.hypot(*(b - a)) * ROUNDNESS
    towards, from_b = (line / np.hypot(*line) for line in (before[-1] - before[-2], after[1] - after[0]))
    t = np.linspace(0, 1, 30)[1:-1, None]
    c, d = a + towards * reach, b - from_b * reach
    return a * (1 - t) ** 3 + 3 * c * t * (1 - t) ** 2 + 3 * d * t**2 * (1 - t) + b * t**3


def _spaced(line, step):
    """The same line, its points `step` metres apart or nearly, without its ends."""
    along = distances_along(line)
    wanted = np.linspace(0, along[-1], max(round(along[-1] / step), 2) + 1)[1:-1]
    return np.stack([np.interp(wanted, along, line[:, k]) for k in (0, 1)], 1)
