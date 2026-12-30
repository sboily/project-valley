"""What is known of a car park: outline, surroundings, ground, bays and parked cars."""

from dataclasses import dataclass, field
from typing import NamedTuple

import numpy as np
import shapely
from scipy.ndimage import map_coordinates

from workshop.cars.traffic_cars import MODELS


class CarModel(NamedTuple):
    name: str  # of the model exported by Blender
    length: float  # m
    width: float  # m


CAR_MODELS = [CarModel(name, car.length, 2 * car.widest) for name, car in MODELS.items()]
PICNIC_TABLE = len(CAR_MODELS)  # comes after the cars in the .objects files
COUNTS = 16  # at the start of these files: one per model, then the tables


class ParkedCar(NamedTuple):
    place: np.ndarray  # Lambert-93
    heading: float  # of its front, 0 = east
    model: int  # rank in CAR_MODELS
    colour: np.ndarray


class BayShape(NamedTuple):
    width: float  # along the row (m)
    depth: float  # m
    clearance: float  # kept free in front of the bay (m)
    angle: float  # 0: at right angles to the row (degrees)

    @property
    def end_on(self):
        """The cars are parked side by side, and not one behind the other."""
        return self.depth > 3


class Bay(NamedTuple):
    back: np.ndarray  # middle of the back
    along: np.ndarray  # unit vector along the row
    forward: np.ndarray  # unit vector from the back towards the aisle
    shape: BayShape


@dataclass
class SurveyedGround:
    """A drivable ground drawn by hand: petrol station forecourt, shop yard."""

    outline: shapely.Geometry
    gravel: float  # 0: asphalt, 1: gravel
    cars: list = field(default_factory=list)  # [ParkedCar]
    stripes: list = field(default_factory=list)  # white lines: [(start, end)]


@dataclass
class AltitudeGrid:
    """Altitudes at regular intervals, from the south-west corner."""

    origin: np.ndarray
    step: float
    values: np.ndarray

    def __call__(self, points):
        """Altitude at each point; that of the edge beyond the grid."""
        rows, columns = (points[:, 1] - self.origin[1]) / self.step, (points[:, 0] - self.origin[0]) / self.step
        return map_coordinates(self.values, [rows, columns], order=1, mode="nearest")


@dataclass
class CarPark:
    identifier: int  # in OpenStreetMap; negative for a surveyed ground
    outline: shapely.Polygon
    tags: dict
    roads: shapely.Geometry  # surface of the roads around it
    touches_road: bool
    roadside: bool  # touches the route itself
    built_up: bool  # houses around it
    slow: bool  # the route is limited to 50 km/h there
    rank: int  # nearest point of the route
    road_altitude: float  # there
    surveyed: SurveyedGround | None = None
    way_in: shapely.Geometry | None = None  # between the road and a car park cut by a bank: nobody parks there
    level: AltitudeGrid | None = None
    gravel: float = 0.0  # share of gravel: 0 = asphalt, 1 = gravel
    tint: np.ndarray | None = None  # of the gravel
    wild: bool = False  # roadside lay-by, far from the houses
    bays: list = field(default_factory=list)
    marked: bool = False  # the bays are painted
    stripes: list = field(default_factory=list)  # painted lines: [(start, end)]
    cars: list = field(default_factory=list)
