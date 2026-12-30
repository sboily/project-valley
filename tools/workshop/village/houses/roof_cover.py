"""Drawing of a roof: top, underside and edges of its slopes, then the steps between them.

A high step is a real facade, set back above a lower roof; a smaller one may hold a dormer window.
"""

from typing import NamedTuple

import numpy as np
import shapely

from workshop.village.drawing.colours import WOODS, linear
from workshop.village.drawing.mesh import Obstacle
from workshop.village.drawing.outlines import triangulate
from workshop.village.drawing.panel import measure
from workshop.village.drawing.wall import Finish, Plinth, Profile, Wall
from workshop.village.houses.facades import dress
from workshop.village.houses.imagined import HouseFacade
from workshop.village.houses.openings import window
from workshop.village.houses.roof_planes import THICKNESS, altitude
from workshop.village.survey import facade_near

ALMOST_FLAT = 0.07  # slope under which a roof is a slab
TERRACE = linear("8f8b84")
UNDERSIDE = linear("6f5036")


class Step(NamedTuple):
    """Vertical face between two slopes, seen from the lower one; upper, lower: altitudes at both ends."""

    start: np.ndarray
    end: np.ndarray
    length: float
    upper: list
    lower: list

    @property
    def height(self):
        return min(self.upper[0] - self.lower[0], self.upper[1] - self.lower[1])


def _step(start, end, slope, other):
    """None when both slopes meet at the same altitude."""
    length, _, outward = measure(start, end)
    if length < 0.05:
        return None
    one, two = ([altitude(s.plane, *p) for p in (start, end)] for s in (slope, other))
    if max(abs(one[0] - two[0]), abs(one[1] - two[1])) < 0.05:
        return None
    upper, lower, below = (one, two, other) if sum(one) > sum(two) else (two, one, slope)
    if not below.outline.contains(shapely.Point((start + end) / 2 + outward * 0.03)):
        start, end, upper, lower = end, start, upper[::-1], lower[::-1]
    return Step(start, end, length, upper, lower)


