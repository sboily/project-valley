"""Paint in the middle of a road, between its two directions: hatching, lanes for turning left, edges of the islands."""

import numpy as np
import shapely

from workshop.road.aerial_photo import ARROWS_BACK, ARROWS_OUT, DASHED, HATCHED, SOLID, SPARSELY_HATCHED
from workshop.road.medians import lay_on_route, outlines_of_islands, trace
from workshop.shapes.polylines import runs
from workshop.signs.markings import DASHED_EDGE, LineStyle
from workshop.signs.site import INWARD, OUTWARD

LANE_EDGE = LineStyle(0.08, 3.0, 6.5)
SOLID_LINE = LineStyle(0.08)
BAR = LineStyle(0.25)
BETWEEN_BARS = 3.7  # m
SPARSE = 9  # three bars out of so many, where the hatching is sparse
BAR_END = 0.17  # from the middle of the line that it joins: its corners do not stick out (m)
SHORTEST_BAR = 0.8  # across the road (m)
AT_CROSSING = 4.0  # from the middle of a zebra crossing to the paint before and after it (m)
FROM_NOSE = 1.2  # from the end of an island to its sign (m)
SAME_ISLAND = 3.0  # between the ends of two parts of an island (m)
# Arrow of those who turn left: corners (forwards, to the left) of its shaft, of its bend and of its head (m)
ARROW = (
    ((-2.6, -0.42), (0.95, -0.42), (0.95, -0.27), (-2.6, -0.27)),
    ((0.65, -0.27), (0.95, -0.27), (0.95, 0.2), (0.65, 0.2)),
    ((0.25, 0.2), (1.35, 0.2), (0.8, 0.95)),
)


def paint_medians(paint, traits, crossings):
    """crossings: [MappedSign], where the paint stops."""
    route = traits.route
    distance, ranks = route.axis_tree.query(np.array([crossing.place for crossing in crossings]).reshape(-1, 2))
    crossed = ranks[distance < route.half_width[ranks]]
    for median in route.medians:
        _MedianPaint(paint, traits, median, crossed).paint_all()


class _MedianPaint:
    """Works on a flat plan: metres along the route, metres to the left of its axis."""

    def __init__(self, paint, traits, median, crossed):
        """crossed: ranks of the route where people walk across it."""
        self.paint, self.traits, self.median = paint, traits, median
        self.route, self.step = traits.route, traits.route.step
        self.crossed = shapely.union_all(
            [shapely.box(rank * self.step - AT_CROSSING, -99, rank * self.step + AT_CROSSING, 99) for rank in crossed]
        )

    def paint_all(self):
        self._edges_of_road()
        for kind, *corners in self.median.drawing:
            if kind in (ARROWS_OUT, ARROWS_BACK):
                for corner in corners:
                    self._arrow(corner, OUTWARD if kind == ARROWS_OUT else INWARD)
            elif kind in (HATCHED, SPARSELY_HATCHED):
                self._hatch(corners, kind == SPARSELY_HATCHED)
            elif kind in (SOLID, DASHED):
                self._line(corners, SOLID_LINE if kind == SOLID else LANE_EDGE)
        for corners in outlines_of_islands(self.median):
            self._line([*corners, corners[0]], SOLID_LINE)

    def _edges_of_road(self):
        ranks = np.arange(self.median.first, self.median.last + 1)
        for side in (OUTWARD, INWARD):
            free = ~self.traits.street_beside[side][ranks]
            for i, j in runs(free):
                if j - i > 1:
                    here = ranks[i:j]
                    self._draw(here, side * (self.route.full_width[here] / 2 + 0.06), DASHED_EDGE)

    def _flat(self, corners, closed):
        ranks, offsets = trace(self.route, self.median, corners, closed)
        return np.c_[ranks * self.step, offsets]

    def _draw(self, ranks, offsets, style):
        self.paint.line(*lay_on_route(self.route, ranks, offsets), style, ranks[0] * self.step)

    def _line(self, corners, style):
        """Each side on its own, for its corners to stay sharp."""
        for a, b in zip(corners[:-1], corners[1:], strict=True):
            whole = shapely.LineString(self._flat((a, b), False))
            for piece in _parts(whole.difference(self.crossed)):
                line = shapely.get_coordinates(piece)
                self._draw(line[:, 0] / self.step, line[:, 1], style)

    def _hatch(self, corners, sparsely):
        """Solid lines around, except across the road at its ends, and slanted bars inside."""
        ends = [*corners, corners[0]]
        for a, b in zip(ends[:-1], ends[1:], strict=True):
            if abs(a[0] - b[0]) > 0.5:
                self._line((a, b), SOLID_LINE)
        inside = shapely.Polygon(self._flat(corners, True)).buffer(0).buffer(-BAR_END).difference(self.crossed)
        start, _, end, _ = shapely.bounds(inside)
        if not start < end:
            return
        for rank, middle in enumerate(np.arange(start, end, BETWEEN_BARS)):
            if sparsely and rank % SPARSE > 2:
                continue
            across = np.array([-5.0, 5.0])
            for bar in _parts(shapely.LineString(np.c_[middle - across, across]).intersection(inside)):
                line = np.linspace(*shapely.get_coordinates(bar)[[0, -1]], 3)
                if np.ptp(line[:, 1]) > SHORTEST_BAR:
                    self.paint.line(*lay_on_route(self.route, line[:, 0] / self.step, line[:, 1]), BAR)

    def _arrow(self, corner, heading):
        """Seen the right way up by those who drive in this direction."""
        rank = self.median.first + corner[0] / self.step
        offset = corner[1] * np.interp(rank, np.arange(len(self.route.axis)), self.route.half_median)
        for shape in ARROW:
            forwards, left = np.array(shape).T * heading
            self.paint.shape(*lay_on_route(self.route, rank + forwards / self.step, offset + left))


def _parts(lines):
    return [part for part in getattr(lines, "geoms", [lines]) if part.geom_type == "LineString" and part.length > 0.05]


def sign_islands(posts, route):
    """At both ends of each island, for those who drive towards it: pass on the right."""
    ends = [
        (*end, heading) for island in route.islands for end, heading in zip(island.ends, (OUTWARD, INWARD), strict=True)
    ]
    for rank, offset, heading in ends:
        if any(abs(rank - other) * route.step < SAME_ISLAND and heading != facing for other, _, facing in ends):
            continue
        place, altitude = lay_on_route(route, np.array([rank + heading * FROM_NOSE / route.step]), np.array([offset]))
        facing = -route.tangent[round(rank)] * heading
        posts.stand("island", place[0], float(altitude[0]) + 0.12, facing, 0.55)
