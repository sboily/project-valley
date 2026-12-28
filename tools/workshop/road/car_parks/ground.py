"""Ground of the car parks: levelled from the laser survey, asphalt or gravel from the map and the aerial photo."""

import numpy as np
import shapely
from PIL import Image

from workshop.road.car_parks.model import AltitudeGrid
from workshop.shapes.polygons import grid_of_points

LOOSE = {  # values of "surface" in OpenStreetMap that are drawn as gravel
    "gravel",
    "fine_gravel",
    "compacted",
    "ground",
    "unpaved",
    "dirt",
    "earth",
    "grass",
    "pebblestone",
    "sand",
}
GRID_STEP = 3.0  # m
GRID_REACH = 33  # beyond the car park (m)
SMOOTHING = 7.0  # radius of the relief that counts (m)
PLAIN = 380  # altitude under which there are no roadside lay-bys (m)
DEFAULT_TINT = np.array([0.205, 0.188, 0.160])  # of the gravel, where the photo is too dark
PHOTO_PIXELS = 1024
PHOTO_SIDE, PHOTO_BORDER = 576, 32  # what a photo covers: the tile and a border on each side (m)


def level(outline, ground):
    """Smoothed relief (weighted local plane) of a car park and of its surroundings. ground(points): altitude."""
    x0, y0, x1, y1 = outline.bounds
    samples = grid_of_points((x0 - 1, y0 - 1, x1 + 2, y1 + 2), 2.0 if outline.area < 4000 else 3.0)
    inside = shapely.contains_xy(outline.buffer(0.6), *samples.T)
    samples = samples[inside] if inside.sum() > 5 else shapely.get_coordinates(outline)
    altitude = ground(samples)
    middle = np.median(altitude)
    origin = np.array([x0 - GRID_REACH, y0 - GRID_REACH])
    columns = int((x1 - x0 + 2 * GRID_REACH) / GRID_STEP) + 2
    rows = int((y1 - y0 + 2 * GRID_REACH) / GRID_STEP) + 2
    x, y = np.meshgrid(np.arange(columns) * GRID_STEP, np.arange(rows) * GRID_STEP)
    points = np.c_[x.ravel(), y.ravel()] + origin
    values = np.empty(len(points))
    for i in range(0, len(points), 400):
        values[i : i + 400] = _local_planes(points[i : i + 400], samples, altitude - middle) + middle
    values = np.clip(values, altitude.min() - 1.5, altitude.max() + 1.5)
    return AltitudeGrid(origin, GRID_STEP, values.reshape(rows, columns))


def _local_planes(points, samples, altitude):
    """Altitude at each point of the plane that fits the samples best, the nearest ones counting more."""
    away = points[:, None] - samples[None]
    weight = np.exp(-(away**2).sum(2) / (2 * SMOOTHING**2)) + 2e-4
    terms = np.concatenate([np.ones((*away.shape[:2], 1)), -away], 2)
    matrix = np.einsum("nsi,ns,nsj->nij", terms, weight, terms)
    matrix = matrix + np.diag([1e-9, 2.0, 2.0]) * 1e-1 * weight.sum(1)[:, None, None]
    right = np.einsum("nsi,ns,s->ni", terms, weight, altitude)
    return np.linalg.solve(matrix, right[..., None])[:, 0, 0]


class GroundPhotos:
    """Colours of the aerial photos of the tiles, read when they are needed."""

    def __init__(self, textures, tile):
        self.folder = textures / "ground"
        self.tile = tile
        self._photos = {}

    def _photo(self, cell):
        if cell not in self._photos:
            file = self.folder / f"{cell[0]}_{cell[1]}.jpg"
            photo = None
            if file.exists():
                with Image.open(file) as image:
                    photo = np.asarray(image.convert("RGB").resize((PHOTO_PIXELS, PHOTO_PIXELS), Image.BOX))
            self._photos[cell] = photo
        return self._photos[cell]

    def _pixel(self, distance):
        """Row or column of a point, from its distance to the edge of the photo (m)."""
        return int(np.clip(distance / PHOTO_SIDE * PHOTO_PIXELS, 0, PHOTO_PIXELS - 1))

    def median_colour(self, points):
        """Red, green, blue (0 to 255); black where there is no photo."""
        colours = []
        for x, y in points:
            cell = int(x // self.tile), int(y // self.tile)
            photo = self._photo(cell)
            if photo is not None:
                row = self._pixel(cell[1] * self.tile + PHOTO_SIDE - PHOTO_BORDER - y)
                colours.append(photo[row, self._pixel(x - cell[0] * self.tile + PHOTO_BORDER)])
        return np.median(np.array(colours, float), 0) if colours else np.zeros(3)


def find_surface(car_park, photos):
    """Share of gravel and light tint of the ground: the map says it, or else the colour of the photo."""
    outline = car_park.outline
    samples = grid_of_points(outline.bounds, max(1.2, np.sqrt(outline.area / 300)))
    samples = samples[shapely.contains_xy(outline, *samples.T)]
    colour = photos.median_colour(samples) if len(samples) else np.zeros(3)
    wild = not car_park.built_up and car_park.road_altitude > PLAIN
    bright = colour.sum() > 390
    warmth = (colour[0] - colour[2]) / max(colour.sum(), 1) * 3
    seen = 0.75 if wild else 0.1  # share of gravel that the photo suggests
    if bright:
        seen = float(np.clip((warmth - 0.012) / 0.045, 0, 1))
    surface = car_park.tags.get("surface")
    if surface in LOOSE:
        gravel = max(0.85, seen)
    elif surface:
        gravel = 0.5 * seen * wild + 0.12 * wild
    else:
        gravel = (0.35 + 0.65 * seen) if wild else 0.55 * seen
    car_park.gravel = float(np.clip(gravel, 0, 1))
    linear = (np.clip(colour, 1, 255) / 255) ** 2.2
    car_park.tint = np.clip(linear * 0.42, 0.1, 0.34) if bright else DEFAULT_TINT
    car_park.wild = wild
    if car_park.surveyed:
        car_park.gravel, car_park.wild = car_park.surveyed.gravel, False
