"""The bones of the figures: those that the game knows, and how they carry a figure through a motion.

A motion gives the direction of each bone, whatever the figure; the length of the bones is that of the figure.
"""

from dataclasses import dataclass

import numpy as np

SIDES = "L", "R"
ARM = ("Clavicle", "UpperArm", "Forearm", "Hand")
LEG = ("Thigh", "Calf", "Foot", "Toe0")
SPINE = ("Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head")
BONES = [*SPINE, *(f"{side} {part}" for side in SIDES for part in ARM + LEG)]  # the others follow one of these
HANDS = [f"{side} Hand" for side in SIDES]
FEET = [f"{side} {part}" for side in SIDES for part in ("Foot", "Toe0")]


@dataclass
class Skeleton:
    """Bones at rest. `turns`: their axes, as columns; `places`: of their joints (m)."""

    names: list
    parents: list  # rank of the bone that carries each one; -1 for the first
    turns: np.ndarray
    places: np.ndarray

    @classmethod
    def of(cls, arrays):
        names = [str(name) for name in arrays["bones"]]
        parents = [names.index(parent) if parent else -1 for parent in map(str, arrays["parents"])]
        return cls(names, parents, arrays["turns"], arrays["places"])

    def carrier(self, bone):
        """Rank in BONES of the bone of the game that this one follows."""
        while self.names[bone] not in BONES:
            bone = self.parents[bone]
        return BONES.index(self.names[bone])

    def pose(self, turns, first):
        """Places of the joints, given the directions of the bones (n, bones, 3, 3) and the places of the first one."""
        places = np.zeros((len(turns), len(self.names), 3))
        for bone, parent in enumerate(self.parents):
            if parent < 0:
                places[:, bone] = first
            else:
                arm = self.turns[parent].T @ (self.places[bone] - self.places[parent])
                places[:, bone] = places[:, parent] + turns[:, parent] @ arm
        return places


@dataclass
class Motion:
    turns: np.ndarray  # (pictures, bones, 3, 3), in the order of the bones of a skeleton
    hips: np.ndarray  # (pictures, 3)
    seconds: float  # between the first picture and the last one, which are the same
    pace: float  # m/s

    @classmethod
    def read(cls, file, names, move, longest):
        """longest: number of pictures kept, at most."""
        with np.load(file) as arrays:
            known = [str(name) for name in arrays["bones"]]
            turns = arrays["turns"][:, [known.index(name) for name in names]]
            hips, seconds = arrays["places"][:, known.index("Pelvis")], float(arrays["seconds"])
        if move.travels:
            way = hips[-1, 2] - hips[0, 2]
            hips = hips - np.linspace(0, 1, len(hips))[:, None] * [0, 0, way]
            return cls(turns, hips - hips[0] * [1, 0, 1], seconds, way / seconds)
        kept = slice(move.start, move.start + longest)
        seconds *= (len(turns[kept]) - 1) / (len(turns) - 1)
        turns, hips = _square(_closed(turns[kept])), _closed(hips[kept])
        return cls(turns, hips - hips.mean(0) * [1, 0, 1], seconds, 0.0)

    def with_arm_of(self, other, names):
        """The same motion, with the left arm of the first picture of another one."""
        turns = self.turns.copy()
        arm = [
            bone for bone, name in enumerate(names) if name.startswith("L ") and name[2:].startswith((*ARM, "Finger"))
        ]
        chest = names.index("Neck")
        relative = other.turns[0, chest].T @ other.turns[0, arm]
        turns[:, arm] = self.turns[:, chest][:, None] @ relative
        return Motion(turns, self.hips, self.seconds, self.pace)


BLEND = 6  # pictures over which the end of a motion joins its beginning


def _closed(values):
    """The last pictures slide towards the first one, so that the motion can start again without a jump."""
    values = values.copy()
    count = min(BLEND, len(values) - 1)
    share = (np.arange(1, count + 1) / count).reshape(-1, *[1] * (values.ndim - 1))
    values[-count:] += (values[0] - values[-count:]) * share
    return values


def _square(turns):
    """Makes true rotations again of matrices that were blended."""
    u, _, v = np.linalg.svd(turns)
    return u @ v
