"""Winter trees drawn branch by branch: larches without needles, broadleaves and bushes without leaves.

A ridge of snow is laid on the branches that are flat enough; in the image it has the colour of the bark, and a mask
tells the game where to whiten it (tree.gdshader). The thinnest twigs are as thick as a pixel of the image: any thinner,
they would disappear.

Sizes in metres; pixel: size of a pixel of the image. Only needs NumPy: used by workshop/blender/renders.py.
"""

import numpy as np

from workshop.vegetation.space_colonisation import Colony, branch_radii, raise_stems, sow_crown
from workshop.vegetation.twigs import SPRIG, TRUNK, TWIG, UP, Habit, Pieces, grow, turned, unit

BRANCHES = 135  # of a larch
STUBS = 22  # dead branches at the foot of a larch
TUFTED = 14  # a branch of a broadleaf that carries fewer tips than this is covered with small twigs


def larch(seed, height, radius, pixel):
    """Straight trunk, tiers of slightly drooping branches that rise at the tip, long hanging twigs."""
    draws, thinnest = np.random.default_rng(seed), pixel * 0.46
    up = np.linspace(0, height, 60)
    x = np.cumsum(draws.normal(0, 0.010, 60)) + 0.10 * np.sin(up / height * 5 + seed)
    axis = np.c_[x, np.cumsum(draws.normal(0, 0.010, 60)), up]

    def on_trunk(altitudes):
        return np.stack([np.interp(altitudes, up, axis[:, k]) for k in range(3)], -1)

    foot = 0.004 * height * np.exp(-up / (0.02 * height))
    radii = np.maximum(0.0135 * height * (1 - up / height) ** 0.85 + foot, thinnest)
    pieces = [Pieces(axis[:-1], axis[1:], radii[:-1], radii[1:], TRUNK)]
    branches, lengths = _tiers(draws, height, radius, on_trunk, thinnest)
    pieces.append(branches.pieces(TWIG))
    for per_branch, spread, share in ((9, 0.95, 0.34), (7, 1.2, 0.20)):
        start, direction, along = _along_branches(draws, branches, per_branch)
        length = share * lengths[None] * (0.35 + 1.0 * np.sin(np.clip(along, 0, 1) * 3.0))
        length = np.minimum(length, 0.062 * height) * draws.uniform(0.5, 1.15, along.shape)
        pieces += _hanging_twigs(draws, start, direction, spread, length.ravel() + 0.012 * height, thinnest)
    start = on_trunk(height * draws.uniform(0.04, 0.2, STUBS))
    angle = draws.uniform(0, 6.28, STUBS)
    direction = np.c_[np.cos(angle), np.sin(angle), draws.normal(-0.15, 0.15, STUBS)]
    length = draws.uniform(0.01, 0.055, STUBS) * height
    stubs = grow(draws, start, direction, length, Habit(3, -0.1, 0.12), np.full(STUBS, thinnest), thinnest * 0.8)
    return [*pieces, stubs.pieces(TWIG)]


def _tiers(draws, height, radius, on_trunk, thinnest):
    """Branches of a larch, shorter at the top and at the foot, and their lengths."""
    up = np.sort(draws.uniform(0, 1, BRANCHES)) ** 0.92  # 0: lowest branch, 1: top
    angle = np.arange(BRANCHES) * 2.4 + draws.normal(0, 0.5, BRANCHES)
    outline = np.clip((1 - up) * 1.28, 0.05, 1) ** 0.72 * np.clip(0.55 + up * 3.2, 0, 1)
    length = radius * outline * draws.uniform(0.62, 1.04, BRANCHES)
    length[draws.random(BRANCHES) < 0.10] *= 0.45
    rise = np.radians(-14 + 52 * up**1.6 + draws.normal(0, 7, BRANCHES))
    direction = np.c_[np.cos(angle) * np.cos(rise), np.sin(angle) * np.cos(rise), np.sin(rise)]
    start, thickness = on_trunk(height * (0.17 + 0.81 * up)), np.maximum(0.0105 * length + 0.006, thinnest)
    return grow(draws, start, direction, length, Habit(9, 0.42, 0.055), thickness, thinnest), length


def _along_branches(draws, branches, per_branch):
    """Places at random along the branches, their directions, and the share of the branch already covered."""
    pieces, n = len(branches.points) - 1, branches.points.shape[1]
    along = draws.uniform(0.10, 0.99, (per_branch, n))
    piece = np.minimum((along * pieces).astype(int), pieces - 1)
    share = (along * pieces - piece)[..., None]
    shoot = np.arange(n)
    places = branches.points[piece, shoot] * (1 - share) + branches.points[piece + 1, shoot] * share
    return places.reshape(-1, 3), branches.directions[piece + 1, shoot].reshape(-1, 3), along


def _hanging_twigs(draws, start, direction, spread, length, thinnest):
    """Twigs on each side of a branch and hanging, each with two sprigs."""
    n = len(length)
    direction = unit(turned(draws, direction, np.full(n, spread)) * [1, 1, 0.35] - UP * 0.25)
    twigs = grow(draws, start, direction, length, Habit(4, -0.62, 0.10), np.full(n, thinnest), thinnest * 0.8)
    start, direction = twigs.at(draws.integers(1, 5, (2, n)))
    length = np.tile(length, 2) * draws.uniform(0.22, 0.5, 2 * n)
    direction = turned(draws, direction, np.full(2 * n, 0.75))
    thickness = np.full(2 * n, thinnest * 0.85)
    sprigs = grow(draws, start, direction, length, Habit(2, -0.35, 0.1), thickness, thinnest * 0.7)
    return [twigs.pieces(TWIG), sprigs.pieces(SPRIG)]


