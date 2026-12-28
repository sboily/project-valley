"""Finds the part of the route that lies in front of the places given in a table."""

import numpy as np
import shapely

SIDES = {"L": 1, "R": -1}  # in the tables, looking in the driving direction


class RoadLine:
    def __init__(self, route):
        self.route = route
        self.line = shapely.LineString(route.axis)

    def between(self, places):
        """Ranks of the points of the route between two places."""
        last = len(self.route.axis) - 1
        first, end = sorted(int(round(self.line.project(shapely.Point(p)) / self.line.length * last)) for p in places)
        return np.arange(first, end + 1)

    def nearest(self, place):
        return int(np.argmin(np.hypot(*(self.route.axis - place).T)))

    def beside(self, ranks, side, distance):
        """Points at a distance from the edge of the road; side: 1 on the left, -1 on the right."""
        route = self.route
        return route.axis[ranks] + route.left[ranks] * (side * (route.half_width[ranks] + distance))[:, None]
