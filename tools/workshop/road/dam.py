"""Chambon dam: place of the concrete wall that carries the road, and relief around it.

Dimensions: data sheet and article of the French Committee on Dams (gravity dam, 294 m of crest, downstream batter of
0.70 to 0.75, straight on the right and in the centre, curved on the left, four bays of the spillway plugged in 1994);
line and profile read from IGN's aerial photo and laser survey.
Frame of the structure: `along` the crest from the left bank, `offset` downstream (to the left of the road), `height`
from the road. Places in Lambert-93, metres.
"""

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

from workshop.road.structure import Line, Structure
from workshop.shapes.polygons import between_lines, grid_of_points, polygons_of
from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left
from workshop.shapes.transitions import soft_step

LEFT_BANK = (946908.0, 6443329.0)
LAKE_START = (946925.7, 6443332.8)
ROAD_TURNS = (947002.0, 6443525.0)  # where the road leaves the crest, towards the bend
RIGHT_BANK = (947004.6, 6443568.0)
ON_THE_LAKE = np.array([(947060.0, 6443480.0), (947080.0, 6443440.0), (947040.0, 6443400.0), (947070.0, 6443500.0)])

FACE = 1.24  # upstream and downstream faces of the wall, from the edge of the road (m)
VERTICAL_HEIGHT = 13.0  # of the downstream face, under the crest (m)
BATTER = 0.74  # slope of this face further down (horizontal / vertical)
ROCK_FROM = 5.0  # from the downstream face: closer, the survey sees the wall and not the rock (m)
FARTHEST_FOOT = 60  # from the axis (m)

SPILLWAY = np.array([(946935.7, 6443329.6), (946976.9, 6443361.8)])  # line of the old bays
CHUTE_RIGHT_WALL = np.array(
    [(946952.5, 6443373.4), (946941.0, 6443380.4), (946929.0, 6443387.2), (946918.6, 6443393.6)]
)
CHUTE_LEFT_WALL = np.array(
    [(946927.7, 6443352.0), (946925.6, 6443361.0), (946923.2, 6443375.0), (946919.8, 6443383.5), (946914.6, 6443391.4)]
)
VALVE_CHAMBER = (946938.2, 6443459.5)  # at the foot of the dam
VALVE_CHAMBER_HALF_SIDES = (2.8, 5.2)  # towards the east, towards the north (m)


