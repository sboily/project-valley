"""Where an object stands, and the boxes that stop the cars."""

from dataclasses import dataclass
from typing import NamedTuple

import numpy as np

from workshop.village.drawing.mesh import MeshBuilder, Obstacle
from workshop.village.drawing.panel import Panel, axes


class Box(NamedTuple):
    """Upright box that a car cannot go through, in the frame of the object; half sizes and shifts in metres."""

    along: float
    across: float
    height: float
    forward: float = 0
    sideways: float = 0


@dataclass
class Spot:
    mesh: MeshBuilder
    centre: np.ndarray
    heading: float  # where the object faces, in degrees from north
    base: float  # altitude of the ground

    def panel(self, width=1.0):
        """Panel centred on the object, facing the same way."""
        return Panel.facing(self.mesh, self.centre, self.heading, width, self.base)

    def corners(self, box):
        along, outward = axes(self.heading)
        centre = self.centre + outward * box.forward + along * box.sideways
        a, b = along * box.along, outward * box.across
        return [centre - a - b, centre - a + b, centre + a + b, centre + a - b]

    def obstacles(self, boxes):
        """Four walls for each box."""
        walls = []
        for box in boxes:
            k = self.corners(box)
            bottom, top = self.base - 0.4, self.base + box.height
            walls += [Obstacle(k[i], k[(i + 1) % 4], bottom, top) for i in range(4)]
        return walls
