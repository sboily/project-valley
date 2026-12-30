"""The network of the walkways: lines that meet at nodes, drawn from the middle lines of the pavements."""

from dataclasses import dataclass, field

import numpy as np
from scipy.ndimage import gaussian_filter1d

from workshop.shapes.polylines import distances_along, resample
from workshop.walkways.ground import CELL

PACE = 2.0  # between two points of a line (m)
SMOOTHING = 1.2  # m
SPUR = 2.5  # shorter than this, a dead end is only a corner of the pavement (m)
AROUND = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
ALONG_PAVEMENT, ACROSS_STREET, ZEBRA = range(3)


@dataclass
class Walkway:
    start: int  # node
    end: int
    points: np.ndarray  # (n, 3): x, y and room on each side (m)
    kind: int = ALONG_PAVEMENT

    @property
    def length(self):
        return distances_along(self.points)[-1]


@dataclass
class Network:
    ways: list = field(default_factory=list)
    count: int = 0  # of nodes

    def new_node(self):
        self.count += 1
        return self.count - 1

    def degrees(self):
        ends = [node for way in self.ways for node in (way.start, way.end)]
        return np.bincount(np.array(ends, int), minlength=self.count)


def draw(cells, room):
    """cells: (n, 2), those of the middle lines, each once; room: around each of them (m)."""
    rank = {tuple(cell): i for i, cell in enumerate(cells.tolist())}
    near = [[k for dx, dy in AROUND if (k := rank.get((x + dx, y + dy))) is not None] for x, y in cells.tolist()]
    _cut_corners(cells, near)
    network, node_of = Network(), {}
    for i, others in enumerate(near):  # cells where lines meet, or end; those that touch make one node
        if len(others) != 2 and i not in node_of:
            node, waiting = network.new_node(), [i]
            while waiting:
                k = waiting.pop()
                if k not in node_of:
                    node_of[k] = node
                    waiting += [j for j in near[k] if len(near[j]) > 2 and len(near[k]) > 2]
    places = (cells + 0.5) * CELL
    done = set()
    for i, node in node_of.items():
        for j in near[i]:
            chain = _follow(i, j, near, node_of)
            end = node_of[chain[-1]]
            both_ends = tuple(sorted([(chain[0], chain[1]), (chain[-1], chain[-2])]))
            if end == node and len(chain) < 4 or both_ends in done:
                continue
            done.add(both_ends)
            network.ways.append(Walkway(node, end, np.c_[places[chain], room[chain]]))
    return network


def _cut_corners(cells, near):
    """Where three cells touch each other in a corner, the diagonal is one contact too many."""
    for i, others in enumerate(near):
        for k in list(others):
            step = cells[k] - cells[i]
            if step.all() and any(m in near[k] and not (cells[m] - cells[i]).all() for m in others if m != k):
                near[i].remove(k)
                near[k].remove(i)


def _follow(first, second, near, node_of):
    chain = [first, second]
    while chain[-1] not in node_of:
        chain.append(next(k for k in near[chain[-1]] if k != chain[-2]))
    return chain


def tidy(network):
    """Without the spurs, and with one single line between two places where there is a choice."""
    for _ in range(3):
        degrees = network.degrees()
        network.ways = [
            way
            for way in network.ways
            if way.kind != ALONG_PAVEMENT
            or min(degrees[way.start], degrees[way.end]) > 1
            or max(degrees[way.start], degrees[way.end]) == 1
            or way.length > SPUR + 1.2 * max(way.points[0, 2], way.points[-1, 2])
        ]
        _join(network)


def _join(network):
    """Puts end to end the lines between which there is no choice."""
    degrees = network.degrees()
    at = {}
    for way in network.ways:
        if way.kind == ALONG_PAVEMENT:
            at.setdefault(way.start, []).append(way)
            at.setdefault(way.end, []).append(way)
    gone = set()
    for node in np.flatnonzero(degrees == 2):
        ways = at.get(node, [])
        if len(ways) != 2 or ways[0] is ways[1]:
            continue
        first, second = ways
        before = first.points if first.end == node else first.points[::-1]
        after = second.points if second.start == node else second.points[::-1]
        start = first.start if first.end == node else first.end
        end = second.end if second.start == node else second.start
        first.start, first.end, first.points = start, end, np.vstack([before, after[1:]])
        gone.add(id(second))
        if end in at:
            at[end] = [first if way is second else way for way in at[end]]
    network.ways = [way for way in network.ways if id(way) not in gone]


def smooth(network):
    """Meets the nodes at one point, rounds the lines and spaces their points out."""
    places = np.zeros((network.count, 2))
    count = np.zeros(network.count)
    for way in network.ways:
        for node, end in ((way.start, 0), (way.end, -1)):
            places[node] += way.points[end, :2]
            count[node] += 1
    places /= np.maximum(count, 1)[:, None]
    for way in network.ways:
        points = np.vstack([[*places[way.start], way.points[0, 2]], way.points, [*places[way.end], way.points[-1, 2]]])
        points = resample(points, CELL)
        blurred = gaussian_filter1d(points, SMOOTHING / CELL, axis=0, mode="nearest")
        # the ends stay where they are
        far = np.minimum(np.arange(len(points)), np.arange(len(points))[::-1]) * CELL / (2 * SMOOTHING)
        points += (blurred - points) * np.clip(far, 0, 1)[:, None]
        way.points = resample(points, PACE)
