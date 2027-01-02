"""Bays, painted lines and parked cars. Their number and their exact places are made up.

The bays are laid along the outer edge, then in double rows in the middle; each one keeps a free passage in front of it.
"""

import multiprocessing

import numpy as np
import shapely

from workshop.road.car_parks.model import CAR_MODELS, Bay, BayShape, ParkedCar
from workshop.shapes.polylines import to_the_left

PROCESSES = 10
SET_BACK = 0.12  # of the bays from the edge (m)
BETWEEN_DOUBLE_ROWS = 16.0  # m
HIGH_MOUNTAINS = 1500  # altitude above which the large lay-bys are full of hikers (m)

COLOURS = np.array(
    [
        (0.78, 0.78, 0.76),  # white, that of most vans
        (0.62, 0.63, 0.63),
        (0.30, 0.31, 0.32),
        (0.10, 0.105, 0.11),
        (0.035, 0.035, 0.04),
        (0.05, 0.10, 0.23),
        (0.13, 0.25, 0.42),
        (0.38, 0.03, 0.03),
        (0.42, 0.36, 0.27),
        (0.10, 0.17, 0.12),
        (0.55, 0.20, 0.04),
    ]
)
COLOUR_SHARES = np.array([0.29, 0.13, 0.15, 0.12, 0.12, 0.06, 0.03, 0.05, 0.02, 0.02, 0.01])
# How often each model is met: in town, then in the wild. The lorries and the buses do not park there.
SHARES = {
    "city_car": (0.20, 0.10),
    "compact": (0.16, 0.12),
    "suv": (0.17, 0.18),
    "panel_van": (0.09, 0.07),
    "van": (0.03, 0.10),
    "saloon": (0.07, 0.04),
    "estate": (0.09, 0.11),
    "runabout": (0.02, 0.02),
    "old_4x4": (0.03, 0.06),
    "pickup": (0.03, 0.05),
    "delivery_van": (0.05, 0.02),
    "minibus": (0.04, 0.04),
    "motorhome": (0.02, 0.09),
}
MODELS_IN_TOWN, MODELS_IN_THE_WILD = np.array([SHARES.get(model.name, (0, 0)) for model in CAR_MODELS]).T
RANK = {model.name: rank for rank, model in enumerate(CAR_MODELS)}
MOSTLY_WHITE = [RANK[name] for name in ("van", "delivery_van", "motorhome")]
OVERHANG = 1.1  # how far a car may stick out of a bay in town (m)


# ---------------------------------------------------------------- rows
class _Rows:
    """Lays rows of bays in a car park; each one leaves alone the bays and the aisles of the previous ones."""

    def __init__(self, car_park):
        outline, roads = car_park.outline, car_park.roads
        on_busy_road = car_park.roadside and not car_park.slow
        passing = outline
        if not on_busy_road:  # one may manoeuvre on the streets
            passing = shapely.union_all([outline, shapely.intersection(roads, outline.buffer(9))])
        self.passing = passing.buffer(0.35, join_style="mitre")
        self.inside = outline.buffer(0.3, join_style="mitre")
        self.near_road = roads if roads.is_empty else roads.buffer(2.8 if on_busy_road else 0.9)
        for surface in (self.passing, self.inside, self.near_road):
            shapely.prepare(surface)
        self.taken = []
        self.aisles = [car_park.way_in] if car_park.way_in else []

    def _fit(self, back, along, inwards, shape):
        """Rectangle of the bay, its aisle and its direction, if there is room for them."""
        angle = np.radians(shape.angle)
        forward = inwards * np.cos(angle) + along * np.sin(angle)
        half = along * (shape.width / 2 / np.cos(angle))
        front, beyond = forward * shape.depth, forward * (shape.depth + shape.clearance)
        bay = shapely.Polygon([back - half, back + half, back + half + front, back - half + front])
        aisle = shapely.Polygon([back - half + front, back + half + front, back + half + beyond, back - half + beyond])
        if not (self.inside.contains(bay) and self.passing.contains(aisle)):
            return None
        if self.taken or self.aisles:
            taken, smaller = np.array(self.taken, object), bay.buffer(-0.12)
            if (
                shapely.intersects(taken, smaller).any()
                or shapely.intersects(taken, aisle.buffer(-0.12)).any()
                or shapely.intersects(np.array(self.aisles, object), smaller).any()
            ):
                return None
        return bay, aisle, forward

    def lay(self, line, shape):
        """Fills a line (back of the bays, aisle on the left) with bays."""
        bays = []
        length = line.length
        s = shape.width / 2 + 0.05

        def point(where):
            return np.array(line.interpolate(max(0, min(length, where))).coords[0])

        while s < length - shape.width / 2:
            middle = np.array(line.interpolate(s).coords[0])
            a, b = point(s - shape.width / 2), point(s + shape.width / 2)
            chord = np.hypot(*(b - a))
            fitted = None
            if chord >= 0.6 * shape.width and not self.near_road.contains(shapely.Point(middle)):
                along = (b - a) / chord
                inwards = to_the_left(along[None])[0]
                back = (a + b) / 2 + inwards * SET_BACK
                fitted = self._fit(back, along, inwards, shape)
            if fitted is None:
                s += 0.5
                continue
            bay, aisle, forward = fitted
            bays.append(Bay(back, along, forward, shape))
            self.taken.append(bay)
            self.aisles.append(aisle)
            s += shape.width
        return bays

    def attempt(self, lines, shape):
        """The bays that these lines would hold, without keeping them."""
        taken, aisles = len(self.taken), len(self.aisles)
        bays = [bay for line in lines for bay in self.lay(line, shape)]
        del self.taken[taken:]
        del self.aisles[aisles:]
        return bays


