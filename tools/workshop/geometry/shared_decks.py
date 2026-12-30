"""The two carriageways of a road on the same bridge: asphalt over the gap between them."""

import numpy as np
import shapely

from workshop.frame import tile_of
from workshop.shapes.polygons import polygons_of, triangulate
from workshop.shapes.polylines import distances_along

BELOW_ROAD = 0.012  # m
OVERLAP = 0.1  # with the carriageways (m)
SMALLEST = 0.3  # m2
NO_MARKING = 50.0  # place across the image of the road


class SharedDecks:
    def __init__(self, route, paving):
        self.route = route
        self.footprint = shapely.union_all([bridge.whole for bridge in paving.shared_bridges])
        shapely.prepare(self.footprint)
        gaps = [self._to_be_laid(bridge, [island for island, _ in paving.islands]) for bridge in paving.shared_bridges]
        self.gaps = [gap for gap in polygons_of(shapely.union_all(gaps)) if gap.area > SMALLEST]

    @staticmethod
    def _to_be_laid(bridge, islands):
        """The whole gap: on the ground too, where it hides the seam with the paving. The streets and the islands that
        pass under the bridge do not count.
        """
        on_ground = [island for island in islands if island.intersects(bridge.gap_on_ground)]
        return bridge.gap.buffer(OVERLAP).intersection(bridge.whole).difference(shapely.union_all(on_ground))

    def lay(self, tiles):
        for gap in self.gaps:
            facets = tiles.get(tile_of(np.array(gap.centroid.coords[0])))
            if facets is None:
                continue
            places, faces = triangulate(gap)
            top = np.c_[places, self._altitude(places) - BELOW_ROAD]
            uv = np.c_[np.full(len(places), NO_MARKING), places[:, 1] - places[:, 1].min()]
            facets["streets"].triangles("roadway", top, faces, uv, (0.0, 0.0, 0.0))

    def _altitude(self, places):
        """That of the route, level from one side to the other."""
        route = self.route
        near = np.unique(route.next_to(route.axis_tree.query(places)[1][:, None], np.arange(-2, 3)))
        near = np.arange(near[0], near[-1] + 1)
        along = shapely.line_locate_point(shapely.LineString(route.axis[near]), shapely.points(places))
        return np.interp(along, distances_along(route.axis[near]), route.altitude[near])
