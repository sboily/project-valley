"""The route as the "geometry" step wrote it for the game (route.json), read again by the steps that follow."""

import json

import numpy as np

from workshop.paths import ROUTE


class RouteFile:
    """Frame of the game: metres, x = east, y = up, z = south, counted from the origin tile."""

    def __init__(self, file=ROUTE):
        content = json.loads(file.read_text())
        self.step = content["step"]  # between two points of the axis (m)
        self.tile = content["tile"]  # side of a tile (m)
        self.tile_origin = content["tile_origin"]
        self.origin_east, self.origin_north = content["lambert93_origin"]
        self.points = np.array(content["points"])
        self.half_width = np.array(content["width"]) / 2
        self.tunnels = [(start, end) for start, end, *_ in content["tunnels"]]  # km
        self.one_way = content["unique"]  # stretches of the route: [start, end] (km)
        self.half_median = np.zeros(len(self.points))  # what separates both directions of the road (m)
        for first, half in content["medians"]:
            self.half_median[first : first + len(half)] = half
        self.detailed_mountains = [tuple(c) for c in content["massif"]]
        self.briancon = content.get("briancon", {})

    @property
    def plan(self):
        """The axis seen from above, in Lambert-93."""
        return np.c_[self.origin_east + self.points[:, 0], self.origin_north - self.points[:, 2]]
