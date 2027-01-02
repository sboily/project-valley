"""The route and the streets as paths of the road network.

The route is a path of the network of BD TOPO: junctions, slip roads and roundabouts therefore join it exactly.
"""

import copy
from collections import defaultdict

import numpy as np
import shapely
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

from workshop.download import briancon
from workshop.download.corridor import in_window
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.road.model import Roundabout, Street
from workshop.shapes.polylines import distances_along, resample, runs, smoothed, tangents, to_the_left

REACH = 330.0  # from the route (m): beyond that, the roads are only painted on the ground
STREET_STEP = 4.0  # spacing along the streets (m)
ROUNDABOUT_STEP = 2.0  # the same around the roundabouts (m)
JUNCTION = 20.0  # a branch only begins this far from the route: the junction is an ordinary one (m)
LINK = "Liaison"  # nature of the segments added between two neighbouring carriageways
CUT = 9  # degree of the nodes where a street is cut at the edge of the surroundings


# ---------------------------------------------------------------- the route
def _travel_costs(segments, itinerary):
    """Cost of each segment near the itinerary, in both directions: {(from node, to node): (cost, rank, direction)}."""
    tree, heading = cKDTree(itinerary), tangents(itinerary)
    costs = {}
    for rank, segment in enumerate(segments):
        points = resample(segment.points[:, :2], 5.0)
        distance, nearest = tree.query(points)
        if distance.mean() > 170:
            continue  # the Séchilienne bypass is 110 m from the computed itinerary
        cosine = (tangents(points) * heading[nearest]).sum(1).mean()
        base = distances_along(points)[-1] * (1 + (distance.mean() / 3) ** 2) + 0.01
        for direction, start, end in ((1, segment.start, segment.end), (-1, segment.end, segment.start)):
            if direction < 0 and segment.one_way:
                cost = base * 400
            else:
                cost = base * (1 if segment.roundabout or direction * cosine > 0 else 6)
            if (start, end) not in costs or costs[(start, end)][0] > cost:
                costs[(start, end)] = (cost, rank, direction)
    return costs


def _link(start, end, places):
    return Street(
        points=np.c_[places[[start, end]], [np.nan] * 2],
        start=start,
        end=end,
        full_width=4.0,
        one_way=True,
        importance=2,
        nature=LINK,
    )


def _add_links(costs, segments, places):
    """Junctions where the map does not link two neighbouring carriageways: new segments, that cost a lot."""
    nodes = np.unique(np.array(list(costs)).ravel())
    for i, j in cKDTree(places[nodes]).query_pairs(14.0):
        for start, end in ((nodes[i], nodes[j]), (nodes[j], nodes[i])):
            if (start, end) not in costs:
                segments.append(_link(start, end, places))
                length = float(np.hypot(*(places[start] - places[end])))
                costs[(start, end)] = ((length + 6) * 60, len(segments) - 1, 1)


def find_route(segments, places, itinerary):
    """Sequence of segments nearest to the computed itinerary (points every 10 m): [(rank, direction)].

    places: of the nodes. The missing links between neighbouring carriageways are added to the segments.
    """
    costs = _travel_costs(segments, itinerary)
    _add_links(costs, segments, places)
    start, end = np.array(list(costs)).T
    graph = csr_matrix(([cost for cost, _, _ in costs.values()], (start, end)), shape=(len(places), len(places)))
    nodes = np.unique(np.r_[start, end])
    tree = cKDTree(places[nodes])
    departure, arrival = nodes[tree.query(itinerary[0])[1]], nodes[tree.query(itinerary[-1])[1]]
    distance, previous = dijkstra(graph, indices=departure, return_predecessors=True)
    if not np.isfinite(distance[arrival]):
        raise ValueError("route not found in BD TOPO")
    path = []
    node = arrival
    while node != departure:
        path.append(costs[(previous[node], node)][1:])
        node = previous[node]
    return path[::-1]


def ends_of(segments, path):
    """Nodes where a path starts and arrives."""
    (first, leaving), (last, arriving) = path[0], path[-1]
    departure = segments[first].start if leaving > 0 else segments[first].end
    return departure, segments[last].end if arriving > 0 else segments[last].start


def leave_junction(segments, path):
    """The path of a branch without its first segments, which become an ordinary street that joins the route."""
    left, along = 0, 0.0
    while along < JUNCTION:
        along += distances_along(segments[path[left][0]].points[:, :2])[-1]
        left += 1
    return path[left:]


