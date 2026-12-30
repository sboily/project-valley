"""Planes of a roof, found in the laser model by consensus: small samples vote for the plane that fits most cells."""

import numpy as np
from scipy.ndimage import binary_dilation, label

THICKNESS = 0.18  # of the roofs drawn there (m)
MOST_PLANES = 10
SAMPLES = 50  # cells tried for each plane
FLAT = 0.1  # slope under which a roof is drawn flat
STEEPEST = 2.5  # above this slope, it is a wall or a tree
SAME_WING = np.radians(7)
MOST_WINGS = 3
LEAST_OF_WING = 0.2  # part of the walls
ALL_AROUND = np.ones((3, 3))  # neighbours of a cell, diagonals included


def altitude(plane, x, y):
    """plane: (a, b, c), with altitude = a x + b y + c."""
    return plane[0] * x + plane[1] * y + plane[2]


def main_axis(footprint):
    """Direction of most of the walls, modulo a quarter turn."""
    d = np.diff(np.array(footprint.exterior.coords), axis=0)
    length = np.hypot(*d.T)
    a = np.arctan2(d[:, 1], d[:, 0]) * 4
    return np.arctan2((length**2 * np.sin(a)).sum(), (length**2 * np.cos(a)).sum()) / 4


def wall_axes(footprint):
    """Directions of the wings of a building, modulo a quarter turn, that of the longest walls first."""
    d = np.diff(np.array(footprint.exterior.coords), axis=0)
    length, angles = np.hypot(*d.T), np.arctan2(d[:, 1], d[:, 0]) % (np.pi / 2)
    left, axes = np.ones(len(d), bool), []
    while len(axes) < MOST_WINGS and (length * left).sum() > LEAST_OF_WING * length.sum():
        longest = angles[(length * left).argmax()]
        gap = (angles - longest + np.pi / 4) % (np.pi / 2) - np.pi / 4
        same = left & (np.abs(gap) < SAME_WING)
        axes.append(longest + np.average(gap[same], weights=length[same] ** 2))
        left &= np.abs(gap) >= SAME_WING
    return axes


