"""Step "people", second half: the passers-by of the towns and villages, for the game (src/people/).

Reads what blender/people.py took out of the files of Microsoft Rocketbox. Writes, in assets/people/:

- <figure>.png: its pictures, on one sheet;
- people.json: the number of bones, then the figures: key, woman, warm, height, per level of detail the numbers of
  vertices and of triangles, and the motions (name, first picture, pictures, seconds, pace in m/s; with an umbrella, the
  places of the hand that holds it);
- people.bin: per figure and per level, one after the other: places, normals (three floats per vertex), places on the
  sheet (two), ranks of four bones, their weights (four bytes each), triangles (three 32-bit numbers each).
  Then per figure the motions: per picture and per bone, three rows of four 16-bit floats.
"""

import json

from workshop.people.cast import EXTRACTED, FIGURES, MOVES, SHELTERED, UMBRELLA
from workshop.people.figure import Figure
from workshop.people.sheets import FOLDER, write_sheet
from workshop.people.skeleton import BONES, Motion

LONGEST = 100  # pictures of a motion


def main():
    FOLDER.mkdir(exist_ok=True)
    described, meshes, carried = [], [], []
    for cast in FIGURES:
        figure = Figure(cast.key)
        motions = _motions("f" if cast.is_woman else "m", figure.skeleton.names)
        levels = figure.meshes(motions[0])
        poses = [figure.carried(motion) for motion in motions]
        described.append(
            dict(
                key=cast.key.lower(),
                woman=cast.is_woman,
                warm=cast.warm,
                height=round(float(levels[0].vertices[:, 1].max()), 3),
                levels=[[len(mesh.vertices), len(mesh.triangles)] for mesh in levels],
                motions=_describe(figure, motions, poses),
            )
        )
        meshes += [_bytes_of(mesh) for mesh in levels]
        carried += [pose.astype("<f2").tobytes() for pose in poses]
        write_sheet(cast)
    (FOLDER / "people.bin").write_bytes(b"".join(meshes + carried))
    (FOLDER / "people.json").write_text(json.dumps(dict(bones=len(BONES), figures=described)))
    print(f"{len(FIGURES)} figures, {(FOLDER / 'people.bin').stat().st_size / 1e6:.1f} MB")


def _motions(sex, names):
    def read(move):
        return Motion.read(EXTRACTED / f"{sex}_{move.name}.npz", names, move, LONGEST)

    umbrella = read(UMBRELLA)
    return [read(move) for move in MOVES] + [read(move).with_arm_of(umbrella, names) for move in SHELTERED]


def _describe(figure, motions, poses):
    names = [move.name for move in MOVES] + [f"{move.name}_umbrella" for move in SHELTERED]
    found, first = [], 0
    for name, motion, pose in zip(names, motions, poses, strict=True):
        count = len(motion.turns)
        found.append(
            dict(name=name, first=first, pictures=count, seconds=round(motion.seconds, 3), pace=round(motion.pace, 3))
        )
        if name.endswith("umbrella"):
            found[-1]["grips"] = figure.grips(pose).round(3).tolist()
        first += count
    return found


def _bytes_of(mesh):
    streams = [mesh.vertices, mesh.normals, mesh.uv, mesh.bones, mesh.weights, mesh.triangles]
    return b"".join(stream.tobytes() for stream in streams)


if __name__ == "__main__":
    main()