# ---------------------------------------------------------------- streets around the route
def _pieces_nearby(segments, route_segments, axis_tree, town):
    """The segments cut at the edge of the surroundings of the route, and how many segments meet at each node."""
    pieces = []
    degree = defaultdict(int)
    for rank in route_segments:
        degree[segments[rank].start] += 1
        degree[segments[rank].end] += 1
    cut = 10**7  # numbers of the nodes created where a segment is cut
    for rank, segment in enumerate(segments):
        if rank in route_segments or segment.nature == LINK:
            continue
        if not in_window(segment.points[:, :2]).any():
            continue
        points = resample(segment.points, ROUNDABOUT_STEP if segment.roundabout else STREET_STEP)
        distance = axis_tree.query(points[:, :2])[0]
        distance[shapely.contains_xy(town, *points[:, :2].T)] = 0
        if segment.municipality == briancon.TOWN:
            distance[shapely.contains_xy(briancon.STREETS, *points[:, :2].T)] = 0
        if distance.min() > REACH:
            continue
        degree[segment.start] += 1
        degree[segment.end] += 1
        if segment.level < 0:
            continue  # underground passages: not modelled
        for i, j in runs(distance < REACH + 40):
            if j - i < 2:
                continue
            start, end = segment.start, segment.end
            if i > 0:
                cut += 1
                start, degree[cut] = cut, CUT
            if j < len(points):
                cut += 1
                end, degree[cut] = cut, CUT
            pieces.append(copy.replace(segment, points=points[i:j], start=start, end=end))
    return pieces, degree


def _alike(a, b):
    return (
        a.level == b.level
        and not a.roundabout
        and not b.roundabout
        and a.one_way == b.one_way
        and abs(a.full_width - b.full_width) < 1.1
        and (a.importance <= 4) == (b.importance <= 4)
    )


class _Joiner:
    """Joins pieces end to end where only two of them meet."""

    def __init__(self, pieces, degree):
        self.pieces = pieces
        self.degree = degree
        self.used = np.zeros(len(pieces), bool)
        self.at_node = defaultdict(list)
        for rank, piece in enumerate(pieces):
            self.at_node[piece.start].append(rank)
            self.at_node[piece.end].append(rank)

    def _followers(self, rank, node):
        """Pieces that follow one another from this end of a piece: [(rank, reversed)]."""
        followers = []
        while self.degree[node] == 2 and len(self.at_node[node]) == 2:
            following = next((x for x in self.at_node[node] if x != rank), None)
            if following is None or self.used[following] or not _alike(self.pieces[rank], self.pieces[following]):
                break
            piece = self.pieces[following]
            is_reversed = piece.end == node
            self.used[following] = True
            followers.append((following, is_reversed))
            rank, node = following, piece.start if is_reversed else piece.end
        return followers

    def _street(self, rank):
        """The whole street that goes through a piece."""
        piece = self.pieces[rank]
        after = self._followers(rank, piece.end)
        before = self._followers(rank, piece.start)
        opposite = any(is_reversed for _, is_reversed in after) or any(not is_reversed for _, is_reversed in before)
        if piece.one_way and opposite:  # opposite one-way streets: not joined
            for other, _ in after + before:
                self.used[other] = False
            after = before = []
        chain = [(other, not is_reversed) for other, is_reversed in before[::-1]] + [(rank, False)] + after
        chain = [(self.pieces[other], is_reversed) for other, is_reversed in chain]
        lines = [p.points[::-1] if is_reversed else p.points for p, is_reversed in chain]
        first, first_reversed = chain[0]
        last, last_reversed = chain[-1]
        longest = max(chain, key=lambda link: len(link[0].points))[0]
        return copy.replace(
            longest,
            points=np.vstack([lines[0]] + [line[1:] for line in lines[1:]]),
            start=first.end if first_reversed else first.start,
            end=last.start if last_reversed else last.end,
            urban=any(p.urban for p, _ in chain),
        )

    def streets(self):
        found = []
        for rank in range(len(self.pieces)):
            if not self.used[rank]:
                self.used[rank] = True
                found.append(self._street(rank))
        return found


def _soften(points):
    """Softens the angles of the plan; the ends do not move."""
    n = len(points)
    share = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / 2, 0, 1)[:, None]
    points[:, :2] = points[:, :2] * (1 - share) + smoothed(points, 1.1) * share


def join_streets(segments, route_segments, axis_tree, town):
    """Joins the segments end to end into continuous streets, limited to the surroundings of the route.

    The segments of the route itself are left out. town: where the streets are built however far the route is.
    Returns the streets, and how many segments meet at each node.
    """
    pieces, degree = _pieces_nearby(segments, route_segments, axis_tree, town)
    streets = _Joiner(pieces, degree).streets()
    rings = {
        node: s.points[end, :2]
        for s in streets
        if s.roundabout and s.municipality == briancon.TOWN
        for node, end in ((s.start, 0), (s.end, -1))
    }
    for street in streets:
        # Circular fitting moves the ring. Keep the centre lines on the same node for routing and lane markings.
        for node, end in ((street.start, 0), (street.end, -1)):
            if node in rings:
                street.points[end, :2] = rings[node]
        if not street.roundabout and len(street.points) > 5:
            _soften(street.points)
        street.half_width = (max(street.full_width + 0.8, 6.6) if street.roundabout else street.full_width + 0.5) / 2
        if street.municipality == briancon.TOWN:
            street.name = TOWN_LABELS.get(street.name, street.name)
            _town_bends(street)
        street.tangent = tangents(street.points)
        street.left = to_the_left(street.tangent)
    return streets, degree