class RoofCover:
    """dressing: that of a building of the valley, which also draws the facades set back."""

    def __init__(self, mesh, house, roof, looks, clearance, dressing=None):
        self.mesh, self.house, self.roof, self.looks = mesh, house, roof, looks
        self.clearance, self.dressing = clearance, dressing

    def draw(self, with_setbacks):
        """with_setbacks: the high steps are facades, with windows."""
        slopes = self.roof.slopes
        for slope in slopes:
            self._slope(slope)
        for n, slope in enumerate(slopes):
            for other in slopes[n + 1 :]:
                if slope.plane is other.plane or not slope.outline.intersects(other.outline):
                    continue
                border = slope.outline.boundary.intersection(other.outline.boundary)
                for line in getattr(border, "geoms", [border]):
                    if line.geom_type != "LineString":
                        continue
                    points = np.array(line.coords)
                    for start, end in zip(points[:-1], points[1:], strict=True):
                        if step := _step(start, end, slope, other):
                            self._step(step, with_setbacks)

        for dormer in self.roof.dormers:
            if not dormer.on_wall:
                self._dormer_window(dormer)

    def _dormer_window(self, dormer):
        """On the front of a dormer that stands on the roof."""
        across = np.array([-dormer.outward[1], dormer.outward[0]])
        start, end = (dormer.foot + side * across * dormer.width / 2 for side in (-1, 1))
        x, y = dormer.foot + dormer.outward * 0.05
        below = [
            altitude(slope.plane, x, y) for slope in self.roof.slopes if slope.outline.contains(shapely.Point(x, y))
        ]
        opening = dormer.opening(below[0]) if below else None
        if opening:
            width, bottom, height = opening
            front = Wall(self.mesh, start, end, bottom, self.looks.walls, detailed=False)
            window(front, (front.length - width) / 2, 0.0, width, height)

    def _slope(self, slope):
        w = triangulate(slope.outline)
        if not len(w):
            return
        plane, looks = slope.plane, self.looks
        z = altitude(plane, *w.T)
        steepness = np.hypot(plane[0], plane[1])
        uphill = np.array(plane[:2]) / steepness if steepness > 0.01 else np.array([0.0, 1.0])
        uv = np.c_[w @ np.array([uphill[1], -uphill[0]]), w @ uphill * np.hypot(1, steepness)]
        uv -= np.floor(uv.min(0))
        flat = steepness <= ALMOST_FLAT
        material, colour = ("v_plaster", TERRACE) if flat else (looks.roof_material, looks.roof_colour)
        self.mesh.triangles(material, np.c_[w, z], uv, colour)
        back = np.arange(len(w)).reshape(-1, 3)[:, ::-1].ravel()
        self.mesh.triangles("v_wood", np.c_[w, z - THICKNESS][back], uv[back], UNDERSIDE)
        ring = np.array(slope.outline.exterior.coords)
        middles = shapely.points((ring[1:] + ring[:-1]) / 2)
        outside = shapely.distance(middles, self.roof.outline.boundary) < 0.02
        for a, b in zip(ring[:-1][outside], ring[1:][outside], strict=True):
            bottom, top = ([altitude(plane, *p) + h for p in (a, b)] for h in (-THICKNESS, 0.01))
            self._edge(a, b, bottom, top, looks.walls.colour if flat else looks.roof_edge)

    def _edge(self, start, end, bottom, top, colour):
        """Board at the edge of a roof."""
        length = np.hypot(*(end - start))
        corners = [[*start, bottom[0]], [*end, bottom[1]], [*end, top[1]], [*start, top[0]]]
        self.mesh.quad("v_wood", corners, [(0, 0), (length, 0), (length, 0.2), (0, 0.2)], colour)

    def _step(self, step, with_setbacks):
        height, length = step.height, step.length
        high = height > 0.4
        top = [z - (THICKNESS if high else 0) for z in step.upper]
        bottom = [min(z, limit) for z, limit in zip(step.lower, step.upper, strict=True)]
        start, end, walls = step.start, step.end, self.looks.walls
        if height > 2.0 and length > 1.8 and with_setbacks and self._setback(step, bottom, top):
            self._edge(start, end, top, step.upper, self.looks.roof_edge)
            return
        corners = [[*start, bottom[0]], [*end, bottom[1]], [*end, top[1]], [*start, top[0]]]
        uv = [(0, 0), (length, 0), (length, top[1] - bottom[1]), (0, top[0] - bottom[0])]
        if high:
            finish = self.looks.steps or Finish(walls.colour, walls.woodwork)
            self.mesh.quad(finish.material, corners, uv, finish.colour)
            self._edge(start, end, top, step.upper, self.looks.roof_edge)
        else:
            self.mesh.quad("v_wood", corners, uv, self.looks.roof_edge)
        if self.house.detailed and not self.dressing and height > 1.25 and length > 1.1:
            dormer = Wall(self.mesh, start, end, max(bottom), Finish(walls.colour, WOODS[1]), detailed=False)
            window(dormer, length / 2 - 0.4, 0.25, 0.8, min(1.0, height - THICKNESS - 0.4))

    def _setback(self, step, bottom, top):
        """Facade set back above a lower roof; False when it is too small to draw."""
        house, length, base = self.house, step.length, max(bottom)
        heights = [z - base for z in top]
        low = [z - base - 0.05 for z in bottom]
        outline = shapely.Polygon([(0, low[0]), (length, low[1]), (length, heights[1]), (0, heights[0])])
        profile = Profile(outline, [0, length], heights)
        self.mesh.obstacles.append(Obstacle(step.start, step.end, min(bottom), min(top)))
        if not outline.is_valid or outline.area <= 1:
            return False
        colour = self.looks.walls.colour
        surveyed = facade_near(house.facades, (step.start + step.end) / 2, 0.8)
        finish = Finish(colour, self.looks.walls.woodwork)
        if surveyed:
            finish = Finish(*surveyed.finish(colour)[:2])
        wall = Wall(self.mesh, step.start, step.end, base, finish, house.detailed, self.clearance)
        if surveyed:
            dress(wall, surveyed, profile, -9)
        elif self.dressing:
            self.dressing.dress_setback(wall, profile)
        else:
            rng = np.random.default_rng(int(abs(step.start[0] * 10)) % 99991)
            storeys = house.topo["nombre_d_etages"]
            HouseFacade(wall, profile, storeys, rng, open_at=lambda u: True).draw(entrance=False)
        wall.fill(outline, Plinth(0, colour))
        return True
