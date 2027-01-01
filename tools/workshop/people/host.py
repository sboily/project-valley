"""Step "host": the person who welcomes the player at the chalet, and hands them the keys.

They come with the program, not with the scenery: see roles.py. In host.json, for each picture of the motion "give",
the place of the keys in their hand ("grips"). They are drawn by godot/src/chalet/chalet_host.gd.
"""

import numpy as np

from workshop.people.arms import reach
from workshop.people.cast import EXTRACTED, HOST, HOST_MOVES
from workshop.people.figure import Figure
from workshop.people.roles import Part, between, pictures_at, smooth, write
from workshop.people.skeleton import BONES, Motion

LONGEST = 120  # pictures of a motion
RATE = 15  # pictures per second of the motion made here
OFFERED = np.array([-0.10, 1.27, 0.46])  # where the wrist goes, from the feet (m)
REACHING, HOLDING, RETURNING = 0.9, 2.3, 0.9  # (s)
FINGERS = np.array([0.18, 0.02, 1.0])  # the hand points there, on its edge: the keys hang from the fingers
KNUCKLES = np.array([-0.25, 1.0, 0.0])  # from the little finger to the index
ELBOW = np.array([-0.55, -1.0, -0.45])
IN_FINGERS = 0.135  # the keys, from the wrist (m)


def main():
    figure = Figure(HOST.key)
    names = figure.skeleton.names
    stand, wave, walk, talk = (
        Motion.read(EXTRACTED / f"m_{move.name}.npz", names, move, LONGEST) for move in HOST_MOVES
    )
    levels = figure.meshes(stand)
    parts = [
        Part(name, motion, figure.carried(motion), {})
        for name, motion in (("stand", stand), ("wave", wave), ("walk", walk), ("talk", talk))
    ]
    give = _give(figure.skeleton, stand)
    pose = figure.carried(give)
    parts.append(Part("give", give, pose, dict(grips=_keys(figure.skeleton, pose).round(4).tolist())))
    write("host", HOST, levels, parts)


def _give(skeleton, stand):
    """The right hand comes forward, stays there, and goes back."""
    size = skeleton.places[skeleton.names.index("Pelvis"), 1] / stand.hips[:, 1].max()
    stand = Motion(stand.turns, stand.hips * size, stand.seconds, 0.0)
    seconds = REACHING + HOLDING + RETURNING
    time = np.linspace(0, seconds, round(seconds * RATE) + 1)
    turns, hips = pictures_at(stand, np.minimum(time, stand.seconds))
    out = smooth(time / REACHING) * smooth((seconds - time) / RETURNING)
    wrist = skeleton.names.index("R Hand")
    beside = skeleton.pose(turns, hips)[:, wrist]
    there = beside + (OFFERED - beside) * out[:, None] + np.sin(out * np.pi)[:, None] * [-0.03, 0.0, 0.05]
    count = len(time)
    led = reach(
        skeleton,
        turns,
        hips,
        "R",
        there,
        np.tile(ELBOW, (count, 1)),
        np.tile(FINGERS, (count, 1)),
        np.tile(KNUCKLES, (count, 1)),
    )
    return Motion(between(turns, led, smooth(out / 0.5)), hips, seconds, 0.0)


def _keys(skeleton, pose):
    hand, finger = (skeleton.names.index(name) for name in ("R Hand", "R Finger2"))
    way = skeleton.places[finger] - skeleton.places[hand]
    place = skeleton.places[hand] + way / np.linalg.norm(way) * IN_FINGERS
    return np.einsum("nij,j->ni", pose[:, BONES.index("R Hand")], [*place, 1])


if __name__ == "__main__":
    main()