TOWN_LABELS = {
    "Avenue du General de Gaulle": "Avenue du Général de Gaulle",
    "Avenue du General Barbot": "Avenue du Général Barbot",
    "Avenue du 159e Ria": "Avenue du 159e RIA",
    "Pl de l'Eglise de Pont Cervieres": "Place de l’Église de Pont de Cervières",
}

# The smoothed survey sometimes cuts across the inside building of a bend. Intermediate control
# points in game-map metres (east, south) follow the open ground. Never move a shared junction.
# (start, end) -> first sample to replace, centre line. The one-way hairpin needs room to turn.
BENDS = {
    ((49495.4, 14158.6), (49468.6, 14174.3)): (
        10,
        [
            (49455.8, 14159.3),
            (49451.7, 14159.9),
            (49447.5, 14160.7),
            (49443.3, 14162.1),
            (49439.6, 14164.1),
            (49436.7, 14166.6),
            (49435.9, 14169.7),
            (49437.2, 14172.4),
            (49440.0, 14173.1),
            (49442.7, 14171.5),
            (49445.5, 14168.9),
            (49448.8, 14166.9),
        ],
    ),
    ((49603.2, 14302.5), (49516.9, 14335.4)): (
        21,
        [
            (49519.8, 14309.9),
            (49515.6, 14310.8),
            (49511.8, 14312.15),
            (49510.9, 14315.7),
            (49511.25, 14320.0),
            (49511.9, 14324.35),
            (49512.35, 14328.4),
            (49513.4, 14332.6),
        ],
    ),
    # Place de l'Église de Pont de Cervières
    ((50128.8, 15615.0), (50102.6, 15598.2)): (
        3,
        [
            (50116.6, 15611.5),
            (50112.2, 15610.95),
            (50107.98, 15609.55),
            (50105.4, 15606.34),
            (50104.1, 15602.15),
        ],
    ),
    # Chemin de la Tour
    ((50145.4, 14012.6), (50219.3, 14039.9)): (14, [(50200.7, 14025.55), (50204.5, 14026.5), (50208.2, 14028.4)]),
    ((50196.0, 14283.8), (50195.8, 14241.3)): (8, [(50189.9, 14256.7), (50188.3, 14253.2), (50188.6, 14249.5)]),
}


def _town_bends(street):
    def on_map(p):
        return round(p[0] - ORIGIN_EAST, 1), round(ORIGIN_NORTH - p[1], 1)

    start, end = on_map(street.points[0]), on_map(street.points[-1])
    if start == (50124.9, 14549.2):  # approach to the single-lane bridge near Rue Centrale
        street.half_width = min(street.half_width, 1.75)
    if (start, end) not in BENDS:
        return
    first, line = BENDS[start, end]
    if first + len(line) < len(street.points):
        street.points[first : first + len(line), :2] = np.array(line) * [1, -1] + [ORIGIN_EAST, ORIGIN_NORTH]


# ---------------------------------------------------------------- roundabouts
def _rings(segments):
    """The segments of each roundabout: those that share a node, from one to the next."""
    leader = {}

    def head(node):
        while leader.get(node, node) != node:
            node = leader[node]
        return node

    curved = [segment for segment in segments if segment.roundabout]
    for segment in curved:
        leader[head(segment.start)] = head(segment.end)
    rings = defaultdict(list)
    for segment in curved:
        rings[head(segment.start)].append(segment)
    return rings.values()


def _fitted_circle(points):
    """Centre and radius of the circle nearest to these points."""
    a = np.c_[2 * points, np.ones(len(points))]
    solution = np.linalg.lstsq(a, (points**2).sum(1), rcond=None)[0]
    centre = solution[:2]
    return centre, np.sqrt(max(solution[2] + centre @ centre, 0))


def find_roundabouts(segments):
    """Rings: centre, radius of the axis, nodes. The segments of nearly circular ones are brought onto their circle."""
    found = []
    for ring in _rings(segments):
        points = np.vstack([resample(segment.points[:, :2], 1.5) for segment in ring])
        centre, radius = _fitted_circle(points)
        error = np.abs(np.hypot(*(points - centre).T) - radius).max()
        closed = np.ptp(np.sort(np.arctan2(*(points - centre).T))) > 5.5
        if not closed or radius > 60 or radius < 4:
            continue
        circular = error < 0.22 * radius and error < 4
        if circular:
            for segment in ring:
                away = segment.points[:, :2] - centre
                segment.points[:, :2] = centre + away * (radius / np.hypot(*away.T))[:, None]
        found.append(
            Roundabout(
                centre=centre,
                radius=radius,
                nodes={node for segment in ring for node in (segment.start, segment.end)},
                full_width=max(max(segment.full_width for segment in ring) + 0.8, 6.6),
            )
        )
    return found
