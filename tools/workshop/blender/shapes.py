"""Small solids made of triangles, put together with NumPy before Blender sees them."""

from dataclasses import dataclass

import numpy as np


@dataclass
class Shape:
    vertices: np.ndarray  # (n, 3)
    triangles: np.ndarray  # (m, 3), anticlockwise seen from outside
    uv: np.ndarray  # (m, 3, 2): one pair per corner of each triangle

    def flipped(self):
        return Shape(self.vertices, self.triangles[:, ::-1], self.uv[:, ::-1])

    def turned_outwards(self):
        """Its triangles all face the same side; the sign of the volume tells which."""
        corners = self.vertices[self.triangles] - self.vertices.mean(0)
        volume = np.einsum("ij,ij->i", corners[:, 0], np.cross(corners[:, 1], corners[:, 2])).sum()
        return self if volume > 0 else self.flipped()


def joined(shapes):
    first = np.cumsum([0] + [len(shape.vertices) for shape in shapes])
    return Shape(
        np.vstack([shape.vertices for shape in shapes]),
        np.vstack([shape.triangles + start for shape, start in zip(shapes, first[:-1], strict=True)]),
        np.vstack([shape.uv for shape in shapes]),
    )
