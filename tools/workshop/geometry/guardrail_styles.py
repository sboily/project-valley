"""The guardrails themselves: steel beams, railings, logs, parapets, stone walls and stone blocks."""

from dataclasses import dataclass

import numpy as np

from workshop.frame import STEP
from workshop.geometry.bridges import RAILS
from workshop.road.street_photos import BLOCKS, LOGS, PARAPET, RAILING, STEEL, STONE_WALL
from workshop.shapes.facets import Edge, box, ribbon
from workshop.village.drawing.colours import linear

# a section of the guardrail: (away from the road, height above the ground), in metres
BEAM = ((0.0, 0.74), (-0.06, 0.66), (0.0, 0.58), (-0.06, 0.5), (0.0, 0.42))  # from top to bottom, forming two waves
WALL = ((0.0, -0.6), (0.04, 0.8), (0.34, 0.82), (0.4, -1.2))  # from its foot, over the top
ROD = ((0.17, 0.42), (0.17, 0.47), (0.22, 0.47), (0.22, 0.42))
LOG_RADIUS, LOG_HEIGHT, LOG_SIDES = 0.115, 0.6, 14
POST_RADIUS, POST_SIDES, BETWEEN_POSTS = 0.08, 6, 2.0
LOG, POST = linear("958772"), linear("736857")
GRANITE = np.array([0.62, 0.60, 0.55])
PHOTO = 4  # size of the photos of concrete and stone (m)


@dataclass
class Line:
    """Where the guardrails of one side stand, for each point of the route."""

    places: np.ndarray  # (n, 2)
    altitude: np.ndarray
    outwards: np.ndarray  # unit vectors, away from the road
    tangent: np.ndarray
    styles: np.ndarray  # from this point to the next; "" without a guardrail

    def __post_init__(self):
        self.side = np.sign(self.tangent[0, 0] * self.outwards[0, 1] - self.tangent[0, 1] * self.outwards[0, 0])
        before, after = np.r_[[""], self.styles[:-1]], np.r_[self.styles[1:], [""]]
        self.first, self.last = self.styles != before, self.styles != after

    def at(self, away, height):
        return np.c_[self.places + self.outwards * away, self.altitude + height]


def draw(groups, line, segments):
    """groups: the Facets of the tile; segments: those of the tile that have a guardrail."""
    for style, drawing in DRAWINGS.items():
        chosen = segments[line.styles[segments] == style]
        if len(chosen):
            drawing(groups["guardrails" if style in (STEEL, RAILING) else "structures"], line, chosen)


def _steel(facets, line, segments):
    """Beam seen from both sides, and its posts."""
    v = np.arange(len(line.places)) * STEP / 4
    for upper, lower in zip(BEAM[:-1], BEAM[1:], strict=True):
        a, b = line.at(*upper), line.at(*lower)
        for left, right in ((b, a), (a, b)) if line.side < 0 else ((a, b), (b, a)):
            ribbon(facets, "steel", Edge(left, 0.0), Edge(right, 0.1), v, segments)
    for i in segments:
        *post, ground = line.at(0.06, 0.0)[i]
        box(facets, "steel", np.array(post), line.tangent[i], 0.06, 0.05, ground - 0.5, ground + 0.68)


def _railing(facets, line, segments):
    """The same bars as on the bridges, where people walk."""
    for height, thickness in RAILS:
        bar = ((-0.02, height), (-0.02, height + thickness), (0.02, height + thickness), (0.02, height))
        _extrude(facets, "steel", line, bar, segments, PHOTO)
    for i in segments:
        *post, ground = line.at(0.0, 0.0)[i]
        box(facets, "steel", np.array(post), line.tangent[i], 0.04, 0.045, ground - 0.4, ground + RAILS[-1][0] + 0.02)


