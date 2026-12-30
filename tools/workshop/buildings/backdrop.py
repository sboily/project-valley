"""Buildings of BD TOPO (data/massif/buildings.npz), for the places OpenStreetMap was not asked about."""

from pathlib import Path

import numpy as np
import shapely

from workshop.frame import TILE
from workshop.paths import DATA
from workshop.shapes.polygons import counterclockwise, largest

MEASURED = Path(__file__).with_name("heights.txt")


class Backdrop:
    """All the buildings, one rank each.

    outlines: shapes as surveyed; heights: 0 when unknown (m); in_tile: {tile: ranks of those whose centre is in it}
    """

    def __init__(self):
        self.outlines, self.heights = np.zeros(0, object), np.zeros(0)
        file = DATA / "massif" / "buildings.npz"
        if file.exists():
            with np.load(file) as content:
                raw, ends = content["wkb"].tobytes(), np.r_[0, np.cumsum(content["sizes"])]
                self.heights = _corrected(content["heights"], content["keys"])
            self.outlines = shapely.from_wkb([raw[a:b] for a, b in zip(ends[:-1], ends[1:], strict=True)])
        self.tree = shapely.STRtree(self.outlines)
        found = len(self.outlines) > 0
        self.centres = shapely.get_coordinates(shapely.centroid(self.outlines)) if found else np.zeros((0, 2))
        self.in_tile = {}
        for n, tile in enumerate(map(tuple, (self.centres // TILE).astype(int).tolist())):
            self.in_tile.setdefault(tile, []).append(n)

    def simple_outline(self, n):
        """Simplified outline, or None: sheds and what is not a plain building are left out."""
        shape = self.outlines[n]
        if shape.geom_type != "Polygon":
            shape = largest(part for part in getattr(shape, "geoms", []) if part.geom_type == "Polygon")
        if shape is None:
            return None
        shape = shapely.Polygon(shape.exterior).simplify(0.6)
        if shape.geom_type != "Polygon" or not shape.is_valid or not 30 < shape.area < 60000:
            return None
        return counterclockwise(shape)


def _corrected(heights, keys):
    """The same heights, but for those of heights.txt."""
    lines = (line.split("#")[0].strip() for line in MEASURED.read_text().splitlines())
    measured = dict(line.split(" | ") for line in lines if line)
    heights = heights.copy()
    for n in np.flatnonzero(np.isin(keys, list(measured))):
        heights[n] = float(measured[str(keys[n])])
    return heights
