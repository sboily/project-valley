"""Places of the lamps of the street lighting, read from the meshes of the "geometry" step.

Writes street_lamps.bin: x, y, z in the world of the game, then the kind of lamp (KINDS).
"""

import numpy as np
from scipy.spatial import cKDTree

from workshop.paths import ASSETS, MESHES
from workshop.route_file import RouteFile

TALL_ROAD_LAMP, STREET_LAMP, CANOPY_LAMP = range(3)
# mesh that holds the lamps, size of the lit face (m), kind
KINDS = [
    ("structures|light_pole", (0.64, 0.26), TALL_ROAD_LAMP),
    ("village|lamp_neutral", (0.48, 0.18), STREET_LAMP),
    ("village|light_pole", (0.64, 0.26), TALL_ROAD_LAMP),
    ("village|lamp_white", (0.60, 0.30), CANOPY_LAMP),
]


def lit_faces(vertices, faces, long, wide):
    """Centres of the horizontal faces of long x wide metres."""
    quads = faces.reshape(-1, 6)[:, [0, 1, 2, 5]] if len(faces) % 2 == 0 else faces[:0]
    corners = vertices[quads]
    a = np.linalg.norm(corners[:, 1] - corners[:, 0], axis=1)
    b = np.linalg.norm(corners[:, 2] - corners[:, 1], axis=1)
    kept = (
        (np.ptp(corners[..., 2], axis=1) < 0.004)
        & (np.abs(np.maximum(a, b) - long) < 0.03)
        & (np.abs(np.minimum(a, b) - wide) < 0.03)
    )
    return corners[kept].mean(1)


def lamps_of_tile(file, route):
    column, row = map(int, file.stem.split("_"))
    dx, dy = (column - route.tile_origin[0]) * route.tile, (row - route.tile_origin[1]) * route.tile
    mesh = np.load(file)
    lamps = []
    for name, size, kind in KINDS:
        if f"{name}|v" in mesh:
            centres = lit_faces(mesh[f"{name}|v"].astype(float), mesh[f"{name}|f"].reshape(-1, 3), *size)
            lamps += [(x + dx, z, -y - dy, kind) for x, y, z in centres]
    return lamps


def without_doubles(lamps):
    """The top and the bottom of the same lamp head count for one."""
    kept = np.ones(len(lamps), bool)
    for i, j in cKDTree(lamps[:, :3]).query_pairs(1.0):
        kept[max(i, j)] = False
    return lamps[kept]


def main():
    route = RouteFile()
    files = sorted(MESHES.glob("[0-9]*_[0-9]*.npz"))
    lamps = without_doubles(np.array([lamp for f in files for lamp in lamps_of_tile(f, route)], "<f4"))
    (ASSETS / "street_lamps.bin").write_bytes(lamps.tobytes())
    distance, nearest = cKDTree(route.points[:, [0, 2]]).query(lamps[:, [0, 2]])
    height = lamps[:, 1] - route.points[nearest, 1]
    print(
        f"{len(lamps)} lamps, of which {(lamps[:, 3] == STREET_LAMP).sum()} in the villages and "
        f"{(lamps[:, 3] == CANOPY_LAMP).sum()} under the canopies; "
        f"distance to the axis {np.percentile(distance, [0, 50, 100]).round(1)} m; "
        f"height {np.percentile(height, [0, 50, 100]).round(1)} m"
    )
