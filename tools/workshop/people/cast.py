"""Who walks in the streets, and how they move: names of the figures and of the motions of Microsoft Rocketbox (MIT)."""

from typing import NamedTuple

from workshop.paths import DATA, FREE_ASSETS

SOURCE = FREE_ASSETS / "people"
EXTRACTED = DATA / "people"  # written by blender/people.py


class Figure(NamedTuple):
    name: str  # of its folder in the "Avatars" of Rocketbox
    warm: bool  # dressed for the winter; the others only go out when the weather is mild

    @property
    def key(self):
        return self.name.rpartition("/")[2]

    @property
    def is_woman(self):
        return "Female" in self.name


FIGURES = [
    Figure("Adults/Female_Adult_04", True),
    Figure("Adults/Female_Adult_05", True),
    Figure("Adults/Female_Adult_07", True),
    Figure("Adults/Female_Adult_09", True),
    Figure("Adults/Female_Adult_14", True),
    Figure("Adults/Female_Adult_01", False),
    Figure("Adults/Female_Adult_08", False),
    Figure("Adults/Female_Adult_17", False),
    Figure("Adults/Male_Adult_02", True),
    Figure("Adults/Male_Adult_03", True),
    Figure("Adults/Male_Adult_05", True),
    Figure("Adults/Male_Adult_07", True),
    Figure("Adults/Male_Adult_13", True),
    Figure("Professions/Delivery_Male_01", True),
    Figure("Adults/Male_Adult_01", False),
    Figure("Adults/Male_Adult_06", False),
]


class Move(NamedTuple):
    name: str  # of the motion in Rocketbox, without its first letter (f: woman, m: man)
    travels: bool = False  # the feet push the ground back: the pace of the walk decides how fast it goes
    every: int = 1  # one picture out of this many is kept, out of 30 per second
    start: int = 0  # pictures left out, among those that are kept: the hand goes to the telephone


# in the order in which the game knows them: see src/people/figures.gd
MOVES = [
    Move("walk_neutral", travels=True),
    Move("walk_slow_01", travels=True),
    Move("run_neutral", travels=True),
    Move("idle_neutral_01", every=4),
    Move("idle_look_around_01", every=4),
    Move("gestic_talk_neutral_01", every=4),
    Move("gestic_listen_neutral_01", every=4),
    Move("cell_phone_talk_01", every=4, start=30),
    Move("cell_phone_textmessage", every=4, start=30),
]
UMBRELLA = Move("umbrella_idle_01", every=4)
# the same with an umbrella, for rainy days: the left arm of UMBRELLA on the body of another motion
SHELTERED = [MOVES[0], MOVES[3]]

# the person who comes with the breakdown lorry (rescuer.py), without their helmet, and what their motions are made from
RESCUER = Figure("Professions/Construction_Male_07", True)
RESCUER_MOVES = [
    Move("walk_neutral", travels=True),
    Move("idle_neutral_01", every=4),
    Move("wave_01", every=2),
    Move("hold_bag_idle", every=4),
]

# the person who hands over the keys of the chalet (host.py): stands, waves, walks, talks
HOST = Figure("Adults/Male_Adult_05", True)
HOST_MOVES = [
    Move("idle_neutral_01", every=4),
    Move("wave_01", every=2),
    Move("walk_neutral", travels=True),
    Move("gestic_talk_neutral_01", every=4),
]

# the girl of the family who drives to the chalet, in their photos (child.py): stands, waves, cheers
CHILD = Figure("Children/Female_Child_01", True)
CHILD_MOVES = [Move("idle_look_around_01", every=4), Move("wave_01", every=2), Move("cheer_01", every=2)]
