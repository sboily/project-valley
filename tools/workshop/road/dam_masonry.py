"""Draws the Chambon dam: parapets, faces of the wall, old spillway and its chute, valve chamber."""

from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d

from workshop.road.dam import (
    BATTER,
    CHUTE_LEFT_WALL,
    CHUTE_RIGHT_WALL,
    SPILLWAY,
    VALVE_CHAMBER,
    VALVE_CHAMBER_HALF_SIDES,
    VERTICAL_HEIGHT,
)
from workshop.road.structure import TEXTURE_PERIOD, Paint, Section, Structure, every_few, lay_pavement
from workshop.shapes.facets import vertex_normals
from workshop.shapes.polygons import polygons_of, triangulate
from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left

PAVEMENT = 0.90  # from the edge of the road to the parapet (m)
PARAPET = 0.76  # its height, without the coping (m)
COLOUR = (0.35, 0, 1)
LINING, FORMED, COPING, OBSTACLE = (Paint(name) for name in ("tun_lining", "tun_formed", "tun_kerb", "concrete"))
ROUNDING = 1.6  # height over which the vertical face turns into the slanted one (m)
VALVE_CHAMBER_ALTITUDES = (952.0, 964.8)
PLATFORM_NORTHING = 6443506  # of the small platform over the lake


class Pier(NamedTuple):
    """A pier of the old spillway, rounded towards the lake."""

    along: float  # the spillway (m)
    reach: float  # into the lake (m)
    half_width: float


PIERS = [
    Pier(2.0, 9.5, 1.0),
    Pier(13.5, 9.5, 1.0),
    Pier(26.0, 9.0, 2.1),
    Pier(39.0, 9.5, 1.0),
    Pier(51.0, 9.0, 1.0),
]


def _downstream_offset(height):
    """Of the downstream face from its top: vertical under the crest, then slanted down to the rock."""
    return BATTER * ROUNDING * np.logaddexp(0, (-height - VERTICAL_HEIGHT) / ROUNDING)