def broadleaf(seed, height, radius, pixel, trunk=0.24, stems=1, points=2300):
    """trunk: share of the height without branches; points: number of those sown in the crown."""
    draws, thinnest = np.random.default_rng(seed), pixel * 0.44
    step = max(radius, height / 2) / 27
    crown = sow_crown(draws, points, height, radius, trunk)
    skeleton = Colony(crown, raise_stems(draws, stems, trunk * height, radius, step)).grow(draws, step)
    carried, tips = skeleton.tips_carried()
    radii = branch_radii(carried, tips, thinnest, (0.021 if stems == 1 else 0.016) * height)
    child = np.flatnonzero(skeleton.parents >= 0)
    parent = skeleton.parents[child]

    def flared(ranks):
        """Radii, larger at the foot of a trunk."""
        if stems > 1:
            return radii[ranks]
        return radii[ranks] * (1 + 0.7 * np.exp(-skeleton.points[ranks, 2] / (0.03 * height)))

    color = np.where(radii[child] > 2.6 * thinnest, TRUNK, TWIG)
    wood = Pieces(skeleton.points[parent], skeleton.points[child], flared(parent), flared(child), color)
    thin = child[carried[child] < TUFTED]
    return [wood, *_veil(draws, skeleton, thin, step, thinnest)]


def _veil(draws, skeleton, thin, step, thinnest):
    """Small twigs at the tip and along the thin branches: this veil makes the outline of a tree in winter."""
    heading = unit(skeleton.points[thin] - skeleton.points[skeleton.parents[thin]])
    chosen = draws.random((2, len(thin))) < 0.60
    k = np.broadcast_to(np.arange(len(thin)), chosen.shape)[chosen]
    n = len(k)
    start = skeleton.points[thin[k]] - heading[k] * (draws.random(n) * step)[:, None]
    length = draws.uniform(1.1, 3.0, n) * step
    direction = turned(draws, heading[k], draws.uniform(0.35, 0.95, n))
    twigs = grow(draws, start, direction, length, Habit(3, 0.30, 0.13), np.full(n, thinnest), thinnest * 0.85)
    start, direction = twigs.at(draws.integers(1, 4, (2, n)))
    direction = turned(draws, direction, draws.uniform(0.4, 0.8, 2 * n))
    length = np.tile(length, 2) * draws.uniform(0.3, 0.6, 2 * n)
    thickness = np.full(2 * n, thinnest * 0.85)
    sprigs = grow(draws, start, direction, length, Habit(2, 0.25, 0.12), thickness, thinnest * 0.7)
    return [twigs.pieces(TWIG), sprigs.pieces(SPRIG)]


class _Tubes:
    """Four-sided faces of tubes added one group after the other."""

    def __init__(self):
        self.vertices, self.faces, self.colors, self.snow, self.count = [], [], [], [], 0

    def add(self, pieces, sides, snow):
        start, end, start_radius, end_radius, color = pieces
        n = len(start)
        along = unit(end - start)
        across = unit(np.cross(along, np.where(np.abs(along[:, 2:]) < 0.9, UP, np.array([1.0, 0, 0]))))
        other = np.cross(along, across)
        angle = np.arange(sides) * 6.283185 / sides
        around = across[:, None] * np.cos(angle)[None, :, None] + other[:, None] * np.sin(angle)[None, :, None]
        rings = [
            start[:, None] + around * start_radius[:, None, None],
            end[:, None] + around * end_radius[:, None, None],
        ]
        self.vertices.append(np.concatenate(rings, 1).reshape(-1, 3))
        i = np.arange(sides)
        j = (i + 1) % sides
        faces = np.stack([i, j, sides + j, sides + i], 1)
        self.faces.append((faces[None] + (np.arange(n) * 2 * sides)[:, None, None]).reshape(-1, 4) + self.count)
        self.colors.append(np.repeat(color, 2 * sides))
        self.snow.append(np.full(n * sides, snow))
        self.count += n * 2 * sides


def tubes(groups, snow=1.0):
    """Mesh of a tree given as groups of Pieces; snow: thickness of its ridges, 0 for none.

    Returns the vertices, the faces, the colour of the vertices (see twigs.py) and 1 for the faces of the ridges of
    snow.
    """
    mesh = _Tubes()
    for pieces in groups:
        n = len(pieces.start)
        pieces = pieces._replace(color=np.broadcast_to(np.asarray(pieces.color, float), n))
        thick = pieces.start_radius > pieces.start_radius.min() * 3
        for chosen, sides in ((thick, 9), (~thick, 4)):
            if chosen.any():
                mesh.add(Pieces(*(values[chosen] for values in pieces)), sides, 0)
        if snow > 0:
            ridges = _snow_ridges(pieces, snow)
            if len(ridges.start):
                mesh.add(ridges, 4, 1)
    return tuple(np.concatenate(parts) for parts in (mesh.vertices, mesh.faces, mesh.colors, mesh.snow))


def _snow_ridges(pieces, snow):
    """On the branches that are flat enough, except at the foot of the tree."""
    slope = np.abs(unit(pieces.end - pieces.start)[:, 2])
    altitude = pieces.start[:, 2]
    laid = (slope < 0.80) & (altitude > 0.05 * max(altitude.max(), 1e-6))
    depth = np.minimum(pieces.start_radius, pieces.start_radius.min() * 3) * snow * (1 - slope) ** 0.5
    start, end, start_radius, end_radius, color = (values[laid] for values in pieces)
    depth = depth[laid]
    above = UP * (start_radius * 0.72 + depth * 0.35)[:, None]
    radii = (np.maximum(radius * 0.55, depth * 0.75) for radius in (start_radius, end_radius))
    return Pieces(start + above, end + above, *radii, color)
