"""Wall of a building: a panel with its finish, its holes and its claddings."""

from collections.abc import Callable
from dataclasses import dataclass
from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import STONE
from workshop.village.drawing.panel import Panel

ROAD_HALF_WIDTH = 3.45  # m
HEADROOM = 4.4  # above this height, a balcony bothers nobody (m)


class Finish(NamedTuple):
    """What a wall is made of."""

    colour: np.ndarray
    woodwork: np.ndarray  # colour of the shutters, doors, window frames and balconies
    material: str = "v_plaster"


class Plinth(NamedTuple):
    """Bottom of a wall painted in another colour."""

    height: float
    colour: np.ndarray


class Profile(NamedTuple):
    """What shows of a wall under its roof."""

    outline: shapely.Polygon
    places: np.ndarray  # u of the points where the slope of the roof changes
    heights: np.ndarray  # under the roof, at these places

    def height(self, u):
        return float(np.interp(u, self.places, self.heights))


class Cladding(NamedTuple):
    """Wood or stone on a part of a wall."""

    material: str
    outline: shapely.Polygon
    thickness: float
    colour: np.ndarray
    joined: bool = False  # boards stand up, and the inner faces of the openings start from its face


@dataclass
class RoadClearance:
    """Keeps what sticks out of the walls away from the road of the game."""

    road: shapely.LineString  # axis
    ground: Callable  # altitude at x, y
    recess: np.ndarray  # the whole building is moved by this much once it is drawn

    def reach(self, wall, u, wanted, v, margin):
        """Possible depth of something that starts at the height v, between two places u of the wall."""
        places = np.linspace(*u, max(2, int(abs(u[1] - u[0]) / 0.5) + 1))
        q = wall.point(places, 0.0, wanted)[:, :2] + self.recess
        if wall.base + v - float(np.max(self.ground(q[:, 0], q[:, 1]))) > HEADROOM:
            return wanted
        d = wanted
        while d > 0.05 and self._to_the_road(wall.point(places, 0.0, d)) < ROAD_HALF_WIDTH + margin:
            d -= 0.1
        return max(d, 0.0)

    def _to_the_road(self, points):
        return shapely.distance(self.road, shapely.points(points[:, :2] + self.recess)).min()


class Wall(Panel):
    """detailed: with everything that shows from the road; clearance: None far from the road."""

    def __init__(self, mesh, start, end, base, finish, detailed=True, clearance=None):
        super().__init__(mesh, start, end, base)
        self.finish = finish
        self.detailed = detailed
        self.clearance = clearance
        self.holes = []
        self.claddings = []
        self.sill = STONE  # colour of the window sills
        self.relief = 1.0  # of the claddings: under 0.3, they stay behind the windows of a wall without details
        self.seed = float(start[0] * 7.3 % 50)

    @property
    def colour(self):
        return self.finish.colour

    @property
    def woodwork(self):
        return self.finish.woodwork

    def reach(self, u0, u1, wanted, v=0.0, margin=0.25):
        """How far something may stick out without overhanging the road."""
        return self.clearance.reach(self, (u0, u1), wanted, v, margin) if self.clearance else wanted

    def clad(self, u, v, width, height, material, colour, outline, joined=False):
        """outline: of the whole wall; joined: see Cladding."""
        part = shapely.box(max(u, 0), v, min(u + width, self.length), v + height).intersection(outline)
        if not part.is_empty:
            thickness = (0.05 if material == "v_wood" else 0.06) * self.relief
            self.claddings.append(Cladding(material, part, thickness, colour, joined))

    def reveal(self, outline, depth, colour, material=None):
        """Hole in the wall, outline counterclockwise: the inner faces, down to a depth."""
        self.holes.append(shapely.Polygon(outline))
        material = material or self.finish.material
        middle, front = shapely.Point(outline.mean(0)), 0
        for cladding in self.claddings:
            if cladding.outline.contains(middle):
                material, colour = cladding.material, cladding.colour * 0.9
                front = cladding.thickness if cladding.joined else 0
        for p, q in zip(outline, np.roll(outline, -1, 0), strict=True):
            length = np.hypot(*(q - p))
            corners = [(p[0], p[1], front), (q[0], q[1], front), (q[0], q[1], -depth), (p[0], p[1], -depth)]
            self.quad(material, corners, colour, [(0, 0), (length, 0), (length, depth), (0, depth)])

    def surround(self, outline, width, thickness, colour, material="v_plaster"):
        """Raised band around an opening, except at the bottom."""
        path = shapely.LineString(np.vstack([outline[1:], outline[:1]]))
        band = path.buffer(width, cap_style="flat", join_style="mitre").difference(shapely.Polygon(outline))
        self.polygon(material, band, thickness, colour)
        if self.detailed:
            largest = max(getattr(band, "geoms", [band]), key=lambda g: g.area)
            edge = shapely.geometry.polygon.orient(largest).exterior.coords
            for p, q in zip(edge[:-1], edge[1:], strict=True):
                corners = [(p[0], p[1], 0), (q[0], q[1], 0), (q[0], q[1], thickness), (p[0], p[1], thickness)]
                self.quad(material, corners, colour)

    def fill(self, outline, plinth):
        """The wall itself, last: its outline without the holes, the claddings and the plinth."""
        holes = shapely.union_all(self.holes) if self.holes else None
        left = outline.difference(holes) if holes else outline
        for cladding in self.claddings:
            part = cladding.outline.difference(holes) if holes else cladding.outline
            upright = cladding.joined and cladding.material == "v_wood"
            self.polygon(cladding.material, part, cladding.thickness, cladding.colour, upright)
            if self.detailed:
                x0, y0, x1, _ = cladding.outline.bounds
                d = cladding.thickness
                underside = [(x0, y0, 0), (x1, y0, 0), (x1, y0, d), (x0, y0, d)]
                self.quad(cladding.material, underside, cladding.colour * 0.7)
            left = left.difference(cladding.outline)
        if plinth.height > 0:
            bottom = shapely.box(-1, -99, self.length + 1, plinth.height)
            self.polygon(self.finish.material, left.intersection(bottom), 0, plinth.colour)
            left = left.difference(bottom)
        self.polygon(self.finish.material, left, 0, self.colour)
