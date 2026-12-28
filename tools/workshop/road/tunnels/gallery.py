"""Avalanche gallery: wall on the mountain side, posts and low wall on the valley side, slab covered with earth."""

import numpy as np

from workshop.road.structure import PLAIN_CONCRETE, Paint, lay_pavement
from workshop.road.tunnels.shape import KERB_HEIGHT, OVERHANG, PAVEMENT
from workshop.road.tunnels.vault import LAWN, lay_reflector, places_of_reflectors

UNDER_SLAB, SLAB_TOP = 5.0, 5.75  # above the road (m)
LOW_WALL = 0.82  # its height (m)
POSTS = 1.35  # outer face of the posts, from the edge of the road (m)
BETWEEN_POSTS = 6.0  # m
FORMED, PLAIN, OBSTACLE = Paint("tun_formed"), Paint("concrete", False, PLAIN_CONCRETE), Paint("concrete")
END_COLOUR = (0.6, 0, 1)


class Gallery:
    def __init__(self, structure, ground):
        """ground(x, y): altitude of the terrain."""
        self.structure = structure
        structure.darkest = 0.16  # daylight comes in all along
        self.ground = ground
        start, end = structure.start - OVERHANG, structure.end + OVERHANG
        self.along = np.linspace(start, end, int((end - start) / 1.5) + 1)
        self.frames = structure.frames(self.along)
        self.wall = self.frames.half_width + PAVEMENT
        self.posts = self.frames.half_width + POSTS
        left, right = np.median(self._ground_beside(11)), np.median(self._ground_beside(-11))
        self.mountain = 1 if left > right else -1  # side of the mountain
        self.valley = -self.mountain

    def _ground_beside(self, offset):
        """Height of the terrain above the road, `offset` metres to the left."""
        place, left = self.frames.place, self.frames.left
        return self.ground(place[:, 0] + left[:, 0] * offset, place[:, 1] + left[:, 1] * offset) - self.frames.altitude

    def _band(self, paint, line, other_line, normal, group="tunnels"):
        self.structure.band(paint, self.along, line, other_line, normal, group)

    def _lay_wall_and_slab(self):
        mountain, valley = self.mountain, self.valley
        wall, back, posts = mountain * self.wall, mountain * (self.wall + 0.5), valley * self.posts
        self._band(FORMED, (wall, KERB_HEIGHT), (wall, UNDER_SLAB), (valley, 0))
        self._band(Paint("tun_vault"), (wall, UNDER_SLAB), (posts, UNDER_SLAB), (0, -1))
        self._band(FORMED, (posts, UNDER_SLAB), (posts, SLAB_TOP), (valley, 0))
        self._band(PLAIN, (back, -1.5), (back, SLAB_TOP), (mountain, 0))
        self._band(PLAIN, (back, SLAB_TOP), (posts, SLAB_TOP), (0, 1))

    def _lay_earth(self):
        """Earth on top, joined to the slope."""
        lowest = SLAB_TOP + 0.35
        edges = [self.wall + 0.2, self.wall + 4.0, self.wall + 9.0]
        slope = [self._ground_beside(self.mountain * edge) + 0.1 for edge in edges[1:]]
        heights = [np.full(len(self.along), lowest), np.maximum(slope[0], lowest), slope[1]]
        lines = [(self.valley * (self.posts - 0.5), SLAB_TOP + 0.02)]
        lines += [(self.mountain * edge, height) for edge, height in zip(edges, heights, strict=True)]
        for group in ("tunnels", "clearance"):
            for line, following in zip(lines[:-1], lines[1:], strict=True):
                self._band(LAWN, line, following, (0, 1), group)

    def _lay_clearance(self):
        wall, posts = self.mountain * self.wall, self.valley * self.posts
        low_wall = self.valley * (self.posts - 0.3)
        self._band(OBSTACLE, (wall, KERB_HEIGHT), (wall, UNDER_SLAB), (self.valley, 0), "clearance")
        self._band(OBSTACLE, (wall, UNDER_SLAB), (posts, UNDER_SLAB), (0, -1), "clearance")
        self._band(OBSTACLE, (low_wall, KERB_HEIGHT), (low_wall, 1.1), (self.mountain, 0), "clearance")

    def _lay_low_wall(self):
        valley, posts = self.valley, self.posts
        inner = valley * (posts - 0.3)
        self._band(FORMED, (inner, KERB_HEIGHT), (inner, LOW_WALL), (-valley, 0))
        self._band(FORMED, (valley * posts, -2.6), (valley * posts, LOW_WALL), (valley, 0))
        top = (valley * (posts - 0.34), LOW_WALL), (valley * (posts + 0.04), LOW_WALL)
        self._band(PLAIN, *top, (0, 1))

    def _stand_posts(self):
        """Posts and beams of the slab."""
        structure = self.structure
        first = np.ceil(structure.start / BETWEEN_POSTS) * BETWEEN_POSTS
        for along in np.arange(first, structure.end + 0.1, BETWEEN_POSTS):
            half_width = structure.frame(along).half_width
            wall, post = half_width + PAVEMENT, half_width + POSTS
            structure.block_along("concrete", along, self.valley * (post - 0.32), (0.1, UNDER_SLAB), (0.30, 0.30))
            middle = (self.mountain * wall + self.valley * post) / 2
            beam = UNDER_SLAB - 0.42, UNDER_SLAB + 0.02
            structure.block_along("concrete", along, middle, beam, (0.22, (wall + post) / 2))

    def _close_ends(self):
        """Edges of the slab and wing wall, at both ends."""
        top = SLAB_TOP + 0.75
        for along, inwards in ((self.along[0], 1), (self.along[-1], -1)):
            half_width = self.structure.frame(along).half_width
            edge = along + inwards * 0.25
            wing = edge + inwards * 1.2
            wing_offset = self.mountain * (half_width + PAVEMENT + 2.6)
            for place, offset, foot, half_sides in (
                (edge, self.mountain * 0.3, UNDER_SLAB - 0.25, (0.3, half_width + 1.6)),
                (wing, wing_offset, -1.5, (1.45, 2.2)),
            ):
                self.structure.block_along(FORMED.material, place, offset, (foot, top), half_sides, 1.0, END_COLOUR)

    def build(self):
        self._lay_wall_and_slab()
        self._lay_earth()
        self._lay_clearance()
        for side in (1, -1):
            edge = self.wall if side == self.mountain else self.posts
            lay_pavement(self.structure, self.along, side, self.frames.half_width, edge)
        self._lay_low_wall()
        self._stand_posts()
        for along in places_of_reflectors(self.structure):
            for side in (1, -1):
                lay_reflector(self.structure, along, side)
        self._close_ends()
