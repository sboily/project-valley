"""Tunnel portals: wall pierced by the arch, projecting arch, coping and name of the structure."""

import numpy as np

from workshop.road.structure import PLAIN_CONCRETE, face_outwards
from workshop.road.tunnels.shape import OVERHANG, PAVEMENT, PORTAL_DEPTH, VAULT_HEIGHT, vault_section
from workshop.signs import panels
from workshop.signs.plates import Plates

FOOT = -1.6  # lowest point of the portal wall (m)
TWO_TRIANGLES = np.array([[0, 1, 2], [0, 2, 3]])


class Portal:
    """One end of a tunnel. Points are (offset to the left, height, distance out of the mountain from the wall)."""

    def __init__(self, tunnel, at_start, stone):
        """stone: wall and voussoirs of stone, instead of concrete."""
        self.tunnel = tunnel
        self.stone = stone
        self.material = "tun_stone" if stone else "tun_formed"
        self.side = -1 if at_start else 1
        self.frame = tunnel.frame(tunnel.start - OVERHANG if at_start else tunnel.end + OVERHANG)
        self.outwards = self.frame.tangent * self.side
        self.normal = np.r_[self.outwards, 0.0]
        self.half_opening = self.frame.half_width + PAVEMENT
        self.half_width, self.top = self.frame.half_width + 4.6, VAULT_HEIGHT + 2.3
        self.facets = tunnel.facets_at(self.frame.place)

    def _points(self, offset, height, forward):
        plan = self.frame.place + self.frame.left * np.asarray(offset)[:, None] + self.outwards * forward
        return np.c_[plan, self.frame.altitude + np.asarray(height)]

    def _strip(self, line, other_line, normals, texture):
        """Surface between two lines of the same number of points."""
        vertices = np.vstack([self._points(*line), self._points(*other_line)])
        n = len(vertices) // 2
        i = np.arange(n - 1)
        triangles = np.vstack([np.c_[i, i + 1, i + 1 + n], np.c_[i, i + 1 + n, i + n]])
        normals = np.broadcast_to(normals, (n, 3))
        normals = np.vstack([normals, normals])
        triangles, _ = face_outwards(vertices, triangles, normals)
        height = np.r_[line[1], other_line[1]]
        colours = np.c_[np.clip(height / 8, 0, 1), np.zeros(2 * n), np.ones(2 * n)]
        self.facets["tunnels"].triangles(self.material, vertices, triangles, texture, colours, normals)

    def _outline(self, opening):
        """Each point of the opening, pushed away from the middle of the road to the edge of the wall."""
        centre = np.array([0, 2.0])
        away = opening - centre
        up = np.maximum(away[:, 1], 1e-6)
        down = np.maximum(-away[:, 1], 1e-6)
        reach = np.minimum(
            self.half_width / np.maximum(abs(away[:, 0]), 1e-6),
            np.where(away[:, 1] > 0, (self.top - 2) / up, (2 - FOOT) / down),
        )
        outline = centre + away * np.maximum(reach, 1)[:, None]
        outline[0], outline[-1] = (self.half_width, FOOT), (-self.half_width, FOOT)
        for side in (1, -1):  # square corners
            on_top = np.flatnonzero((outline[:, 0] * side > 0) & (outline[:, 1] >= self.top - 1e-6))
            corner = on_top[np.argmax(outline[on_top, 0] * side)]
            outline[corner] = (self.half_width * side, self.top)
        return outline

    def _lay_wall(self, offset, height):
        outline = self._outline(np.c_[offset, height])
        texture = np.vstack([np.c_[height, offset], outline[:, ::-1]])
        self._strip((offset, height, 0.0), (outline[:, 0], outline[:, 1], 0.0), self.normal, texture)
        for side in (1, -1):  # returns on the sides
            edge = [self.half_width * side] * 2
            front, back = self._points(edge, [FOOT, self.top], 0.0), self._points(edge, [self.top, FOOT], -PORTAL_DEPTH)
            corners = np.vstack([front, back])
            texture = [[FOOT, 0], [self.top, 0], [self.top, PORTAL_DEPTH], [FOOT, PORTAL_DEPTH]]
            if side * self.side < 0:
                corners, texture = corners[::-1], texture[::-1]
            self.facets["tunnels"].triangles(self.material, corners, TWO_TRIANGLES, texture, (0.4, 0, 1))

    def _lay_coping(self):
        low = self.frame.altitude + self.top
        self.tunnel.block(
            self.material if self.stone else "concrete",
            self.frame.place - self.outwards * 0.35,
            self.outwards,
            (low, low + 0.32),
            (0.5, self.half_width + 0.18),
            1.0 if self.stone else PLAIN_CONCRETE,
            (0.9, 0, 1) if self.stone else None,
        )

    def _stop_the_car(self):
        """The portal wall, for the collisions."""
        for side in (1, -1):
            inner, outer = self.half_opening * side, self.half_width * side
            corners = self._points([outer, inner, inner, outer], [FOOT, FOOT, 3.5, 3.5], 0.0)
            outside = np.cross(corners[1] - corners[0], corners[2] - corners[0]) @ self.normal > 0
            self.facets["clearance"].triangles(
                "concrete", corners, TWO_TRIANGLES if outside else TWO_TRIANGLES[:, ::-1]
            )

    def _lay_arch(self, offset, height, normal_offset, normal_height):
        """Projecting arch: stone voussoirs, or concrete hood."""
        width, forward = (0.62, 0.14) if self.stone else (0.42, 0.75)
        inner = offset, height, forward
        outer = offset - normal_offset * width, height - normal_height * width, forward
        along = np.r_[0, np.cumsum(np.hypot(np.diff(offset), np.diff(height)))]
        normals = np.c_[self.frame.left * normal_offset[:, None], normal_height]

        def texture(across):
            return np.vstack([np.c_[np.zeros(len(along)), along], np.c_[np.full(len(along), across), along]])

        self._strip(inner, outer, self.normal, texture(width))
        self._strip(outer, (*outer[:2], 0.0), -normals, texture(forward))
        self._strip(inner, (*inner[:2], 0.0), normals, texture(forward))

    def _hang_name(self, atlas, name):
        above = VAULT_HEIGHT + (0.86 if self.stone else 0.92)
        plates = Plates(self.tunnel.tile_facets, self.tunnel.tile, atlas)
        plates.hang(
            panels.portal_name(atlas, name, self.stone), self.frame.place, self.frame.altitude, self.outwards, above
        )

    def build(self, atlas, name):
        if self.facets is None:
            return
        opening = vault_section(np.array([self.half_opening]), 24)
        # the opening goes down to the foot of the wall
        offset = np.pad(opening.offset[0], 1, mode="edge")
        height = np.r_[FOOT, opening.height[0], FOOT]
        self._lay_wall(offset, height)
        self._lay_coping()
        self._stop_the_car()
        normals = (np.pad(values, 1, mode="edge") for values in (opening.normal_offset, opening.normal_height))
        self._lay_arch(offset, height, *normals)
        if "unnel" in name:
            self._hang_name(atlas, name)
