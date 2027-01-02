"""What the steps of the "geometry" command share about the road: the route, its streets, its roundabouts."""

import copy
from collections.abc import Callable
from dataclasses import dataclass, field, fields
from typing import TYPE_CHECKING, NamedTuple

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import tile_of
from workshop.road.structure import Line
from workshop.shapes.polylines import runs

if TYPE_CHECKING:
    from workshop.road.car_parks.car_parks import CarParks
    from workshop.road.dam import Dam
    from workshop.road.street_heights import StreetHeight
    from workshop.road.tunnels.relief import TunnelRelief
    from workshop.village.ramparts.ground import Ramparts


class Tunnel(NamedTuple):
    """A tunnel or a gallery of the route."""

    start: int  # points of the axis
    end: int
    look: str  # see workshop.road.tunnels.shape
    name: str


class TrafficLight(NamedTuple):
    """A traffic light of the route, obeyed by the traffic."""

    rank: int  # point of the axis
    heading: int  # for those who drive towards Briançon (1) or towards Grenoble (-1)
    phase: float  # offset of its cycle, 0 to 1


@dataclass
class Street:
    """A street, or a segment of BD TOPO before they are joined into streets: a line, and what is known of it."""

    points: np.ndarray  # (n, 3): Lambert-93, and the altitude of BD TOPO
    full_width: float  # of the roadway (m)
    importance: int  # 1 (motorway) to 6 (path)
    nature: str
    lanes: int = 1
    one_way: bool = False
    roundabout: bool = False
    level: int = 0  # 1 on a bridge, -1 underground
    urban: bool = False
    private: bool = False
    number: str = ""
    name: str = ""
    municipality: str = ""
    start: int = -1  # nodes at both ends
    end: int = -1

    # given by graph.join_streets, to the streets only
    tangent: np.ndarray | None = None
    left: np.ndarray | None = None
    half_width: float = 0.0  # of what is paved (m)
    # given by street_heights.level_streets
    ranks: np.ndarray | None = None  # of its points among those of all the streets
    altitude: np.ndarray | None = None


@dataclass
class Roundabout:
    centre: np.ndarray
    radius: float  # of the axis of the ring (m)
    nodes: set
    full_width: float  # of the ring (m)

    # given by route_line.cross_roundabouts
    on_route: bool = False
    on_axis: np.ndarray | None = None  # points of the route that are on the ring
    entry: int = 0  # first and last of them
    exit: int = 0


@dataclass
class StreetSurfaces:
    """Footprints (polygons) of what is paved."""

    main_road: shapely.Geometry
    streets: shapely.Geometry
    everything: shapely.Geometry  # main road, streets and car parks
    car_parks: shapely.Geometry
    streets_and_car_parks: shapely.Geometry
    pavements: shapely.Geometry
    islands: list  # [(polygon, its roundabout or None)]
    shared_bridges: list  # [twin_carriageways.SharedBridge]
    kerbs: shapely.Geometry | None = None  # around the car parks
    buildings: list = field(default_factory=list)  # outlines, which the pavements and the signs avoid
    laid: Callable | None = None  # (places, default) -> altitude of the streets, once they are laid
    landings: list = field(default_factory=list)  # pairs of kerbs to lower, at the ends of painted crossings


