"""Step "rescuer": the person who comes with the breakdown lorry and pours a jerrycan of fuel into the tank.

They come with the program, not with the scenery. Writes, in godot/people/, what people/build.py writes for the
passers-by (rescuer.png, .json and .bin), and in rescuer.json, for each motion, where the jerrycan is, picture by
picture: the middle of its handle ("grips") and how far it is tipped forward ("tips", rad). They are drawn by
godot/src/towing/rescuer.gd.
"""

import json

import numpy as np

from workshop.paths import GAME
from workshop.people.arms import arm_of, mirrored, reach, turn_about, unit
from workshop.people.build import bytes_of
from workshop.people.cast import EXTRACTED, RESCUER, RESCUER_MOVES
from workshop.people.figure import Figure
from workshop.people.sheets import write_sheet
from workshop.people.skeleton import BONES, Motion

FOLDER = GAME / "people"
LONGEST = 400  # pictures of a motion
RATE = 12  # pictures per second of the motions made here
GRIP = 0.088  # from the wrist to what the fingers close on (m)
LEAN = 0.055  # of the body, away from the weight (rad)
HANGING = np.array([-0.09, -0.634, 0.02])  # from the shoulder to the handle, when the arm hangs
POURING = np.array([-0.14, 1.26, 0.46])  # and when the fuel flows
BOW = 0.20  # of the back meanwhile (rad)
TIPPED = 0.90, 1.15  # when the fuel begins to flow, and when the last of it does (rad)
LIFTING, FLOWING, LOWERING = 1.1, 2.6, 1.0  # (s)
UNDER = np.array([0.0, -0.30, 0.15])  # where the left hand holds the jerrycan, from its handle, in its own axes
ACROSS = 1.25  # the right hand turns around the handle by as much (rad)


def main():
    FOLDER.mkdir(exist_ok=True)
    figure = Figure(RESCUER.key, without="helmet")
    motions = _motions(figure)
    levels = figure.meshes(motions["fingers"])
    described, poses, first = [], [], 0
    for name in ("carry", "pour", "wave"):
        motion, handles, tips = motions[name]
        pose = figure.carried(motion)
        lift = pose[:, BONES.index("Pelvis"), 1, 3] - _height_of_hips(figure, motion)
        grips = handles + lift[:, None] * [0, 1, 0]
        described.append(
            dict(
                name=name,
                first=first,
                pictures=len(pose),
                seconds=round(motion.seconds, 3),
                pace=round(motion.pace, 3),
                grips=grips.round(4).tolist(),
                tips=tips.round(4).tolist(),
            )
        )
        poses.append(pose)
        first += len(pose)
    content = dict(
        key="rescuer",
        woman=RESCUER.is_woman,
        warm=RESCUER.warm,
        height=round(float(levels[0].vertices[:, 1].max()), 3),
        levels=[[len(mesh.vertices), len(mesh.triangles)] for mesh in levels],
        motions=described,
    )
    streams = [bytes_of(mesh) for mesh in levels] + [pose.astype("<f2").tobytes() for pose in poses]
    (FOLDER / "rescuer.bin").write_bytes(b"".join(streams))
    (FOLDER / "rescuer.json").write_text(json.dumps(dict(bones=len(BONES), figures=[content])))
    write_sheet(RESCUER, FOLDER / "rescuer.png")
    print(f"{first} pictures, {(FOLDER / 'rescuer.bin').stat().st_size / 1e6:.1f} MB")


def _height_of_hips(figure, motion):
    """What carried() would have found, had it not set the soles on the ground."""
    skeleton, hip = figure.skeleton, figure.skeleton.names.index("Pelvis")
    size = skeleton.places[hip, 1] / motion.hips[:, 1].max()
    turn = motion.turns[:, hip] @ skeleton.turns[hip].T
    return motion.hips[:, 1] * size - (turn @ skeleton.places[hip])[:, 1]


# ------------------------------------------------------------------ the three motions


def _motions(figure):
    """Name -> motion, places of the handle, how far the jerrycan is tipped; "fingers": how they close."""
    skeleton = figure.skeleton
    walk, idle, wave, hold = (
        Motion.read(EXTRACTED / f"m_{move.name}.npz", skeleton.names, move, LONGEST) for move in RESCUER_MOVES
    )
    for motion in (walk, idle, wave, hold):
        motion.hips = motion.hips * skeleton.places[skeleton.names.index("Pelvis"), 1] / motion.hips[:, 1].max()
    return dict(
        fingers=_fingers(skeleton, walk, hold),
        carry=_carry(skeleton, walk, 0.35),
        pour=_pour(skeleton, idle),
        wave=_carry(skeleton, Motion(mirrored(skeleton, wave.turns, "L"), wave.hips, wave.seconds, 0.0), 0.0),
    )


def _fingers(skeleton, relaxed, closed):
    """The right hand is closed, as the left one of the second motion is; the left hand as in the first one."""
    turns = mirrored(skeleton, closed.turns, "R")[:1]
    left = arm_of(skeleton.names, "L")
    turns[:, left] = relaxed.turns[:1, left]
    return Motion(turns, relaxed.hips[:1], 0.0, 0.0)


