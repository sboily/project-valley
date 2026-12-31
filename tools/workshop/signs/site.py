"""What the rules that place the signs know: the route, its surroundings, the junctions, the signs of the map."""

import json
from collections import defaultdict
from collections.abc import Callable
from dataclasses import dataclass, field

import numpy as np
import shapely

from workshop.download import briancon, corridor
from workshop.road.model import Route, Street, StreetSurfaces
from workshop.shapes.polylines import distances_along

OUTWARD, INWARD = 1, -1  # headings: towards Le Monêtier, towards Grenoble


@dataclass
class SignScene:
    """What the "geometry" step hands over."""

    route: Route
    surfaces: StreetSurfaces
    tile_facets: dict  # triangles of each tile
    tile: float  # side of the tiles (m)
    street_height: Callable  # (points, default) -> altitude on the surface of the streets


def widened(mask, points):
    """True as well around the places where the mask is true, over so many points."""
    return np.convolve(mask, np.ones(points), "same") > 0


def _curvature(tangent, step):
    heading = np.unwrap(np.arctan2(tangent[:, 1], tangent[:, 0]))
    smooth = np.convolve(np.pad(heading, 3, mode="edge"), np.ones(7) / 7, "valid")
    return np.gradient(smooth, step)


class RouteTraits:
    """The route as the rules see it, one value per point of its axis."""

    def __init__(self, scenery):
        route = scenery.route
        self.route = route
        self.surfaces = scenery.surfaces
        self.count = len(route.axis)
        self.two_way = ~route.one_way
        self.rural = (route.speed_limit > 50) & ~route.built_up
        self.on_structure = route.in_tunnel | route.on_bridge | route.on_dam
        self.street_beside = {}  # side (1: left, -1: right) -> a street joins the road there
        for side in (-1, 1):
            beside = route.axis + route.left * (side * (route.half_width + 0.7))[:, None]
            self.street_beside[side] = shapely.contains_xy(self.surfaces.streets, *beside.T)
        # 1/m, positive to the left
        self.curvature = np.concatenate([_curvature(route.tangent[s], route.step) for s in route.stretches()])
        self.radius = 1 / np.maximum(np.abs(self.curvature), 1e-4)

    def kilometre(self, rank):
        return rank * self.route.step / 1000

    def clamp(self, rank):
        return int(np.clip(rank, 0, self.count - 1))

    def headings(self, rank):
        """The directions in which one drives there."""
        return (OUTWARD, INWARD) if self.two_way[rank] else (OUTWARD,)

    def facing(self, rank, heading):
        """Towards the drivers who come in this direction."""
        return -self.route.tangent[rank] * heading

    def right_side(self, rank, heading, offset=1.0):
        """Place on the right of these drivers, `offset` metres from the edge of the road."""
        route = self.route
        return route.axis[rank] - route.left[rank] * heading * (route.half_width[rank] + offset)

    def street_joins(self, rank, reach):
        """True if a street joins the road there, on one side or the other."""
        around = slice(max(0, rank - reach), rank + reach + 1)
        return self.street_beside[1][around].any() or self.street_beside[-1][around].any()


# ---------------------------------------------------------------- ends of the streets
@dataclass
class StreetEnd:
    """One of the two ends of a street, and what it meets there."""

    street: Street
    at_start: bool
    on_route: bool
    on_roundabout: bool
    others: list = field(default_factory=list)  # streets on the ground that meet there
    degree: int = 0  # number of segments of BD TOPO that meet there
    setback: float = 0.0  # from the end of the axis to the exit of the junction (m)
    leaves_junction: bool = False  # the street really comes out of the surface of the others

    @property
    def node(self):
        return self.street.start if self.at_start else self.street.end

    def at(self, distance):
        """Point, tangent towards the junction and altitude, at this distance from the end (m)."""
        street = self.street
        step = 1 if self.at_start else -1
        points, altitude = street.points[::step, :2], street.altitude[::step]
        along = distances_along(points)
        distance = min(distance, along[-1])

        def place(where):
            return np.array([np.interp(where, along, points[:, 0]), np.interp(where, along, points[:, 1])])

        inwards = place(min(distance + 2, along[-1])) - place(max(distance - 2, 0))
        tangent = -inwards / max(np.hypot(*inwards), 1e-6)
        return place(distance), tangent, float(np.interp(distance, along, altitude))


def _measure_junction(end, route, lines):
    """Finds where the street comes out of the junction. lines: axes of the other streets, in the order of others."""
    street = end.street
    if street.level == 0 and (end.on_route or len(end.others) >= 2 or end.on_roundabout):
        points = street.points if end.at_start else street.points[::-1]
        along = distances_along(points)
        out = np.ones(len(points), bool)
        for other, line in zip(end.others, lines, strict=True):
            out &= shapely.distance(line, shapely.points(points[:, :2])) > other.half_width + 0.6
        if end.on_route:
            distance, k = route.axis_tree.query(points[:, :2])
            out &= distance > route.half_width[k] + 0.6
        first = int(np.argmax(out)) if out.any() else len(points) - 1
        end.setback = float(min(along[first], 26.0, along[-1] * 0.6))
        end.leaves_junction = bool(out.any())
    elif len(end.others) == 1 and end.others[0].full_width != street.full_width:
        end.setback = 1.0


def find_street_ends(route):
    """Both ends of each street of the route: [(start, end)]."""
    streets = route.streets
    at_node = defaultdict(list)
    for rank, street in enumerate(streets):
        at_node[street.start].append(rank)
        at_node[street.end].append(rank)
    lines = [shapely.LineString(street.points[:, :2]) for street in streets]
    rings = {node for roundabout in route.roundabouts for node in roundabout.nodes}
    pairs = []
    for rank, street in enumerate(streets):
        pair = []
        for at_start in (True, False):
            node = street.start if at_start else street.end
            others = [k for k in at_node[node] if k != rank and streets[k].level == 0]
            end = StreetEnd(
                street,
                at_start,
                on_route=node in route.axis_nodes - route.ends_of_branch,
                on_roundabout=node in rings,
                others=[streets[k] for k in others],
                degree=route.node_degree[node],
            )
            _measure_junction(end, route, [lines[k] for k in others])
            pair.append(end)
        pairs.append(tuple(pair))
    return pairs


# ---------------------------------------------------------------- OpenStreetMap
@dataclass
class MappedSign:
    """A sign, a traffic light or a crossing recorded in OpenStreetMap."""

    place: np.ndarray  # Lambert-93
    tags: dict


def _kind_of(tags):
    kind = tags.get("highway") or ("town_limits" if tags.get("traffic_sign") == "city_limit" else None)
    if tags.get("traffic_sign") == "stop":
        kind = "stop"
    unpainted = kind == "crossing" and tags.get("crossing") in ("unmarked", "no")
    return None if unpainted else kind


def read_mapped_signs(to_lambert93):
    """{kind: [MappedSign]}: stop, give_way, traffic_signals, crossing, town_limits…"""
    signs, seen = defaultdict(list), set()
    for file in [*corridor.files_of("signs"), briancon.SHOPS]:
        for element in json.loads(file.read_text(encoding="utf-8"))["elements"]:
            if element["type"] != "node" or element["id"] in seen:
                continue
            seen.add(element["id"])
            kind = _kind_of(element["tags"])
            if kind is not None:
                signs[kind].append(MappedSign(to_lambert93([element])[0], element["tags"]))
    return signs