@dataclass
class Route(Line):
    """The route, one value every `step` metres along its axis (Lambert-93, metres).

    When a branch is built, its points come after those of the route itself, in the same arrays: no road goes from the
    last point of a stretch to the first of the next one.

    What follows the line is completed by each step in turn, in the order below.
    """

    axis_tree: cKDTree
    full_width: np.ndarray  # of the roadway (m); half_width: of what is paved
    lanes: np.ndarray
    one_way: np.ndarray
    in_roundabout: np.ndarray
    in_tunnel: np.ndarray  # closed tunnel or gallery
    in_closed_tunnel: np.ndarray
    on_bridge: np.ndarray
    at_grade: np.ndarray  # neither on a bridge nor in a closed tunnel
    tunnels: list  # [Tunnel]
    speed_limit: np.ndarray  # km/h
    speed: np.ndarray  # the same, 50 in the roundabouts
    names: list
    refs: list  # numbers of the road in OpenStreetMap
    numbers: list  # the same in BD TOPO

    # road network around it
    segments: list  # [Street], those of BD TOPO
    node_places: list
    roundabouts: list
    splitter_islands: list  # polygons, at the entrances of the roundabouts

    starts: tuple = (0,)  # first point of the route itself, then of the branch if there is one
    arm: np.ndarray | None = None  # axis of the road from a roundabout of the route to the start of the branch

    # stretches with something between the two directions of the same roadway: road/medians.py
    medians: list = field(default_factory=list)
    half_median: np.ndarray | None = None  # half width of the turning lane or of the hatching, 0 elsewhere (m)
    islands: list = field(default_factory=list)  # [medians.Island]

    # streets and relief: geometry/route.py
    streets: list = field(default_factory=list)
    ramparts: "Ramparts | None" = None  # of the walled town
    axis_nodes: set = field(default_factory=set)  # nodes of the network that are on the route
    ends_of_branch: set = field(default_factory=set)  # those where a street goes on in its line
    node_degree: dict = field(default_factory=dict)  # {node: number of segments that meet there}
    flares: list = field(default_factory=list)  # polygons: streets widened where they join a roundabout
    street_height: "StreetHeight | None" = None
    ground_along_road: Callable | None = None  # (x, y) -> altitude of the relief adjusted to the route only
    ground: Callable | None = None  # (x, y) -> altitude of the ground of the game
    soil: Callable | None = None  # the same, as the triangles of its mesh make it: what is really seen
    tunnel_relief: "TunnelRelief | None" = None
    dam: "Dam | None" = None
    on_dam: np.ndarray | None = None
    beside_dam: dict = field(default_factory=dict)  # {1 (left) or -1 (right): mask}

    # furniture of the road: geometry/build.py
    built_up: np.ndarray | None = None  # lined with houses
    kerbs: np.ndarray | None = None  # pavements without houses: road/aerial_photo.py
    footway: np.ndarray | None = None  # width of the pavements that a bridge carries on both sides (m)
    guardrails: dict = field(default_factory=dict)  # {1 (left) or -1 (right): mask}
    car_parks: "CarParks | None" = None
    municipalities: dict = field(default_factory=dict)  # {INSEE code: name}
    traffic_lights: list = field(default_factory=list)

    def stretches(self):
        """The points of the route itself, then those of the branch: [slice]."""
        ends = *self.starts[1:], len(self.axis)
        return [slice(start, end) for start, end in zip(self.starts, ends, strict=True)]

    def runs(self, mask):
        """Where the mask is true, without ever going from one stretch to the next: [(first, after the last)]."""
        return [(s.start + i, s.start + j) for s in self.stretches() for i, j in runs(mask[s])]

    def next_to(self, ranks, shift):
        """The points `shift` further along the axis (one shift, or one per rank), without leaving their stretch."""
        first = np.array(self.starts)
        last = np.r_[first[1:], len(self.axis)] - 1
        stretch = np.searchsorted(first, ranks, "right") - 1
        return np.clip(ranks + shift, first[stretch], last[stretch])

    def plan(self, every=1):
        """The axis as a line, made of one point out of `every`; as several when there is a branch."""
        lines = [shapely.LineString(self.axis[stretch][::every]) for stretch in self.stretches()]
        return lines[0] if len(lines) == 1 else shapely.MultiLineString(lines)

    def segments_by_tile(self, tiles):
        """{tile: ranks of the segments of the axis (from point i to i + 1) whose middle is in it}, for these tiles."""
        middles = (self.axis[:-1] + self.axis[1:]) / 2
        by_tile = {}
        for i, middle in enumerate(middles):
            tile = tile_of(middle)
            if tile in tiles and i + 1 not in self.starts:
                by_tile.setdefault(tile, []).append(i)
        return {tile: np.array(segments) for tile, segments in by_tile.items()}

    def alone(self, stretch):
        """The same route as if there was only this stretch, for the files that describe it to the game."""
        count, whole = len(self.axis), slice(0, len(self.axis))
        if stretch == whole:
            return self
        part = copy.copy(self)
        for name in (f.name for f in fields(self)):
            value = getattr(self, name)
            if name in ("names", "refs", "numbers") or isinstance(value, np.ndarray) and len(value) == count:
                setattr(part, name, value[stretch])
        part.starts, part.axis_tree = (0,), cKDTree(part.axis)
        part.tunnels = [
            tunnel._replace(start=tunnel.start - stretch.start, end=tunnel.end - stretch.start)
            for tunnel in self.tunnels
            if stretch.start <= tunnel.start < stretch.stop
        ]
        part.traffic_lights = [
            light._replace(rank=light.rank - stretch.start)
            for light in self.traffic_lights
            if stretch.start <= light.rank < stretch.stop
        ]
        return part
