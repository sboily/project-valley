"""What kind of place an area surveyed up close is."""

from enum import Enum, auto


class Character(Enum):
    OLD_VILLAGE = auto()  # narrow alleys between houses
    FORTIFIED_TOWN = auto()  # the same, taller and more colourful, inside ramparts
    VALLEY = auto()  # chalets, blocks of flats and hotels of a ski resort, between old hamlets
    BUSINESS = auto()  # the large buildings are business premises


WITH_BLOCKS = (Character.OLD_VILLAGE, Character.FORTIFIED_TOWN)  # modern blocks of flats stand around the old streets