def _logs(facets, line, segments):
    """Logs end to end, in front of their posts."""
    turn = np.linspace(1.25, -0.75, LOG_SIDES + 1) * np.pi  # from the side of the road, over the top
    section = np.c_[LOG_RADIUS + LOG_RADIUS * np.cos(turn), LOG_HEIGHT + LOG_RADIUS * np.sin(turn)]
    shades = np.random.default_rng(1091).uniform(0.82, 1.12, len(line.places))
    _extrude(facets, "v_wood", line, section, segments, 1.0, LOG * shades[:, None])
    along = segments * STEP
    for shift in np.arange(0.0, STEP, 1.0):
        chosen = segments[np.isclose((np.round(along) + shift) % BETWEEN_POSTS, 0.0)]
        share = shift / STEP
        feet = line.at(2 * LOG_RADIUS + POST_RADIUS - 0.02, 0.0)
        _posts(facets, feet[chosen] * (1 - share) + feet[chosen + 1] * share)


def _posts(facets, feet):
    turn = np.arange(POST_SIDES + 1) / POST_SIDES * 2 * np.pi
    ring = np.c_[np.cos(turn), np.sin(turn), np.zeros(len(turn))] * POST_RADIUS
    low, high = np.array([0, 0, -0.6]), np.array([0, 0, LOG_HEIGHT + 0.07])
    for n in range(POST_SIDES):
        a, b = feet + ring[n], feet + ring[n + 1]
        u = np.array([n, n + 1]) * POST_RADIUS
        uv = [(0, u[0]), (0, u[1]), (high[2] - low[2], u[1]), (high[2] - low[2], u[0])]
        facets.quads("v_wood", a + low, b + low, b + high, a + high, np.tile(uv, (len(feet), 1)), POST)
        facets.quads("v_wood", feet + high, a + high, b + high, feet + high, np.zeros((len(feet) * 4, 2)), POST)


def _parapet(facets, line, segments):
    _extrude(facets, "concrete", line, WALL, segments, PHOTO)


def _stone_wall(facets, line, segments):
    _extrude(facets, "stone", line, WALL, segments, PHOTO)


def _blocks(facets, line, segments):
    """A long block of granite every three metres, and the iron bar that links them."""
    _extrude(facets, "light_pole", line, ROD, segments, PHOTO)
    shades = np.random.default_rng(1885).uniform(0.88, 1.04, len(line.places))
    middle = (line.at(0.2, 0.0)[segments] + line.at(0.2, 0.0)[segments + 1]) / 2
    for i, (*centre, ground) in zip(segments, middle, strict=True):
        along = line.places[i + 1] - line.places[i]
        along = along / np.hypot(*along)
        size = shades[i]
        box(
            facets.tinted(GRANITE * size),
            "kerb",
            np.array(centre),
            along,
            1.02 * size,
            0.23,
            ground - 0.7,
            ground + 0.72 * size,
        )


def _extrude(facets, material, line, section, segments, size, colours=None):
    """The same section all along; size: of the photo (m); colours: one per point of the route."""
    i, j = (segments, segments + 1) if line.side > 0 else (segments + 1, segments)
    across = np.r_[0, np.cumsum(np.hypot(*np.diff(section, axis=0).T))] / size
    start = segments % 64 * STEP / size
    u = (start, start + STEP / size) if line.side > 0 else (start + STEP / size, start)
    colours = None if colours is None else np.repeat(colours[segments], 4, 0)
    lines = [line.at(*corner) for corner in section]
    for n in range(len(section) - 1):
        a, b = lines[n], lines[n + 1]
        v = np.broadcast_to(across[[n, n + 1]], (len(segments), 2))
        uv = np.stack([np.c_[u[0], v[:, 0]], np.c_[u[1], v[:, 0]], np.c_[u[1], v[:, 1]], np.c_[u[0], v[:, 1]]], 1)
        facets.quads(material, a[i], a[j], b[j], b[i], uv, colours)
    corners, flat = np.stack(lines, 1), np.asarray(section) / size
    fan = np.array([(0, n, n + 1) for n in range(1, len(section) - 1)])
    for k in segments:
        for closed, point, backwards in ((line.first[k], k, True), (line.last[k], k + 1, False)):
            if closed:
                faces = fan if backwards == (line.side > 0) else fan[:, ::-1]
                tint = None if colours is None else LOG
                facets.triangles(material, corners[point], faces, flat, tint)


DRAWINGS = {
    STEEL: _steel,
    RAILING: _railing,
    LOGS: _logs,
    PARAPET: _parapet,
    STONE_WALL: _stone_wall,
    BLOCKS: _blocks,
}
