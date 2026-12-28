"""What kind of place an area surveyed up close is."""

from enum import Enum, auto


class Character(Enum):
    OLD_VILLAGE = auto()  # narrow alleys between houses
    FORTIFIED_TOWN = auto()  # the same, taller and more colourful, inside ramparts
    BUSINESS = auto()  # the large buildings are business premises
