"""Step "child": the girl of the family who drives to the chalet, as she is seen in the photos of the journey.

She comes with the program, not with the scenery: see roles.py. She is drawn by godot/src/voyage/family.gd.
"""

from workshop.people.cast import CHILD, CHILD_MOVES, EXTRACTED
from workshop.people.figure import Figure
from workshop.people.roles import Part, write
from workshop.people.skeleton import Motion

LONGEST = 90  # pictures of a motion


def main():
    figure = Figure(CHILD.key)
    motions = [
        Motion.read(EXTRACTED / f"f_{move.name}.npz", figure.skeleton.names, move, LONGEST) for move in CHILD_MOVES
    ]
    levels = figure.meshes(motions[0])
    names = "stand", "wave", "cheer"
    parts = [Part(name, motion, figure.carried(motion), {}) for name, motion in zip(names, motions, strict=True)]
    write("child", CHILD, levels, parts)


if __name__ == "__main__":
    main()
