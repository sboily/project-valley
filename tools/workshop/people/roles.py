"""The figures that have a part of their own and come with the program, not with the scenery: what they have in common.

Writes, in godot/people/, what people/build.py writes for the passers-by: <file>.png, .json and .bin.
"""

import json
from typing import NamedTuple

import numpy as np

from workshop.paths import GAME
from workshop.people.build import bytes_of
from workshop.people.sheets import write_sheet
from workshop.people.skeleton import BONES, Motion

FOLDER = GAME / "people"


class Part(NamedTuple):
    """What a figure does."""

    name: str
    motion: Motion
    pose: np.ndarray  # what Figure.carried() makes of it
    held: dict  # what is written of the thing in their hand


def write(file, cast, levels, parts):
    """cast: cast.Figure; levels: its meshes, from the most detailed one."""
    FOLDER.mkdir(exist_ok=True)
    described, first = [], 0
    for part in parts:
        described.append(
            dict(
                name=part.name,
                first=first,
                pictures=len(part.pose),
                seconds=round(part.motion.seconds, 3),
                pace=round(part.motion.pace, 3),
                **part.held,
            )
        )
        first += len(part.pose)
    content = dict(
        key=file,
        woman=cast.is_woman,
        warm=cast.warm,
        height=round(float(levels[0].vertices[:, 1].max()), 3),
        levels=[[len(mesh.vertices), len(mesh.triangles)] for mesh in levels],
        motions=described,
    )
    streams = [bytes_of(mesh) for mesh in levels] + [part.pose.astype("<f2").tobytes() for part in parts]
    (FOLDER / f"{file}.bin").write_bytes(b"".join(streams))
    (FOLDER / f"{file}.json").write_text(json.dumps(dict(bones=len(BONES), figures=[content])))
    write_sheet(cast, FOLDER / f"{file}.png")
    print(f"{first} pictures, {(FOLDER / f'{file}.bin').stat().st_size / 1e6:.1f} MB")


def smooth(share):
    share = np.clip(share, 0, 1)
    return share * share * (3 - 2 * share)


def pictures_at(motion, times):
    """Directions of the bones and place of the hips at any time (s), not only when a picture was taken."""
    rows = times / motion.seconds * (len(motion.turns) - 1)
    before = np.floor(rows).astype(int)
    after, share = np.minimum(before + 1, len(motion.turns) - 1), rows - before
    hips = motion.hips[before] * (1 - share)[:, None] + motion.hips[after] * share[:, None]
    return between(motion.turns[before], motion.turns[after], share), hips


def between(some, others, share):
    """Rotations on the way from some to others. share: for each picture, 0 to 1."""
    share = share[:, None, None, None]
    u, _, v = np.linalg.svd(some * (1 - share) + others * share)
    return u @ v
