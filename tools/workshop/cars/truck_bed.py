"""Wooden bed of the truck: floor, side panels, posts. The original model only has the chassis."""

import numpy as np

from workshop.cars.glb import Primitive

FLOOR = 1.28  # height (m)
REAR, FRONT = -3.45, -0.42
HALF_WIDTH = 1.12
CORNERS = ((0, 0), (1, 0), (1, 1), (0, 1))


def box(low, high, material="bed"):
    """Block between two opposite corners; the image runs along the longest side, 2 m per repeat."""
    low, high = np.array(low), np.array(high)
    positions, normals, uv, triangles = [], [], [], []
    for axis in range(3):
        across, along = [k for k in range(3) if k != axis]
        if high[across] - low[across] > high[along] - low[along]:
            u, v = across, along
        else:
            u, v = along, across
        for sign in (-1, 1):
            first = len(positions)
            normal = np.zeros(3)
            normal[axis] = sign
            for i, j in CORNERS:
                point = np.zeros(3)
                point[axis] = high[axis] if sign > 0 else low[axis]
                point[across] = (low, high)[i][across]
                point[along] = (low, high)[j][along]
                positions.append(point)
                normals.append(normal)
                uv.append((point[u] / 2.0, point[v] / 2.0))
            indices = [first, first + 1, first + 2, first, first + 2, first + 3]
            turn = np.cross(positions[first + 1] - positions[first], positions[first + 2] - positions[first])
            triangles += indices if turn[axis] * sign > 0 else indices[::-1]
    return Primitive(material, np.array(positions), np.array(normals), np.array(uv), np.array(triangles).reshape(-1, 3))


def joined(boxes):
    """A single primitive, with the material of the first."""
    starts = np.cumsum([0] + [len(b.positions) for b in boxes[:-1]])
    return Primitive(
        boxes[0].material,
        np.concatenate([b.positions for b in boxes]),
        np.concatenate([b.normals for b in boxes]),
        np.concatenate([b.uv for b in boxes]),
        np.concatenate([b.triangles + start for b, start in zip(boxes, starts, strict=True)]),
    )


def bed():
    w, y = HALF_WIDTH, FLOOR
    planks = [
        box((-w, y - 0.06, REAR), (w, y, FRONT)),
        box((-w, y, REAR), (-w + 0.035, y + 0.46, FRONT)),
        box((w - 0.035, y, REAR), (w, y + 0.46, FRONT)),
        box((-w, y, REAR), (w, y + 0.46, REAR + 0.035)),
        box((-w, y, FRONT - 0.035), (w, y + 0.62, FRONT)),
    ]
    posts = [
        box((x - 0.035, y - 0.14, z - 0.04), (x + 0.035, y + 0.50, z + 0.04))
        for x in (-w - 0.02, w + 0.02)
        for z in (-3.40, -2.44, -1.44, -0.47)
    ]
    joists = [box((-w * 0.96, y - 0.16, z - 0.05), (w * 0.96, y - 0.06, z + 0.05)) for z in np.arange(-3.2, -0.5, 0.52)]
    beams = [box((x - 0.05, 0.86, -3.3), (x + 0.05, y - 0.16, -0.5)) for x in (-0.42, 0.42)]
    return joined(planks + posts + joists + beams)


def rear_lights():
    return [box((x - 0.06, 0.98, -3.50), (x + 0.06, 1.10, -3.47), "stop") for x in (-0.86, 0.86)]
