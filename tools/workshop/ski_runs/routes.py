"""The routes of the skiers: the pieces of runs put end to end, from the top of a mountain to its bottom.

Together they go down every piece; at a fork, a route takes the piece that no other has taken yet.
"""

from collections import Counter, defaultdict
from dataclasses import dataclass, replace

import numpy as np

from workshop.shapes.polylines import distances_along
from workshop.ski_lifts import ground

LONGEST = 5000  # m
SHORTEST = 150  # m
SHARED = 900  # how far a route goes on where another one already goes (m)
CLIMB = 2.0  # a run whose drawing starts this much lower than it ends was drawn backwards (m)


@dataclass
class Piece:
    """Between two places where runs meet."""

    kind: str
    level: int
    groomed: bool
    places: np.ndarray
    start: int
    end: int
    again: bool = False  # another route already goes there

    def heading(self, last):
        """Where it goes, at its first or at its last point."""
        a, b = self.places[-2:] if last else self.places[:2]
        return (b - a) / max(np.hypot(*(b - a)), 1e-9)


def chain(ways):
    """Lists of pieces that follow one another."""
    pieces = _pieces(ways)
    leaving = defaultdict(list)
    for piece in pieces:
        leaving[piece.start].append(piece)
    altitude = np.nan_to_num(ground.altitude(np.array([piece.places[0] for piece in pieces])))
    arrivals = Counter(piece.end for piece in pieces)
    # first those that no other leads to, from the highest one down
    order = sorted(range(len(pieces)), key=lambda k: (arrivals[pieces[k].start] > 0, -altitude[k]))
    taken, routes = set(), []
    for k in order:
        if id(pieces[k]) not in taken:
            routes.append(_follow(pieces[k], leaving, taken))
    return [route for route in routes if _length(route) > SHORTEST]


def _pieces(ways):
    ways = [_downwards(way) for way in ways]
    met = Counter(node for way in ways for node in way.nodes)
    pieces = []
    for way in ways:
        ends = {0, len(way.nodes) - 1}
        cuts = [k for k, node in enumerate(way.nodes) if k in ends or met[node] > 1]
        for first, last in zip(cuts[:-1], cuts[1:], strict=True):
            piece = way.places[first : last + 1]
            pieces.append(Piece(way.kind, way.level, way.groomed, piece, way.nodes[first], way.nodes[last]))
    return pieces


def _downwards(way):
    start, end = ground.altitude(way.places[[0, -1]])
    if not way.one_way and end > start + CLIMB:  # never true outside the survey
        way.places, way.nodes = way.places[::-1], way.nodes[::-1]
    return way


def _follow(piece, leaving, taken):
    route, here, shared = [piece], {id(piece)}, 0
    taken.add(id(piece))
    while _length(route) < LONGEST and shared < SHARED:
        choices = [p for p in leaving[route[-1].end] if id(p) not in here and p.kind == piece.kind]
        if not choices:
            break
        ahead = route[-1].heading(last=True)
        following = max(choices, key=lambda p: (id(p) not in taken, p.heading(last=False) @ ahead))
        again = id(following) in taken
        shared = shared + _length([following]) if again else 0
        route.append(replace(following, again=again))
        here.add(id(following))
        taken.add(id(following))
    return route


def _length(route):
    return sum(distances_along(piece.places)[-1] for piece in route)
