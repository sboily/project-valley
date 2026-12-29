"""Paint in the middle of a road with a turning lane: its edges, its arrows, the hatching before and after it."""

import numpy as np

from workshop.shapes.polylines import runs
from workshop.signs.markings import DASHED_EDGE, LineStyle
from workshop.signs.site import INWARD, OUTWARD

LANE_EDGE = LineStyle(0.08, 3.0, 6.5)
SOLID = LineStyle(0.08)
BAR = LineStyle(0.25)
BETWEEN_BARS = 3.7  # m
BAR_END = 0.17  # from the middle of the line that it joins: its corners do not stick out (m)
NARROWEST = 0.6  # half width of the median from which it is hatched (m)
TIP = 5  # length of the tip of the hatching, in points of the route
# Arrow of those who turn left: corners (forwards, to the left) of its shaft, of its bend and of its head (m)
ARROW = (
    ((-2.6, -0.42), (0.95, -0.42), (0.95, -0.27), (-2.6, -0.27)),
    ((0.65, -0.27), (0.95, -0.27), (0.95, 0.2), (0.65, 0.2)),
    ((0.25, 0.2), (1.35, 0.2), (0.8, 0.95)),
)


def paint_turning_lanes(paint, traits, crossings):
    """crossings: [MappedSign], where the hatching stops."""
    route = traits.route
    distance, ranks = route.axis_tree.query(np.array([crossing.place for crossing in crossings]).reshape(-1, 2))
    crossed = ranks[distance < route.half_width[ranks]]
    for median in route.medians:
        _TurningLane(paint, traits, median, crossed).paint_all()


class _TurningLane:
    def __init__(self, paint, traits, median, crossed):
        """crossed: ranks of the route where people walk across it."""
        self.paint, self.traits, self.median, self.crossed = paint, traits, median, crossed
        self.route = traits.route
        self.ranks = np.arange(median.first, median.last + 1)

    def paint_all(self):
        start, end = self.median.turning
        half = self.route.half_median
        for side in (OUTWARD, INWARD):
            edge = self.route.full_width / 2 + 0.06
            free = ~self.traits.street_beside[side]
            self._line(side * edge, self.ranks[free[self.ranks]], DASHED_EDGE)
            self._line(side * half, np.arange(start, end + 1), LANE_EDGE)
        a, b = self.median.changeover
        self._line(np.interp(np.arange(len(half)), (a, b), (-half[a], half[b])), np.arange(a, b + 1), SOLID)
        # the tip of the hatching is on the side of those who drive past the lane
        self._hatch(self.ranks[self.ranks <= start], start, INWARD)
        self._hatch(self.ranks[self.ranks >= end], end, OUTWARD)
        for heading, arrows in ((OUTWARD, self.median.arrows_out), (INWARD, self.median.arrows_back)):
            for rank in arrows:
                self._arrow(rank, heading)

    def _place(self, rank, offset):
        """Points at a rank of the route, whole or not, `offset` metres to the left of the axis; then the altitude."""
        known = np.arange(len(self.route.axis))
        columns = (*self.route.axis.T, *self.route.left.T, self.route.altitude)
        x, y, left_x, left_y, altitude = (np.interp(rank, known, column) for column in columns)
        return np.stack([x + left_x * offset, y + left_y * offset], -1), altitude

    def _line(self, offset, ranks, style):
        """offset: one value per point of the route."""
        mask = np.zeros(len(self.route.axis), bool)
        mask[ranks] = True
        for i, j in runs(mask):
            if j - i > 1:
                self.paint.line(*self._place(np.arange(i, j), offset[i:j]), style, i * self.route.step)

    def _hatch(self, ranks, tip, side):
        """Two solid lines that meet at the tip, on one side of the median, and slanted bars between them."""
        half = self.route.half_median
        every_rank = np.arange(len(half))
        opened = np.clip(np.abs(every_rank - tip) / TIP, 0, 1)
        edges = {side: side * half, -side: side * half * (1 - 2 * opened)}
        for offset in edges.values():
            self._line(offset, np.setdiff1d(ranks, self.crossed), SOLID)
        step = self.route.step
        for middle in np.arange(ranks[0] * step, ranks[-1] * step, BETWEEN_BARS) / step:
            width = np.interp(middle, every_rank, half)
            if width < NARROWEST or np.interp(middle, every_rank, opened) < 0.35:
                continue
            if (np.abs(self.crossed - middle) < 1.3).any():
                continue
            low, high = sorted(np.interp(middle, every_rank, edges[s]) for s in (INWARD, OUTWARD))
            offsets = np.linspace(low + BAR_END, high - BAR_END, 3)
            slanted = middle - (offsets - offsets.mean()) / step
            self.paint.line(*self._place(slanted, offsets), BAR)

    def _arrow(self, rank, heading):
        """Seen the right way up by those who drive in this direction."""
        route = self.route
        for shape in ARROW:
            forwards, left = np.array(shape).T * heading
            places, altitude = self._place(rank + forwards / route.step, left)
            self.paint.shape(places, altitude)
