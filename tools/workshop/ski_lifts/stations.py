"""The stations of the lifts: which covers they have (stations.txt), and how large.

The buildings of BD TOPO are already in the scenery, as houses with their windows: the cover of a station is drawn
around the one where the cable ends, which it hides.
"""

from dataclasses import dataclass
from pathlib import Path

import numpy as np
import shapely

from workshop.buildings.backdrop import Backdrop
from workshop.frame import TILE, tile_corner
from workshop.paths import MESHES
from workshop.ski_lifts import ground

TABLE = Path(__file__).with_name("stations.txt")
DRIVE, WHEEL, NOTHING = "drive", "wheel", "none"
SEARCH = (-14, 24)  # where to look for the building, beyond the end of the cable (m)
OVERHANG = 1.6  # of the roofs, beyond the outline of a building (m)
LOWEST, USUAL_SIZE = 6.2, (20.0, 9.0)  # height of a cover; its length and width without a building of that shape (m)
ROOM = 0.7  # between the ridge of a building and that of its cover (m)
LARGEST = 30.0  # what belongs to other buildings further to the sides or beyond is left out (m)
BUILT = ("buildings", "village", "backdrop")  # groups of the meshes


@dataclass
class Station:
    """x, y: its middle; soil: altitude of the ground there; low: that of the lowest ground around.
    outwards: horizontal direction, away from the line. inside: from the end of the cable to the wheel (m).
    trim: colour of the frames around its glazed ends, or None."""

    style: str
    colour: tuple
    trim: tuple | None
    x: float
    y: float
    soil: float
    low: float
    outwards: tuple
    length: float = 0.0
    width: float = 0.0
    height: float = 0.0  # above the soil
    inside: float = 0.0

    def outline(self, margin):
        """What it covers, and so much more around (m)."""
        out, aside = np.array(self.outwards), np.array([self.outwards[1], -self.outwards[0]])
        along, across = out * (self.length / 2 + margin), aside * (self.width / 2 + margin)
        corners = (along + across, along - across, -along - across, -along + across)
        return shapely.Polygon([np.array([self.x, self.y]) + corner for corner in corners])


class Stations:
    def __init__(self):
        self.looks, self.liveries = _read_table()
        self.backdrop = Backdrop()

    def of(self, lift, line, gauge):
        """The bottom station, then the top one."""
        styles = self.looks.get(lift.name, ((DRIVE, (0.8, 0.82, 0.83), None), (WHEEL, (0.8, 0.82, 0.83), None)))
        nearby = ((line.axis[0], line.axis[3]), (line.axis[-1], line.axis[-4]))
        return [
            self._station(*style, end, near, soil, gauge)
            for style, (end, near), soil in zip(styles, nearby, line.ends[:, 2], strict=True)
        ]

    def _station(self, style, colour, trim, end, near, soil, gauge):
        outwards = (end[:2] - near[:2]) / np.hypot(*(end[:2] - near[:2]))
        if style in (DRIVE, WHEEL, NOTHING):
            return Station(style, colour, trim, *end[:2], soil, soil, tuple(outwards))
        along, across, top = self._size(end[:2], outwards, soil, wide=style == "hall")
        middle = end[:2] + outwards * np.mean(along) + np.array([outwards[1], -outwards[0]]) * np.mean(across)
        corners = np.array([[x, y] for x in along for y in across])
        around = end[:2] + corners[:, :1] * outwards + corners[:, 1:] * (outwards[1], -outwards[0])
        low = np.nanmin(np.r_[soil, ground.altitude(around)])
        wheel = np.clip(np.mean(along), along[0] + gauge / 2 + 1, along[1] - gauge / 2 - 1)
        return Station(
            style,
            colour,
            trim,
            *middle,
            soil,
            low,
            tuple(outwards),
            np.ptp(along),
            np.ptp(across),
            max(top - soil, LOWEST),
            max(0.0, wheel),
        )

    def _size(self, end, outwards, soil, wide):
        """Extent along the line beyond its end, then across it, and altitude of the top."""
        aside = np.array([outwards[1], -outwards[0]])
        found = self._building(end, outwards)
        usual = (np.array([-1.0, USUAL_SIZE[0] - 1]), np.array([-0.5, 0.5]) * USUAL_SIZE[1])
        if found is None:
            return *usual, soil + LOWEST
        outline, height, regular = found
        drawn = _drawn(outline)
        top = drawn[:, 2].max() + ROOM if len(drawn) else soil + height + ROOM
        if not (regular or wide):  # with a hut on its side: the usual cover, over the machinery
            return *usual, top
        corners = np.vstack([drawn[:, :2], shapely.get_coordinates(outline)])
        along, across = (corners - end) @ outwards, (corners - end) @ aside
        return *(np.array([v.min() - 0.2, v.max() + 0.2]).clip(-LARGEST, LARGEST) for v in (along, across)), top

    def _building(self, end, outwards):
        """Outline, height, and whether it is a rectangle along the line; None if the cable ends in the open."""
        place = shapely.LineString([end + outwards * SEARCH[0], end + outwards * SEARCH[1]]).buffer(3)
        found = []
        for k in self.backdrop.tree.query(place, predicate="intersects"):
            outline = self.backdrop.outlines[k]
            box = shapely.get_coordinates(outline.minimum_rotated_rectangle)
            turn = [abs(side @ outwards) / np.hypot(*side) for side in np.diff(box[:3], axis=0)]
            regular = outline.area > 0.85 * shapely.Polygon(box).area and max(turn) > 0.98
            if outline.area > 60:
                found.append((regular, outline.intersection(place).area, k))
        if not found:
            return None
        regular, _, k = max(found)
        return self.backdrop.outlines[k], self.backdrop.heights[k], regular


def _read_table():
    """The two stations of each lift, then the colours of the cabins and of the pylons of some."""
    looks, liveries = {}, {}
    for line in TABLE.read_text().splitlines():
        if line and not line.startswith("#"):
            name, bottom, top, *livery = (part.strip().split() for part in line.split("|"))
            name = " ".join(name)
            looks[name] = tuple((style, *_colours(colours)) for style, *colours in (bottom, top))
            if livery:
                liveries[name] = [_linear(colour) for colour in livery[0]]
    return looks, liveries


def _colours(written):
    """Of the cover, then of the frames; there is nothing to paint where the scenery already has the building."""
    cover, trim = (*map(_linear, written), None, None)[:2]
    return cover or (0.0, 0.0, 0.0), trim


def _linear(colour):
    """An sRGB colour, as the lighting counts it."""
    return tuple(round((int(colour[k : k + 2], 16) / 255) ** 2.2, 3) for k in (0, 2, 4))


def _drawn(outline):
    """Points of the meshes of the scenery that belong to a building, in Lambert-93."""
    found = [np.zeros((0, 3))]
    west, south, east, north = outline.buffer(OVERHANG).bounds
    for tile in {(int(x // TILE), int(y // TILE)) for x in (west, east) for y in (south, north)}:
        file = MESHES / f"{tile[0]}_{tile[1]}.npz"
        if file.exists():
            with np.load(file) as meshes:
                names = [name for name in meshes.files if name.endswith("|v") and name.split("|")[0] in BUILT]
                found += [meshes[name][:, :3] + (*tile_corner(tile), 0) for name in names]
    points = np.vstack(found)
    return points[shapely.contains_xy(outline.buffer(OVERHANG), points[:, 0], points[:, 1])]