def _lean(skeleton, turns, axis, angles):
    """Bends the back: each of its bones a little more than the one below, the head less."""
    found = turns.copy()
    for bone, name in enumerate(skeleton.names):
        if name in ("Pelvis", *(f"{side} {part}" for side in "LR" for part in ("Thigh", "Calf", "Foot", "Toe0"))):
            continue
        share = {"Spine": 0.35, "Spine1": 0.7, "Head": 0.6}.get(name, 1.0)
        found[:, bone] = turn_about(axis, angles * share) @ found[:, bone]
    return found


def _carry(skeleton, motion, swing):
    """The jerrycan hangs from the right hand. swing: share of the usual one of the arm that is left."""
    count = len(motion.turns)
    usual = skeleton.pose(motion.turns, motion.hips)[:, skeleton.names.index("R Hand"), 2]
    turns = _lean(skeleton, motion.turns, 2, np.full(count, -LEAN))
    forward = (usual - usual.mean()) * swing
    handles = _hanging(skeleton, turns, motion.hips) + np.c_[np.zeros(count), forward**2 * 0.5, forward]
    tips = -forward * 1.1
    turns = _hold(skeleton, turns, motion.hips, handles, tips, np.zeros(count))
    return Motion(turns, motion.hips, motion.seconds, motion.pace), handles, tips


def _hanging(skeleton, turns, hips):
    return skeleton.pose(turns, hips)[:, skeleton.names.index("R UpperArm")] + HANGING


def _pour(skeleton, idle):
    seconds = LIFTING + FLOWING + LOWERING
    count = round(seconds * RATE) + 1
    time = np.linspace(0, seconds, count)
    turns, hips = _pictures_at(idle, time)
    up = _smooth(time / LIFTING) * _smooth((seconds - time) / LOWERING)
    tipped = _smooth((time - LIFTING * 0.45) / (LIFTING * 0.6)) * _smooth(
        (seconds - LOWERING * 0.4 - time) / (LOWERING * 0.6)
    )
    flowing = np.clip((time - LIFTING) / FLOWING, 0, 1)
    tips = tipped * (TIPPED[0] + (TIPPED[1] - TIPPED[0]) * flowing)
    turns = _lean(skeleton, turns, 2, -LEAN * (1 - up))
    turns = _lean(skeleton, turns, 0, BOW * up)
    beside = _hanging(skeleton, turns, hips)
    handles = beside + (POURING - beside) * up[:, None] + np.sin(up * np.pi)[:, None] * [-0.05, 0.0, 0.06]
    turns = _hold(skeleton, turns, hips, handles, tips, up * ACROSS)
    turns = _support(skeleton, turns, hips, handles, tips, up)
    return Motion(turns, hips, seconds, 0.0), handles, tips


def _smooth(share):
    share = np.clip(share, 0, 1)
    return share * share * (3 - 2 * share)


def _hold(skeleton, turns, hips, handles, tips, across):
    """The right hand closes on the handle."""
    can = turn_about(0, tips)
    down, left, along = -can[:, :, 1], can[:, :, 0], can[:, :, 2]
    fingers = down * np.cos(across)[:, None] + left * np.sin(across)[:, None]
    elbow = np.array([-0.5, 0.0, -1.0]) + np.sin(across)[:, None] * [-0.9, 0.25, 0.7]
    return reach(skeleton, turns, hips, "R", handles - fingers * GRIP, unit(elbow), fingers, along)


def _support(skeleton, turns, hips, handles, tips, up):
    """The left hand comes under the jerrycan, palm up."""
    can = turn_about(0, tips)
    palm = -can[:, :, 2]
    fingers = unit(can @ np.array([-0.8, 0.6, 0.0]))
    there = handles + can @ UNDER - fingers * GRIP * 0.8 - palm * 0.03
    led = reach(
        skeleton, turns, hips, "L", there, np.tile([0.8, -0.6, -0.3], (len(up), 1)), fingers, np.cross(palm, fingers)
    )
    return _between(turns, led, _smooth((up - 0.25) / 0.75))


def _pictures_at(motion, times):
    """Directions of the bones and place of the hips at any time (s), not only when a picture was taken."""
    rows = times / motion.seconds * (len(motion.turns) - 1)
    before = np.floor(rows).astype(int)
    after, share = np.minimum(before + 1, len(motion.turns) - 1), rows - before
    hips = motion.hips[before] * (1 - share)[:, None] + motion.hips[after] * share[:, None]
    return _between(motion.turns[before], motion.turns[after], share), hips


def _between(some, others, share):
    """Rotations on the way from some to others. share: for each picture, 0 to 1."""
    share = share[:, None, None, None]
    u, _, v = np.linalg.svd(some * (1 - share) + others * share)
    return u @ v


if __name__ == "__main__":
    main()
