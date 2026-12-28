"""Grounds drawn by hand in the tables of furniture: forecourts of the shops and stations, squares, fronts of houses."""

import numpy as np
import shapely

from workshop.road.car_parks.model import CAR_MODELS, ParkedCar, SurveyedGround
from workshop.village.along_road import SIDES
from workshop.village.table_reader import points

CARS = [model.name for model in CAR_MODELS]
TINTS = {
    "white": (0.78, 0.78, 0.76),
    "grey": (0.62, 0.63, 0.63),
    "steel": (0.30, 0.31, 0.32),
    "dark": (0.10, 0.105, 0.11),
    "black": (0.035, 0.035, 0.04),
    "navy": (0.05, 0.10, 0.23),
    "blue": (0.13, 0.25, 0.42),
    "red": (0.38, 0.03, 0.03),
    "sand": (0.42, 0.36, 0.27),
    "green": (0.10, 0.17, 0.12),
    "orange": (0.55, 0.20, 0.04),
    "yellow": (0.60, 0.38, 0.03),
}
HATCHING = (0, 0.09, 0.18, 0.27)  # a band of a zebra is made of thin lines, this far apart (m)


def _polygon(values):
    return shapely.Polygon(points(values)).buffer(0)


def _parked_car(values):
    x, y, heading, model, tint = values
    return ParkedCar(np.array([x, y]), np.radians(90 - heading), CARS.index(model), np.array(TINTS[tint]))


def _hatching(values):
    """Parallel lines cut by the outline of a zebra, and the middle of the zebra."""
    step, heading, *corners = values
    zebra, a = _polygon(corners), np.radians(heading)
    along = np.array([np.sin(a), np.cos(a)])
    across = np.array([-along[1], along[0]])
    centre = np.array(zebra.centroid.coords[0])
    stripes = []
    for shift in np.arange(-90, 90, step):
        middle = centre + across * shift
        band = shapely.LineString([middle - along * 90, middle + along * 90]).intersection(zebra)
        for part in getattr(band, "geoms", [band]):
            if part.geom_type == "LineString" and part.length > 0.6:
                ends = np.array(part.coords)
                stripes += [(ends[0] + across * d, ends[-1] + across * d) for d in HATCHING]
    return stripes, centre


def read_forecourts(entries):
    """The forecourts, with what is parked and painted on them, without the raised pavements."""
    forecourts = [SurveyedGround(_polygon(values[1:]), values[0]) for kind, values in entries if kind == "forecourt"]

    def under(place):
        """The forecourt of a place; what lies outside all of them goes to one that is not kept."""
        spot = shapely.Point(place)
        return next((f for f in forecourts if shapely.dwithin(f.outline, spot, 1.0)), SurveyedGround(spot, 0))

    for kind, values in entries:
        if kind == "parked":
            under(values[:2]).cars.append(_parked_car(values))
        elif kind == "stripe":
            line = points(values)
            under(line[0]).stripes.extend(zip(line[:-1], line[1:], strict=True))
        elif kind == "zebra":
            stripes, centre = _hatching(values)
            under(centre).stripes.extend(stripes)
    pavements = shapely.union_all([_polygon(values) for kind, values in entries if kind == "pavement"])
    for forecourt in forecourts:
        forecourt.outline = forecourt.outline.difference(pavements)
    return [forecourt for forecourt in forecourts if not forecourt.outline.is_empty]


def _esplanade(values, road):
    """Paved strip along the road, a little under its edge."""
    side, depth, *ends = values
    ranks = road.between(points(ends))
    edge, front = (road.beside(ranks, SIDES[side], distance) for distance in (-0.3, depth))
    return shapely.Polygon(np.vstack([edge, front[::-1]])).buffer(0)


def old_town(entries):
    return shapely.union_all([_polygon(values) for kind, values in entries if kind == "old_town"])


def town_squares(entries):
    """Those of an old town, paved like its streets."""
    return shapely.union_all([_polygon(values) for kind, values in entries if kind == "square"])


def paved_grounds(entries, road, with_squares=True):
    """Raised or paved surfaces for people on foot; without the squares, only the strips along the road."""
    grounds = []
    for kind, values in entries:
        if kind in ("pavement", "place") and with_squares:
            grounds.append(_polygon(values))
        elif kind == "esplanade":
            grounds.append(_esplanade(values, road))
    return shapely.union_all(grounds)
