"""Arms led by the hands: what a figure holds decides where its hands are, and the arms follow.

Directions of the bones, as in skeleton.py: (pictures, bones, 3, 3), whose columns are the axes of each bone.
"""

import numpy as np

from workshop.people.skeleton import ARM

FINGERS = "Finger"
MIRROR = np.diag([-1.0, 1.0, 1.0])  # left and right change places


def unit(vectors):
    return vectors / np.linalg.norm(vectors, axis=-1, keepdims=True)


def turn_about(axis, angles):
    """Rotations by these angles (rad) around one of the axes, 0 to 2."""
    c, s = np.cos(angles), np.sin(angles)
    turns = np.zeros((*np.shape(angles), 3, 3))
    turns[..., axis, axis] = 1
    a, b = (axis + 1) % 3, (axis + 2) % 3
    turns[..., a, a], turns[..., b, b] = c, c
    turns[..., b, a], turns[..., a, b] = s, -s
    return turns


def arm_of(names, side, first="UpperArm"):
    """Ranks of the bones of an arm, from this one to the finger tips."""
    parts = ARM[ARM.index(first) :]
    return [k for k, name in enumerate(names) if name.startswith(side + " ") and name[2:].startswith((*parts, FINGERS))]


def mirrored(skeleton, turns, side):
    """The same pictures, where the arm of this side does what the other one did, seen in a mirror."""
    other = "L" if side == "R" else "R"
    mine = arm_of(skeleton.names, side, "Clavicle")
    theirs = [skeleton.names.index(other + skeleton.names[bone][1:]) for bone in mine]
    axes = np.swapaxes(skeleton.turns[theirs], 1, 2) @ MIRROR @ skeleton.turns[mine]
    found = turns.copy()
    found[:, mine] = MIRROR @ turns[:, theirs] @ axes
    return found


def reach(skeleton, turns, hips, side, wrists, elbow, fingers, knuckles):
    """Puts the wrist of an arm there, picture by picture (n, 3).

    elbow: where the elbow points to; fingers: where the hand points to; knuckles: from the little finger to the index.
    """
    names = skeleton.names
    upper, fore, hand = (names.index(f"{side} {part}") for part in ARM[1:])
    lengths = [np.linalg.norm(skeleton.places[b] - skeleton.places[a]) for a, b in ((upper, fore), (fore, hand))]
    shoulder = skeleton.pose(turns, hips)[:, upper]
    way = wrists - shoulder
    distance = np.minimum(np.linalg.norm(way, axis=1), sum(lengths) * 0.998)[:, None]
    way = unit(way)
    along = (lengths[0] ** 2 + distance**2 - lengths[1] ** 2) / (2 * distance)
    aside = unit(elbow - (elbow * way).sum(1, keepdims=True) * way)
    bend = way * along + aside * np.sqrt(np.maximum(lengths[0] ** 2 - along**2, 0))
    found = turns.copy()
    for bone, end, wanted in ((upper, fore, bend), (fore, hand, way * distance - bend)):
        now = found[:, bone] @ (skeleton.turns[bone].T @ (skeleton.places[end] - skeleton.places[bone]))
        found = _turned(found, _shortest(unit(now), unit(wanted)), arm_of(names, side, names[bone][2:]))
    wanted = _frame(fingers, knuckles)
    return _turned(found, wanted @ np.swapaxes(_hand(skeleton, found, side), 1, 2), arm_of(names, side, "Hand"))


def _hand(skeleton, turns, side):
    hand, middle, index, little = (
        skeleton.names.index(f"{side} {n}") for n in ("Hand", "Finger2", "Finger1", "Finger4")
    )
    to_hand = turns[:, hand] @ skeleton.turns[hand].T
    places = skeleton.places
    return _frame(to_hand @ (places[middle] - places[hand]), to_hand @ (places[index] - places[little]))


def _frame(fingers, knuckles):
    fingers = unit(fingers)
    knuckles = unit(knuckles - (knuckles * fingers).sum(1, keepdims=True) * fingers)
    return np.stack([fingers, knuckles, np.cross(fingers, knuckles)], axis=2)


def _turned(turns, by, bones):
    found = turns.copy()
    found[:, bones] = by[:, None] @ turns[:, bones]
    return found


def _shortest(a, b):
    """The smallest rotations that bring the directions a onto b."""
    axis, cosine = np.cross(a, b), (a * b).sum(1)
    x, y, z = axis.T
    zero = np.zeros_like(x)
    cross = np.stack([zero, -z, y, z, zero, -x, -y, x, zero], axis=1).reshape(-1, 3, 3)
    return np.eye(3) + cross + cross @ cross / (1 + cosine)[:, None, None]