def _sides(outline):
    """The outer edge, cut at its corners."""
    ring = shapely.geometry.polygon.orient(outline.simplify(0.45)).exterior
    points = shapely.get_coordinates(ring)[:-1]
    edges = np.roll(points, -1, 0) - points
    heading = np.arctan2(edges[:, 1], edges[:, 0])
    corner = np.abs((heading - np.roll(heading, 1) + np.pi) % (2 * np.pi) - np.pi) > np.radians(28)
    first = int(np.argmax(corner)) if corner.any() else 0
    points, corner = np.roll(points, -first, 0), np.roll(corner, -first)
    sides, start = [], 0
    for k in range(1, len(points) + 1):
        if k == len(points) or corner[k]:
            sides.append(shapely.LineString(np.vstack([points[start:k], points[k % len(points)]])))
            start = k
    return sides


def _shapes(car_park, end_on):
    """Shapes of bay to try along the edges, the usual one first."""
    diagonal = BayShape(2.5, 5.1, 3.6, 30.0)
    parallel = BayShape(5.8, 2.15, 2.6, 0.0)
    edge = end_on if car_park.built_up else end_on._replace(clearance=4.4)
    mapped = {"perpendicular": [edge], "diagonal": [diagonal, edge], "parallel": [parallel]}
    guessed = [edge, diagonal, parallel] if car_park.built_up else [edge, parallel]
    return mapped.get(car_park.tags.get("orientation"), guessed)


def _bays_along_edges(rows, sides, shapes):
    bays = []
    for side in sorted(sides, key=lambda line: -line.length):
        if side.length < 3:
            continue
        # the cars that park one behind the other take more room in the row, but less in the car park
        scores = [
            (len(rows.attempt([side], shape)) * shape.width * (1.0 if shape.end_on else 0.45), -rank)
            for rank, shape in enumerate(shapes)
        ]
        score, minus_rank = max(scores)  # the first one, if several are as good
        if score > 0:
            bays += rows.lay(side, shapes[-minus_rank])
    return bays


def _double_rows(rows, outline, sides, shape):
    """Rows in the middle, back to back, in the direction and with the offset that hold the most cars."""
    rectangle = np.array(shapely.minimum_rotated_rectangle(outline).exterior.coords)[:4]
    longest = shapely.get_coordinates(max(sides, key=lambda line: line.length))
    centre = np.array(outline.centroid.coords[0])
    reach = np.hypot(*(rectangle[2] - rectangle[0])) / 2 + 2
    best = []
    for along in (rectangle[1] - rectangle[0], rectangle[2] - rectangle[1], longest[-1] - longest[0]):
        along = along / max(np.hypot(*along), 1e-6)
        across = to_the_left(along[None])[0]
        for shift in (0, 4, 8, 12):
            lines = [
                shapely.LineString(
                    [centre + across * y - along * reach * side, centre + across * y + along * reach * side]
                )
                for y in np.arange(-reach + shift, reach, BETWEEN_DOUBLE_ROWS)
                for side in (1, -1)
            ]
            bays = rows.attempt(lines, shape)
            if len(bays) > len(best):
                best = bays
    return best if len(best) >= 4 else []


# ---------------------------------------------------------------- paint
def _stripes(bays):
    """The lines between the bays, each one once."""
    stripes, seen = [], set()
    for bay in bays:
        half = bay.along * (bay.shape.width / 2 / np.cos(np.radians(bay.shape.angle)))
        depth = bay.shape.depth
        for a in (bay.back - half, bay.back + half):
            i, j = np.round(a / 0.7).astype(int)
            if any((i + di, j + dj) in seen for di in (-1, 0, 1) for dj in (-1, 0, 1)):
                continue
            seen.add((i, j))
            start = a if bay.shape.end_on else a + bay.forward * 0.2
            stripes.append((start, a + bay.forward * depth))
        if not bay.shape.end_on:
            stripes.append((bay.back - half + bay.forward * depth, bay.back + half + bay.forward * depth))
    return stripes


