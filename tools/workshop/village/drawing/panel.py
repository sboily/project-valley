"""Upright plane to draw on, with its own frame, in metres: u to the right, v up, d towards the person who looks at it.

Letters of the sides of a box (sides="flrtkb"): f front, l left, r right, t top, k back, b bottom.
"""

import numpy as np

from workshop.village.drawing.outlines import triangulate


def axes(heading):
    """Unit vectors (along, outward) of an object that faces a heading, in degrees from north."""
    a = np.radians(heading)
    outward = np.array([np.sin(a), np.cos(a)])
    return np.array([-outward[1], outward[0]]), outward


def footing(centre, heading, width):
    """Bottom left and bottom right corners of a panel centred on a place and facing a heading."""
    along, _ = axes(heading)
    return centre - along * width / 2, centre + along * width / 2


def measure(start, end):
    """Length of the foot of a wall, and its unit vectors (along, outward)."""
    length = np.hypot(*(end - start))
    along = (end - start) / length
    return length, along, np.array([along[1], -along[0]])


class Panel:
    """start, end: bottom left and bottom right corners, seen from outside; base: altitude of v = 0."""

    def __init__(self, mesh, start, end, base):
        self.mesh = mesh
        self.start = np.asarray(start, float)
        self.length = float(np.hypot(*(np.asarray(end) - start)))
        self.along = (np.asarray(end) - start) / self.length
        self.outward = np.array([self.along[1], -self.along[0]])
        self.base = base

    @classmethod
    def facing(cls, mesh, centre, heading, width, base):
        return cls(mesh, *footing(centre, heading, width), base)

    def back(self, width):
        """The other side of an object as wide as this."""
        return Panel(self.mesh, self.start + self.along * width, self.start, self.base)

    def point(self, u, v, d=0.0):
        u, v, d = np.broadcast_arrays(np.asarray(u, float), v, d)
        a, t, n = self.start, self.along, self.outward
        return np.stack([a[0] + t[0] * u + n[0] * d, a[1] + t[1] * u + n[1] * d, self.base + v], -1)

    def quad(self, material, corners, colour, uv=None, vertical_grain=False):
        """corners: four (u, v, d); without uv, the image keeps its real size; vertical_grain: the wood stands up."""
        w = np.asarray(corners, float)
        if uv is None:
            across = w[:, 2] if np.ptp(w[:, 0]) < 1e-6 else 0
            level = w[:, 2] if np.ptp(w[:, 1]) < 1e-6 else 0
            uv = np.c_[w[:, 0] + across, w[:, 1] + level]
        uv = np.asarray(uv, float)
        self.mesh.quad(material, self.point(*w.T), uv[:, ::-1] if vertical_grain else uv, colour)

    def face(self, material, u, v, d, colour, vertical_grain=False):
        """Rectangle parallel to the panel; u, v: (from, to)."""
        (u0, u1), (v0, v1) = u, v
        self.quad(material, [(u0, v0, d), (u1, v0, d), (u1, v1, d), (u0, v1, d)], colour, None, vertical_grain)

    def box(self, material, u, v, d, colour, vertical_grain=False, sides="flrtb"):
        """u, v, d: (from, to)."""
        (u0, u1), (v0, v1), (d0, d1) = u, v, d
        corners = {
            "f": [(u0, v0, d1), (u1, v0, d1), (u1, v1, d1), (u0, v1, d1)],
            "k": [(u1, v0, d0), (u0, v0, d0), (u0, v1, d0), (u1, v1, d0)],
            "r": [(u1, v0, d1), (u1, v0, d0), (u1, v1, d0), (u1, v1, d1)],
            "l": [(u0, v0, d0), (u0, v0, d1), (u0, v1, d1), (u0, v1, d0)],
            "t": [(u0, v1, d1), (u1, v1, d1), (u1, v1, d0), (u0, v1, d0)],
            "b": [(u0, v0, d0), (u1, v0, d0), (u1, v0, d1), (u0, v0, d1)],
        }
        for side in corners:  # always in this order
            if side in sides:
                self.quad(material, corners[side], colour, None, vertical_grain)

    def polygon(self, material, outline, d, colour, vertical_grain=False):
        w = triangulate(outline)
        if len(w):
            uv = w[:, ::-1] if vertical_grain else w
            self.mesh.triangles(material, self.point(w[:, 0], w[:, 1], d), uv, colour)