class _Search:
    """Places are counted from the middle of the scan, for the accuracy of the fits."""

    def __init__(self, scan, inside, axes, rng, fewest):
        z = self.z = scan.surface
        self.origin = scan.x.mean(), scan.y.mean()
        self.x, self.y = scan.x - self.origin[0], scan.y - self.origin[1]
        self.axes, self.rng = axes, rng
        self.slope_x, self.slope_y = np.zeros_like(z), np.zeros_like(z)  # over 1 m: two cells
        self.slope_x[:, 1:-1] = z[:, 2:] - z[:, :-2]
        self.slope_y[1:-1] = z[:-2] - z[2:]
        bend = np.zeros_like(z)
        middle = z[1:-1, 1:-1]
        bend[1:-1, 1:-1] = np.abs(z[1:-1, 2:] + z[1:-1, :-2] - 2 * middle) + np.abs(
            z[2:, 1:-1] + z[:-2, 1:-1] - 2 * middle
        )
        self.smooth = inside & (bend < 0.12) & (np.hypot(self.slope_x, self.slope_y) < 2.2)
        self.left = inside.copy()  # cells without a plane yet
        self.fewest = fewest or max(12, 0.012 * inside.sum())

    def _close(self, plane, tolerance):
        """Cells left that lie on a plane."""
        a, b, c = plane
        return self.left & (np.abs(self.z - a * self.x - b * self.y - c) < tolerance)

    def largest_consensus(self):
        """Cells in one piece that agree with one of the samples, or None."""
        samples = np.argwhere(self.left & self.smooth)
        if len(samples) < 8:
            return None
        samples = samples[self.rng.permutation(len(samples))[:SAMPLES]]
        i, j = samples.T
        a, b = self.slope_x[i, j], self.slope_y[i, j]
        c = self.z[i, j] - a * self.x[i, j] - b * self.y[i, j]
        x, y, z = self.x[self.left], self.y[self.left], self.z[self.left]
        votes = (np.abs(z[None] - a[:, None] * x - b[:, None] * y - c[:, None]) < 0.13).sum(1)
        best, size = None, 0
        for k in np.argsort(-votes)[:5]:
            pieces, _ = label(self._close((a[k], b[k], c[k]), 0.15), ALL_AROUND)
            if piece := pieces[i[k], j[k]]:
                cells = pieces == piece
                if cells.sum() > size:
                    best, size = cells, cells.sum()
        return best if size >= self.fewest else None

    def refine(self, cells):
        """Least squares, three times, each on the cells that agree with the previous one."""
        for turn in range(3):
            matrix = np.c_[self.x[cells], self.y[cells], np.ones(cells.sum())]
            plane, *_ = np.linalg.lstsq(matrix, self.z[cells], rcond=None)
            if turn < 2:
                pieces, _ = label(self._close(plane, 0.16), ALL_AROUND)
                counts = np.bincount(pieces[cells], minlength=1)
                counts[0] = 0
                cells = pieces == counts.argmax() if counts.any() else cells
        return plane, cells

    def square_up(self, plane, cells):
        """Almost flat: flat; sloping almost along or across the walls: exactly so. Returns the slope as well."""
        slope = np.hypot(plane[0], plane[1])
        if slope < FLAT:
            return np.array([0, 0, np.median(self.z[cells])]), 0.0
        downhill = np.arctan2(plane[1], plane[0])
        askew = min(((downhill - axis + np.pi / 4) % (np.pi / 2) - np.pi / 4 for axis in self.axes), key=abs)
        if abs(askew) < np.radians(16):
            downhill -= askew
            u = self.x[cells] * np.cos(downhill) + self.y[cells] * np.sin(downhill)
            q = np.polyfit(u, self.z[cells], 1)
            plane = np.array([q[0] * np.cos(downhill), q[0] * np.sin(downhill), q[1]])
        return plane, slope

    def match_opposite_slopes(self, planes, masks):
        """Two opposite slopes that are the same to within 15 % get the same slope."""
        for a in range(len(planes)):
            for b in range(a + 1, len(planes)):
                one, other = planes[a], planes[b]
                p, q = np.hypot(*one[:2]), np.hypot(*other[:2])
                opposite = p > 0.1 and q > 0.1 and one[:2] @ other[:2] < -0.995 * p * q
                if opposite and abs(p - q) < 0.15 * max(p, q):
                    for k, slope in ((a, p), (b, q)):
                        planes[k] = self._with_slope(planes[k], masks[k], (p + q) / 2, slope)

    def _with_slope(self, plane, cells, wanted, slope):
        a, b = plane[:2] * wanted / slope
        return np.array([a, b, np.median(self.z[cells] - a * self.x[cells] - b * self.y[cells])])

    def in_lambert(self, plane):
        x0, y0 = self.origin
        return np.r_[plane[:2], plane[2] - plane[0] * x0 - plane[1] * y0]


def fit_planes(scan, inside, axes, rng, most=MOST_PLANES, fewest=None):
    """The planes (a, b, c) of a roof, and the cells of the scan that each one explains.

    inside: cells of the roof; axes: directions of the walls; most: number of planes; fewest: cells of a plane, None for
    the usual part of the roof.
    """
    search = _Search(scan, inside, axes, rng, fewest)
    planes, masks = [], []
    for _ in range(most):
        cells = search.largest_consensus()
        if cells is None:
            break
        plane, cells = search.refine(cells)
        plane, slope = search.square_up(plane, cells)
        if slope < STEEPEST:
            planes.append(plane)
            masks.append(cells)
        search.left &= ~binary_dilation(cells)
    search.match_opposite_slopes(planes, masks)
    return [search.in_lambert(plane) for plane in planes], masks