class DamMasonry:
    def __init__(self, dam, tile_facets, tile, ground):
        """ground(x, y): altitude of the terrain."""
        self.dam = dam
        self.ground = ground
        self.crest = Structure(dam.line, tile_facets, tile, 0, len(dam.line.axis) - 1)
        self.road = Structure(dam.route, tile_facets, tile, dam.start, dam.road_end)
        self.crest.darkest = self.road.darkest = 0.0
        self.along_crest = np.linspace(0, dam.length, int(dam.length / 2) + 1)
        self.along_road = np.linspace(self.road.start, self.road.end, int(self.road.length / 2) + 1)

    def build(self):
        """Returns the height of the visible concrete (m)."""
        dam, crest, road = self.dam, self.crest, self.road
        wall = dam.half_road + PAVEMENT
        lay_pavement(crest, self.along_crest[self.along_crest <= dam.turn_along + 1], 1, dam.half_road, wall)
        lay_pavement(road, self.along_road, -1, dam.half_road, wall)
        self._lay_parapet(crest, self.along_crest, 1)
        self._lay_parapet(road, self.along_road, -1)
        highest = self._lay_downstream_face()
        for group in ("tunnels", "clearance"):
            self._lay_upstream_faces(group)
        self._close_right_bank()
        self._build_spillway()
        self._build_platform()
        self._lay_chute()
        for line in (CHUTE_RIGHT_WALL, CHUTE_LEFT_WALL):
            self._build_wall(line, 0.7, 1.1, 3.0)
        self._build_valve_chamber()
        return highest

    # ------------------------------------------------------------ the wall
    def _lay_parapet(self, structure, along, side):
        """Solid low wall, coping, and drip edge over the drop."""
        inner, outer = self.dam.half_road + PAVEMENT, self.dam.face
        coping_inner, coping_outer, back = side * (inner - 0.05), side * (outer + 0.16), side * (outer + 0.10)
        top = PARAPET + 0.1
        structure.band(FORMED, along, (side * inner, PARAPET), (side * inner, 0.0), (-side, 0))
        structure.band(COPING, along, (coping_inner, top), (coping_outer, top), (0, 1))
        structure.band(COPING, along, (coping_inner, PARAPET), (coping_inner, top), (-side, 0))
        structure.band(COPING, along, (coping_outer, top), (coping_outer, PARAPET), (side, 0))
        structure.band(FORMED, along, (back, PARAPET), (back, -0.5), (side, 0))
        structure.band(FORMED, along, (back, -0.5), (side * outer, -0.5), (0, -1))
        along = along[every_few(along, 2)]
        structure.band(OBSTACLE, along, (side * inner, -0.06), (side * inner, 1.3), (-side, 0), "clearance")
        structure.band(OBSTACLE, along, (coping_outer, 1.3), (coping_outer, -0.5), (side, 0), "clearance")

    def _lay_downstream_face(self):
        heights = -np.r_[0.5, 2.0, np.arange(4, VERTICAL_HEIGHT + 5, 1.5), np.arange(VERTICAL_HEIGHT + 6.5, 100, 3.0)]
        above_ground = self._lay_face(self.along_crest, heights, "tunnels")
        bend = (VERTICAL_HEIGHT - 2, VERTICAL_HEIGHT, VERTICAL_HEIGHT + 2, VERTICAL_HEIGHT + 6)
        fewer = self.along_crest[every_few(self.along_crest, 2)]
        self._lay_face(fewer, -np.array([0.5, *bend, 40.0, 70.0, 99.0]), "clearance")
        return float(-np.where(above_ground > 0, heights, 0).min())

    def _lay_face(self, along, heights, group):
        """Down to 3 m under the ground. Returns the height of the points of the face above it."""
        offset = self.dam.face + _downstream_offset(heights)
        slope = 1 / (1 + np.exp((heights + VERTICAL_HEIGHT) / ROUNDING)) * BATTER
        norm = np.hypot(1, slope)
        unrolled = np.r_[0, np.cumsum(np.hypot(np.diff(offset), np.diff(heights)))]
        frames = self.crest.frames(along)
        places = frames.place[:, None] + frames.left[:, None] * offset[None, :, None]
        ground = self.ground(places[..., 0].ravel(), places[..., 1].ravel()).reshape(len(along), -1)
        above_ground = frames.altitude[:, None] + heights - ground
        shown = above_ground > -3.0
        cells = shown[:-1, :-1] | shown[1:, :-1] | shown[:-1, 1:] | shown[1:, 1:]
        offsets = np.broadcast_to(offset, (len(along), len(heights)))
        section = Section(offsets, heights, 1 / norm, slope / norm, unrolled)
        self.crest.sheet(LINING, along, section, group=group, cells=cells)
        return above_ground

    def _lay_upstream_faces(self, group):
        """Down into the water of the lake; and behind the bend of the road, on the right bank."""
        dam = self.dam
        along = self.along_road
        bottom = dam.lake_level - 4 - self.road.frames(along).altitude
        height = np.c_[np.full(len(along), -0.5), bottom]
        section = Section(np.full((len(along), 2), -dam.face), height, -1.0, 0.0, np.array([0, 24.0]))
        self.road.sheet(LINING, along, section, group=group)
        along = self.along_crest[self.along_crest >= dam.turn_along - 4]
        offset = np.full((len(along), 2), -dam.face)
        section = Section(offset, np.array([-0.08, -14.0]), -1.0, 0.0, np.array([0, 14.0]))
        self.crest.sheet(LINING, along, section, group=group)

    def _close_right_bank(self):
        end = self.crest.frame(self.dam.length)
        altitudes, half_sides = (end.altitude - 22, end.altitude - 0.05), (0.4, self.dam.face)
        self.crest.block("tun_formed", end.place - end.tangent * 0.4, end.tangent, altitudes, half_sides, 1.0, COLOUR)

    # ------------------------------------------------------------ the annexes
    def _route_along(self, away):
        """Distance along the route of the point where `away` is the smallest (one value per point of the dam)."""
        return self.road.known[np.argmin(away)]

    def _build_spillway(self):
        """Slab, plugged bays and piers."""
        dam = self.dam
        ends = [self._route_along(np.hypot(*(self.road.axis - place).T)) for place in SPILLWAY]
        frames = self.road.frames(np.linspace(*ends, 14))
        slab, bottom = float(frames.altitude.mean()) - 0.62, dam.lake_level - 4
        edge = frames.place - frames.left * (dam.face - 0.15)
        front = [dam.at_spillway(-1.0, 5.0), dam.at_spillway(dam.spillway_length + 1.5, 5.0)]
        self._raise(shapely.Polygon(np.vstack([edge, front[::-1]])).buffer(0), bottom, slab, True)
        plugs = shapely.LineString(front).buffer(0.22, cap_style="flat")
        self._raise(plugs, slab - 0.6, slab + 0.38, True, "tun_worn")
        for along, reach, half_width in PIERS:
            corners = [
                (along - half_width, 3),
                (along + half_width, 3),
                (along + half_width, reach - half_width),
                (along - half_width, reach - half_width),
            ]
            nose = shapely.Point(dam.at_spillway(along, reach - half_width)).buffer(half_width, quad_segs=5)
            pier = shapely.union(shapely.Polygon([dam.at_spillway(*corner) for corner in corners]), nose)
            self._raise(pier, bottom, slab + (0.05 if half_width < 2 else 0.85), True)

    def _build_platform(self):
        """Small platform over the lake, level with the road."""
        middle = self._route_along(np.abs(self.road.axis[:, 1] - PLATFORM_NORTHING))
        frames, face = self.road.frames(np.array([middle - 5, middle + 5])), self.dam.face
        near, far = (frames.place - frames.left * offset for offset in (face - 0.1, face + 2.1))
        top = float(frames.altitude.mean()) + 0.05
        self._raise(shapely.Polygon(np.vstack([near, far[::-1]])), self.dam.lake_level - 4, top, True)

    def _lay_chute(self):
        """Concrete floor."""
        points, triangles = triangulate(self.dam.chute, 2.0, 2.0)
        vertices = np.c_[points, self.dam.chute_floor(points) - 0.1]
        normals = vertex_normals(vertices, triangles)
        texture = points - np.floor(points[0] / TEXTURE_PERIOD) * TEXTURE_PERIOD
        tiles = np.floor(points[triangles].mean(1) / self.crest.tile).astype(int)
        for tile in np.unique(tiles, axis=0):
            part = triangles[(tiles == tile).all(1)]
            facets = self.crest.tile_facets[tuple(tile)]["tunnels"]
            facets.triangles("tun_worn", vertices, part, texture, (0.3, 0.0, 1.0), normals)

    def _build_valve_chamber(self):
        x, y = VALVE_CHAMBER
        half_x, half_y = VALVE_CHAMBER_HALF_SIDES
        low, high = VALVE_CHAMBER_ALTITUDES
        self._raise(shapely.box(x - half_x, y - half_y, x + half_x, y + half_y), low - 3, high)
        roof = shapely.box(x - half_x - 0.3, y - half_y - 0.3, x + half_x + 0.3, y + half_y + 0.3)
        self._raise(roof, high, high + 0.35, False, "tun_worn")

    # ------------------------------------------------------------ volumes
    def _raise(self, outline, low, high, solid=False, material="tun_lining"):
        """Straight volume between two altitudes. solid: the car collides with it."""
        for polygon in polygons_of(outline):
            corners = np.array(shapely.geometry.polygon.orient(polygon).exterior.coords)
            facets = self.crest.facets_at(corners[:-1].mean(0))
            if facets is None:
                continue
            starts, ends, count = corners[:-1], corners[1:], len(corners) - 1
            sides = ends - starts
            length = np.hypot(*sides.T)
            unrolled = np.r_[0, np.cumsum(length)]
            normals = np.c_[sides[:, 1], -sides[:, 0], np.zeros(count)] / length[:, None]
            quads = [(starts, low), (ends, low), (ends, high), (starts, high)]
            walls = np.stack([np.c_[line, np.full(count, z)] for line, z in quads], 1).reshape(-1, 3)
            first = np.arange(count)[:, None] * 4
            triangles = np.vstack([first + [0, 1, 2], first + [0, 2, 3]])
            depths = [
                (high - low, unrolled[:-1]),
                (high - low, unrolled[1:]),
                (0.0, unrolled[1:]),
                (0.0, unrolled[:-1]),
            ]
            texture = np.stack([np.c_[np.full(count, u), v] for u, v in depths], 1).reshape(-1, 2)
            facets["tunnels"].triangles(material, walls, triangles, texture, COLOUR, np.repeat(normals, 4, 0))
            points, top_triangles = triangulate(polygon, 50.0)
            top = np.c_[points, np.full(len(points), high)]
            texture = points - np.floor(points[0] / TEXTURE_PERIOD) * TEXTURE_PERIOD
            up = np.broadcast_to([0.0, 0, 1], top.shape)
            facets["tunnels"].triangles("tun_worn", top, top_triangles, texture, COLOUR, up)
            if solid:
                facets["clearance"].triangles("concrete", walls, triangles)
                facets["clearance"].triangles("concrete", top, top_triangles)

    def _build_wall(self, line, thickness, above, below):
        """Wall of the chute: follows the terrain, with a regular slope on top. above, below: height from the ground."""
        points = resample(line, 1.5)
        half = to_the_left(tangents(points)) * thickness / 2
        ground = gaussian_filter1d(self.dam.survey(*points.T), 2, mode="nearest")
        unrolled = distances_along(points)
        facets = self.crest.facets_at(points.mean(0))["tunnels"]
        left_top, right_top = (np.c_[points + side * half, ground + above] for side in (1, -1))
        left_foot, right_foot = (np.c_[points + side * half, ground - below] for side in (1, -1))
        i = np.arange(len(points) - 1)

        def texture(height):
            corners = ((height, i), (height, i + 1), (0, i + 1), (0, i))
            return np.stack([np.c_[0 * i + u, unrolled[v]] for u, v in corners], 1)

        for foot, top in ((right_foot, right_top), (left_foot[::-1], left_top[::-1])):
            faces = foot[i], foot[i + 1], top[i + 1], top[i]
            facets.quads("tun_worn", *faces, texture(above + below), COLOUR)
        faces = right_top[i], right_top[i + 1], left_top[i + 1], left_top[i]
        facets.quads("tun_worn", *faces, texture(thickness), COLOUR)
        height = above + below
        end = np.array([[[height, 0], [height, thickness], [0, thickness], [0, 0]]])
        first = right_foot[0], left_foot[0], left_top[0], right_top[0]
        last = left_foot[-1], right_foot[-1], right_top[-1], left_top[-1]
        for faces in (first, last):
            facets.quads("tun_worn", *(corner[None] for corner in faces), end, COLOUR)


def build_dam(dam, tile_facets, tile, ground, say):
    highest = DamMasonry(dam, tile_facets, tile, ground).build()
    say(
        f"Chambon dam: {dam.length:.0f} m of crest, {highest:.0f} m of visible concrete at most, "
        f"lake at {dam.lake_level:.0f} m, {dam.concrete.area / 1e4:.1f} ha on the ground"
    )