class Dam:
    def __init__(self, route, survey, tile):
        """survey: relief read by laser, which holds the dam; tile: side of the tiles (m)."""
        self.route = route
        self.survey = survey
        nearest = (int(route.axis_tree.query(place)[1]) for place in (LEFT_BANK, LAKE_START, ROAD_TURNS))
        self.start, self.lake_start, self.turn = nearest  # points of the route
        bridge = np.flatnonzero(route.on_bridge[self.turn : self.turn + 40])
        self.road_end = self.turn + (int(bridge[0]) if len(bridge) else 12)
        self.line = self._crest_line()
        self.crest = Structure(self.line, None, tile, 0, len(self.line.axis) - 1)
        self.tree = cKDTree(self.line.axis)
        self.length = self.crest.end
        self.turn_along = float(self.tree.query(route.axis[self.turn])[1] * self.line.step)
        self.half_road = float(self.line.half_width[0])
        self.face = self.half_road + FACE  # offset of both faces
        self.lake_level = float(np.median(survey(*ON_THE_LAKE.T)))
        between = np.diff(SPILLWAY, axis=0)[0]
        self.spillway_length = float(np.hypot(*between))
        self.along_spillway = between / self.spillway_length
        self.to_lake = np.array([self.along_spillway[1], -self.along_spillway[0]])
        self._find_footprints()
        self.sections = np.arange(0, self.length + 0.1, 2.0)
        self.foot = self._find_foot()  # offset at which the concrete meets the rock, for each section
        self.concrete = self._visible_concrete()
        self.zone = None  # see relief_points
        self._mark_route()

    # ------------------------------------------------------------ frame
    def _crest_line(self):
        """Axis of the crest, every metre: the route, then straight on to the right bank where the road turns."""
        route, start, turn = self.route, self.start, self.turn
        share = np.linspace(0, 1, 15)[1:, None]
        beyond = route.axis[turn] * (1 - share) + np.array(RIGHT_BANK) * share
        altitude = np.clip(route.street_height(*beyond.T), route.altitude[turn] - 0.4, route.altitude[turn] + 0.4)
        crest = slice(start, turn + 1)
        points = np.c_[np.vstack([route.axis[crest], beyond]), np.r_[route.altitude[crest], altitude]]
        for column in range(3):
            points[:, column] = gaussian_filter1d(points[:, column], 1.5, mode="nearest")
        points[: turn - start - 4] = np.c_[route.axis, route.altitude][start : turn - 4]
        points = resample(points, 1.0)
        tangent = tangents(points)
        return Line(
            axis=points[:, :2],
            tangent=tangent,
            left=to_the_left(tangent),
            altitude=points[:, 2],
            half_width=np.full(len(points), float(route.half_width[start:turn].mean())),
            step=float(distances_along(points)[-1]) / (len(points) - 1),
        )

    def at(self, along, offset):
        """Places, in the frame of the crest."""
        frames = self.crest.frames(along)
        return frames.place + frames.left * np.asarray(offset)[:, None]

    def locate(self, points):
        """The reverse: along, offset, and altitude of the road there."""
        line = self.line
        nearest = self.tree.query(points)[1]
        away = points - line.axis[nearest]
        along = nearest * line.step + (away * line.tangent[nearest]).sum(1)
        return along, (away * line.left[nearest]).sum(1), line.altitude[nearest]

    def at_spillway(self, along, towards_lake):
        """Place in the frame of the old spillway."""
        return SPILLWAY[0] + self.along_spillway * along + self.to_lake * towards_lake

    # ------------------------------------------------------------ footprints
    def _find_footprints(self):
        kept = slice(self.lake_start, self.road_end + 1)
        axis, left, half_width = (values[kept] for values in (self.route.axis, self.route.left, self.route.half_width))

        def beside(margin):
            """Line on the side of the lake, this far from the edge of the road."""
            return axis + left * (-1 * (half_width + margin))[:, None]

        corners = ((-2, -6), (self.spillway_length + 3, -6), (self.spillway_length + 3, 12), (-2, 12))
        self.spillway = shapely.Polygon([self.at_spillway(*corner) for corner in corners])
        self.upstream = shapely.union_all([between_lines(beside(0.5), beside(14.0)), self.spillway])
        lake_side = shapely.union_all([between_lines(beside(FACE - 0.1), beside(9.0)), self.spillway])
        self.water = lake_side.difference(between_lines(beside(-9.0), beside(FACE - 0.1)))
        along = np.arange(0, self.length + 0.1, 3.0)
        edge = np.where(along < self.turn_along, self.half_road + 0.5, self.face - 0.35)
        self.downstream = between_lines(self.at(along, edge), self.at(along, np.full(len(along), 60.0)))
        first, last = (self.locate(wall[:1])[0][0] for wall in (CHUTE_LEFT_WALL, CHUTE_RIGHT_WALL))
        top = self.at(np.linspace(first, last, 12), np.full(12, self.face - 0.2))
        self.chute = shapely.Polygon(np.vstack([top, CHUTE_RIGHT_WALL, CHUTE_LEFT_WALL[::-1]])).buffer(0)

    def _visible_concrete(self):
        """Surface of the wall seen from above: from the parapet down to the rock, with the annexes."""
        x, y = VALVE_CHAMBER
        upstream = self.at(self.sections, np.full(len(self.sections), -self.face))
        return shapely.union_all(
            [
                between_lines(upstream, self.at(self.sections, self.foot)),
                self.spillway,
                self.chute.buffer(1.0),
                shapely.box(x - 4, y - 6.5, x + 4, y + 6.5),
            ]
        )

    def _mark_route(self):
        """Notes in the route the points that are on the dam, and those that run along it."""
        route = self.route
        ranks = np.arange(len(route.axis))
        route.on_dam = (ranks >= self.start) & (ranks <= self.road_end)
        left_edge = route.axis + route.left * (route.half_width + 0.55)[:, None]
        count = len(self.sections)
        crest = between_lines(
            self.at(self.sections, np.full(count, -self.face - 3)),
            self.at(self.sections, np.full(count, self.face + 3)),
        )
        along_crest = shapely.contains_xy(crest, *left_edge.T) & (np.abs(ranks - self.turn) < 40)
        route.beside_dam = {-1: route.on_dam, 1: route.on_dam | along_crest}

    # ------------------------------------------------------------ rock and concrete
    def _rock(self, points, altitude):
        """What the survey sees downstream: along, offset, altitude of the rock, altitude of the concrete there.

        altitude: that of the relief at each point; right next to the wall, that of the first reliable points is used.
        """
        along, offset, crest = self.locate(points)
        reliable = self.face + ROCK_FROM
        rock = altitude.copy()
        near = offset < reliable
        if near.any():
            rock[near] = self.survey(*self.at(along[near], np.full(near.sum(), reliable)).T)
        below = np.maximum(np.maximum(offset, reliable) - self.face, 0) / BATTER
        return along, offset, rock, crest + (-VERTICAL_HEIGHT - below)

    def _find_foot(self):
        """Offset, for each section, beyond which the rock sticks out of the face over four metres."""
        offsets = np.arange(self.face + 2.5, FARTHEST_FOOT, 1.0)
        points = self.at(np.repeat(self.sections, len(offsets)), np.tile(offsets, len(self.sections)))
        _, _, rock, concrete = self._rock(points, self.survey(*points.T))
        out = (soft_step((rock - concrete - 1.2) / 0.8) > 0.5).reshape(len(self.sections), -1)
        out[:, :-3] &= out[:, 1:-2] & out[:, 2:-1] & out[:, 3:]
        foot = np.where(out.any(1), offsets[out.argmax(1)], offsets[-1])
        return gaussian_filter1d(foot, 1.0)

    def _downstream_ground(self, points, altitude):
        """Rock where it sticks out of the face, buried under the concrete elsewhere."""
        along, offset, rock, concrete = self._rock(points, altitude)
        to_rock = np.interp(along, self.sections, self.foot) - offset
        share = soft_step((rock - concrete - 0.4) / 0.6) * soft_step((4.0 - to_rock) / 2.0)
        buried = np.minimum(rock, concrete) - 0.6 - 1.9 * soft_step((to_rock - 2.0) / 6.0)
        return rock * share + buried * (1 - share)

    def chute_floor(self, points):
        """Altitude of the ground under the chute."""
        along, offset, _ = self.locate(points)
        reliable = self.face + ROCK_FROM
        nearest = self.at(along, np.maximum(offset, reliable))
        return np.where(offset < reliable, self.survey(*nearest.T), self.survey(*points.T))

    # ------------------------------------------------------------ for the terrain
    def without_wall(self, x, y, altitude):
        """Relief without the wall, which the laser survey had melted into the mountain."""
        points = np.c_[x, y]
        around = np.flatnonzero(self.tree.query(points, distance_upper_bound=75)[0] < 75)
        if not len(around):
            return altitude
        altitude = altitude.copy()
        inside = around[shapely.contains_xy(self.downstream, *points[around].T)]
        if len(inside):
            altitude[inside] = self._downstream_ground(points[inside], altitude[inside])
        inside = around[shapely.contains_xy(self.upstream, *points[around].T)]
        if len(inside):
            distance, nearest = self.route.axis_tree.query(points[inside])
            share = soft_step((distance - self.route.half_width[nearest] - 9) / 5)
            share = share * ~shapely.contains_xy(self.spillway, *points[inside].T)
            bottom = (self.lake_level - 2.2) * (1 - share) + altitude[inside] * share
            altitude[inside] = np.minimum(altitude[inside], bottom)
        inside = around[shapely.contains_xy(self.chute.buffer(0.6), *points[around].T)]
        if len(inside):
            altitude[inside] = self.chute_floor(points[inside]) - 0.55
        return altitude

    def join_lake(self, water, lakes):
        """The lake touches the upstream face, without the false bank of the survey. Returns both, changed.

        water: all the surfaces of water; lakes: [(outline, level)].
        """

        def is_ours(lake):
            return lake.intersects(self.water) and lake.area > 1e4

        self.lake_level = next((level for lake, level in lakes if is_ours(lake)), self.lake_level)
        joined = [(shapely.union(lake, self.water) if is_ours(lake) else lake, level) for lake, level in lakes]
        largest = [(max(polygons_of(lake), key=lambda polygon: polygon.area), level) for lake, level in joined]
        return shapely.union(water, self.water), largest

    def relief_points(self, water):
        """Points of the relief of the dam itself; they replace those of the ordinary grid in self.zone."""
        other_banks = shapely.difference(water, self.water.buffer(60)).buffer(5.0)
        self.zone = shapely.union_all([self.downstream.difference(other_banks), self.upstream, self.chute])
        shapely.prepare(self.zone)
        points = []
        along = np.arange(0, self.length, 2.0)
        for margin in np.r_[0.55, FACE + 0.5, FACE + np.arange(2.5, 56, 2.5)]:
            on_road_side = (along < self.turn_along) | (margin > FACE)
            points.append(self.at(along, np.where(on_road_side, self.half_road + margin, self.face - 0.3)))
        route, kept = self.route, np.arange(self.lake_start, self.road_end + 1)
        for margin in (0.55, 1.8, 4.0, 7.0, 10.0, 13.0):
            points.append(route.axis[kept] - route.left[kept] * (route.half_width[kept] + margin)[:, None])
        a, b = np.meshgrid(np.arange(-2, self.spillway_length + 3, 3.0), np.arange(-3, 12, 3.0))
        points.append(self.at_spillway(a.ravel()[:, None], b.ravel()[:, None]))
        points += [self.at(self.sections, self.foot), self.at(self.sections, self.foot - 0.7)]
        points = np.vstack(points)
        chute = self.chute.buffer(0.5)
        in_chute = grid_of_points(self.chute.bounds, 1.8)
        points = np.vstack(
            [
                points[~shapely.contains_xy(chute, *points.T)],
                in_chute[shapely.contains_xy(chute, *in_chute.T)],
            ]
        )
        return points[shapely.contains_xy(self.zone, *points.T)]
