"""The plants of the gardens: which row of which sheet they are, their colour and their build."""

from typing import NamedTuple

from workshop.vegetation.garden_plants import FLOWERS

PINE = "tree_3"  # photographed with the trees of the forests
# Rows of the sheet of the trees; the evergreens first. The game must know the rank of the first broadleaf, and their
# proportions: see plants.gd.
ROWS = ("blue_spruce", "thuja", "box_ball", "clipped_cone", "mountain_pine", PINE, "birch", "poplar", "maple")
PLAIN = (1.0, 1.0, 1.0)


class Kind(NamedTuple):
    row: str
    tint: tuple = PLAIN
    breadth: float = 1.0  # compared with the drawing


KINDS = {
    "blue_spruce": Kind("blue_spruce", (1.0, 1.1, 1.25)),
    "spruce": Kind("blue_spruce", (0.95, 1.0, 0.62), 0.95),
    "dark_spruce": Kind("blue_spruce", (0.62, 0.78, 0.66), 1.1),
    "cedar": Kind("blue_spruce", (0.92, 1.05, 0.92), 1.5),
    "thuja": Kind("thuja"),
    "clipped_bush": Kind("box_ball", (0.95, 1.0, 0.9)),
    "yellow_shrub": Kind("box_ball", (2.6, 1.75, 0.7), 1.1),
    "purple_shrub": Kind("box_ball", (1.75, 0.42, 1.25), 1.05),
    "purple_ball_tree": Kind("maple", (1.35, 0.42, 1.2), 0.8),
    "clipped_cone": Kind("clipped_cone"),
    "mountain_pine": Kind("mountain_pine"),
    "pine": Kind(PINE, (0.9, 0.95, 0.9), 1.15),
    "birch": Kind("birch"),
    "poplar": Kind("poplar"),
    "maple": Kind("maple"),
    "rowan": Kind("maple", (1.15, 0.95, 0.75), 0.8),
}
# natural height of each clump of flowers (m)
HEIGHTS = {
    "red_mound": 0.44,
    "pink_mound": 0.46,
    "yellow_mound": 0.43,
    "lavender": 0.62,
    "lupins": 1.05,
    "rudbeckia": 1.0,
    "cosmos": 0.95,
    "meadow": 0.47,
    "willowherb": 1.25,
    "yarrow": 0.65,
}


def share_of_row(rows, name):
    """What the fourth number of an instance says to the shader."""
    return (rows.index(name) + 0.5) / len(rows)


def tree_share(kind):
    return share_of_row(ROWS, KINDS[kind].row)


def flower_share(name):
    return share_of_row(FLOWERS, name)