# ---------------------------------------------------------------- cars
def _place_car(bay, model, wild, rng):
    """Somewhere in the bay, more or less straight."""
    _, length, width = CAR_MODELS[model]
    if bay.shape.end_on:
        direction = bay.forward
        place = bay.back + (bay.forward * (length / 2 + rng.uniform(0.15, 0.55)) + bay.along * rng.uniform(-0.14, 0.14))
        front = 1 if rng.random() < 0.3 else -1
    else:
        direction = bay.along
        place = bay.back + (
            bay.forward * (width / 2 + 0.12 + rng.uniform(0, 0.12)) + bay.along * rng.uniform(-0.25, 0.25)
        )
        front = 1 if rng.random() < 0.85 else -1
    x, y = direction * front
    return place, np.arctan2(y, x) + np.radians(rng.normal(0, 3.0 if wild else 1.2))


def _park_cars(car_park, bays, rng):
    """Models, colours and occupancy depend on the place."""
    wild = car_park.wild
    if not wild:
        occupancy = rng.uniform(0.38, 0.72)
    else:
        hikers = car_park.road_altitude > HIGH_MOUNTAINS and car_park.outline.area > 1000
        occupancy = 0.62 if hikers else 0.34
    shares = MODELS_IN_THE_WILD if wild else MODELS_IN_TOWN
    cars = []
    for bay in bays:
        end_on = bay.shape.end_on
        if rng.random() > (occupancy if end_on else occupancy * 0.8):
            continue
        model = int(rng.choice(len(CAR_MODELS), p=shares))
        length = CAR_MODELS[model].length
        if length > bay.shape.depth + OVERHANG and not wild if end_on else length > bay.shape.width - 0.4:
            model = RANK["suv"]
        # Along Route de Grenoble in Briançon the shallow end-on spaces face the live lane.
        # Keep bumpers inside the row, including when a delivery van was drawn for the bay.
        on_grenoble_road = 987315 < bay.back[0] < 987435 and 6429150 < bay.back[1] < 6429235
        if end_on and on_grenoble_road and CAR_MODELS[model].length + 0.55 > bay.shape.depth:
            model = RANK["runabout"]
        place, heading = _place_car(bay, model, wild, rng)
        painted = model not in MOSTLY_WHITE or rng.random() < 0.25
        colour = COLOURS[rng.choice(len(COLOURS), p=COLOUR_SHARES)] if painted else COLOURS[0]
        cars.append(ParkedCar(place, heading, model, colour))
    return cars


# ---------------------------------------------------------------- everything
def _arrange(car_park):
    """Bays, whether they are painted, painted lines and parked cars of a car park."""
    outline = car_park.outline
    if car_park.surveyed:

        def on_ground(place):
            return outline.distance(shapely.Point(place)) < 0.8

        stripes = [stripe for stripe in car_park.surveyed.stripes if on_ground(stripe[0])]
        return [], False, stripes, [car for car in car_park.surveyed.cars if on_ground(car.place)]
    rng = np.random.default_rng((car_park.identifier * 31 + int(outline.centroid.x)) % 2**32)
    rows, sides = _Rows(car_park), _sides(outline)
    end_on = BayShape(2.8 if car_park.wild else 2.5, 5.0, 5.0, 0.0)
    bays = _bays_along_edges(rows, sides, _shapes(car_park, end_on))
    if outline.area > 420 and car_park.tags.get("orientation") != "parallel":
        bays += _double_rows(rows, outline, sides, end_on)
    marked = (
        car_park.gravel < 0.4
        and not car_park.wild
        and len(bays) > 1
        and (car_park.built_up or "capacity" in car_park.tags or outline.area > 500)
    )
    return bays, marked, _stripes(bays) if marked else [], _park_cars(car_park, bays, rng)


def arrange_all(car_parks):
    """Computes the bays of all the car parks, spread over several processes, the largest ones first."""
    largest_first = sorted(car_parks, key=lambda car_park: -car_park.outline.area)
    with multiprocessing.get_context("fork").Pool(PROCESSES) as pool:
        results = pool.map(_arrange, largest_first, chunksize=2)
    for car_park, result in zip(largest_first, results, strict=True):
        car_park.bays, car_park.marked, car_park.stripes, car_park.cars = result
