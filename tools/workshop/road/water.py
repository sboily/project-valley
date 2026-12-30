"""Rivers, lakes and streams around the route, from IGN's BD TOPO and the laser survey.

The rivers and the lakes are surfaces, dug into the relief; the streams are lines, brought back to the bottom of their
valley.
"""

from dataclasses import dataclass

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d, median_filter, minimum_filter

from workshop.road.topography import read_features
from workshop.shapes.polygons import polygons_of
from workshop.shapes.polylines import resample, runs, smoothed, tangents, to_the_left

STREAM_REACH = 300.0  # from the route (m)
STREAM_STEP = 3.0  # spacing along the streams (m)
PIXEL = 2  # of the relief (m)
WINDOW = 400  # pixels: a tile of the relief and part of its neighbours
BORDER = 72  # pixels around the tile in this window
OVERLAP = 8  # pixels that each tile of the relief shares with its neighbours, on each side
TILE_PIXELS = 256
FAR_FROM_WATER = 99.0  # stands for "no water nearby" (m)


@dataclass
class StreamAxis:
    """A permanent stream as BD TOPO draws it."""

    points: np.ndarray
    full_width: float
    canal: bool


@dataclass
class Stream:
    """A stretch of open-air stream, one value every STREAM_STEP metres."""

    points: np.ndarray
    altitude: np.ndarray
    left: np.ndarray  # unit vectors towards the left
    tangent: np.ndarray
    half_width: np.ndarray


# ---------------------------------------------------------------- reading
def _water_surfaces():
    """Attributes and polygon of each surface of water."""
    for attributes, geometry in read_features("surface_hydrographique"):
        yield attributes, shapely.make_valid(shapely.force_2d(shapely.geometry.shape(geometry)))


def _shown(attributes, surface):
    """Neither covered, nor a storm basin, nor a mere pool."""
    nature = attributes.get("nature", "")
    return not (
        attributes.get("position_par_rapport_au_sol", "0") != "0"
        or "orage" in nature
        or (attributes.get("persistance") == "Intermittent" and surface.area < 5000)
        or (nature.startswith("Réservoir") and surface.area < 300)
    )


def read_water(relief, tile):
    """Surface of the rivers and lakes, flow axes (lines in the direction of the current) and permanent streams.

    tile: side of the tiles of the relief (m).
    """
    zone = shapely.union_all([shapely.box(i * tile, j * tile, (i + 1) * tile, (j + 1) * tile) for i, j in relief.tiles])
    shapely.prepare(zone)
    surfaces, axes, streams = [], [], []
    for attributes, surface in _water_surfaces():
        if _shown(attributes, surface) and zone.intersects(surface):
            surfaces += polygons_of(surface)
    for attributes, geometry in read_features("troncon_hydrographique"):
        points = np.array(geometry["coordinates"], float)
        if attributes.get("sens_de_l_ecoulement") == "Sens inverse":
            points = points[::-1]
        if len(points) < 2 or not zone.intersects(shapely.LineString(points[:, :2])):
            continue
        nature = attributes.get("nature", "")
        open_air = attributes.get("position_par_rapport_au_sol", "0") == "0" and "onduit" not in nature
        if attributes.get("fictif"):
            axes.append(points)
        elif attributes.get("persistance") == "Permanent" and open_air:
            full_width = 6.0 if attributes.get("classe_de_largeur") == "Entre 5 et 15 m" else 1.9
            streams.append(StreamAxis(points, full_width, "anal" in nature))
    return shapely.union_all(surfaces), axes, streams


def read_lakes(water, relief):
    """Lakes and reservoirs, perfectly flat: [(polygon, altitude)].

    The relief surveyed right next to a dam is misleading: only the surfaces that are really level are kept.
    """
    lakes = []
    rng = np.random.default_rng(3)
    for attributes, surface in _water_surfaces():
        if not any(word in attributes.get("nature", "") for word in ("Lac", "Retenue", "Mare", "Réservoir")):
            continue
        for lake in polygons_of(shapely.intersection(surface, water)):
            if lake.area < 200:
                continue
            x0, y0, x1, y1 = lake.bounds
            points = rng.uniform((x0, y0), (x1, y1), (6000, 2))
            shapely.prepare(lake)
            points = points[shapely.contains_xy(lake, *points.T)]
            if len(points) < 20:
                continue
            altitude = relief(points[:, 0], points[:, 1])
            level = float(np.median(altitude))
            if np.mean(np.abs(altitude - level) < 0.6) > 0.6:
                lakes.append((lake, level))
    return lakes


# ---------------------------------------------------------------- river beds
class _Window:
    """A tile of the relief with a margin of 144 m, as an image (first row to the north)."""

    def __init__(self, relief, name, tile):
        (i, j), rank = name, relief.rank[name]
        self.west, self.north = i * tile - PIXEL * BORDER, (j + 1) * tile + PIXEL * BORDER
        self.box = shapely.box(self.west, self.north - PIXEL * WINDOW, self.west + PIXEL * WINDOW, self.north)
        ground = np.full((WINDOW, WINDOW), np.nan)
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                neighbour = relief.rank.get((i + di, j + dj))
                if neighbour is not None:
                    self._paste(ground, relief.ground[neighbour], BORDER - TILE_PIXELS * dj, BORDER + TILE_PIXELS * di)
        whole = slice(BORDER - OVERLAP, BORDER + TILE_PIXELS + OVERLAP)
        ground[whole, whole] = relief.ground[rank]
        self.tile_part = (whole, whole)
        self.unknown = np.isnan(ground)
        self.ground = np.where(self.unknown, 1e5, ground)

    @staticmethod
    def _paste(ground, neighbour, y, x):
        rows = slice(max(y, 0), min(y + TILE_PIXELS, WINDOW))
        columns = slice(max(x, 0), min(x + TILE_PIXELS, WINDOW))
        inner = neighbour[OVERLAP : OVERLAP + TILE_PIXELS, OVERLAP : OVERLAP + TILE_PIXELS]
        ground[rows, columns] = inner[rows.start - y : rows.stop - y, columns.start - x : columns.stop - x]

    def mask(self, polygons):
        """The pixels that these polygons cover."""
        image = Image.new("1", (WINDOW, WINDOW))
        draw = ImageDraw.Draw(image)
        for polygon in polygons:
            for ring, fill in [(polygon.exterior, 1), *((hole, 0) for hole in polygon.interiors)]:
                pixels = [((x - self.west) / PIXEL, (self.north - y) / PIXEL) for x, y in np.asarray(ring.coords)]
                draw.polygon(pixels, fill=fill)
        return np.array(image)


def _dig_tile(window, rivers, lakes):
    """New relief of a tile, altitude of its water (NaN away from the water), and distance to it (0 inside)."""
    wet = window.mask(rivers) & ~window.unknown
    share = gaussian_filter(wet.astype(float), 6)
    lowest = minimum_filter(window.ground, 5)
    level = gaussian_filter(np.where(wet, lowest, 0), 6) / np.maximum(share, 1e-9)
    inside = distance_transform_edt(wet) * PIXEL - distance_transform_edt(~wet) * PIXEL  # distance to the bank (m)
    for lake, altitude in lakes:
        if lake.intersects(window.box):
            still = window.mask([lake]) & wet
            near = (distance_transform_edt(~still) * PIXEL < 16) & (still | ~wet)
            level[near], share[near] = altitude, 1
    bed = level - np.clip(0.12 + 0.4 * inside, 0, 1.7)
    bank = np.where(inside > -5, np.maximum(window.ground, level + 0.1 - 0.04 * inside), window.ground)
    ground = np.where(inside > 0, bed, bank)
    part = window.tile_part
    known = share[part] > 1e-4
    inside = inside[part]
    water = np.where(known & (inside > -14), level[part], np.nan)
    return known, ground[part], water, np.maximum(-inside, 0)


def dig_river_beds(relief, surface, tile, lakes=()):
    """Carves the river beds into the relief, tile by tile; computes the smooth altitude of the water, relief.water, and
    the distance to it, relief.shore.
    """
    rivers = np.array(polygons_of(surface), object)
    tree = shapely.STRtree(rivers)
    relief.water = np.full_like(relief.ground, np.nan)
    relief.shore = np.full_like(relief.ground, FAR_FROM_WATER)
    dug = {}
    for i, j in relief.tiles:
        rank = relief.rank[(i, j)]
        around = shapely.box(i * tile - 16, j * tile - 16, (i + 1) * tile + 16, (j + 1) * tile + 16)
        if len(tree.query(around, "intersects")):
            window = _Window(relief, (i, j), tile)
            known, ground, water, shore = _dig_tile(window, rivers[tree.query(window.box, "intersects")], lakes)
            dug[rank] = np.where(known, ground, relief.ground[rank])
            relief.water[rank] = water
            relief.shore[rank] = np.where(known, shore, FAR_FROM_WATER)
    for rank, ground in dug.items():  # at the end only: each window reads the survey of its neighbours
        relief.ground[rank] = ground


# ---------------------------------------------------------------- streams
def _beside(relief, points, left, offset):
    """Altitude of the ground `offset` metres to the left of the line."""
    return relief(points[:, 0] + left[:, 0] * offset, points[:, 1] + left[:, 1] * offset)


def _to_the_valley_bottom(points, relief, canal):
    """Moves the line sideways to the lowest place nearby: BD TOPO is a few metres off."""
    left = to_the_left(tangents(points))
    offsets = np.arange(-3, 3.1, 1.0) if canal else np.arange(-9, 9.1, 1.0)
    across = np.stack([_beside(relief, points, left, offset) for offset in offsets], 1)
    lowest = offsets[(across + 0.03 * np.abs(offsets)).argmin(1)]
    lowest = gaussian_filter1d(median_filter(lowest, 7, mode="nearest"), 2)
    return smoothed(points + left * lowest[:, None], 1.2)


def trace_streams(axes, relief, route, water, roads):
    """Streams brought back to the bottom of the valley: the water always flows down, and passes under the roads.

    water: surface of the rivers and lakes, where the streams end.
    """
    streams = []
    shapely.prepare(water)
    shapely.prepare(roads)
    for axis in axes:
        points = resample(axis.points[:, :2], STREAM_STEP)
        distance = route.axis_tree.query(points)[0]
        if distance.min() > STREAM_REACH or len(points) < 6:
            continue
        points = _to_the_valley_bottom(points, relief, axis.canal)
        tangent = tangents(points)
        left = to_the_left(tangent)
        ground = np.min([_beside(relief, points, left, offset) for offset in (-1, 0, 1)], axis=0)
        falling = np.minimum.accumulate(gaussian_filter1d(ground, 1.5, mode="nearest"))
        altitude = gaussian_filter1d(falling, 1.5) + 0.05
        open_air = (
            (ground - altitude < 1.3)
            & (distance < STREAM_REACH + 20)
            & ~shapely.contains_xy(water, *points.T)
            & ~shapely.contains_xy(roads, *points.T)
        )
        for i, j in runs(open_air):
            if j - i >= 5:
                irregular = 1 + 0.25 * np.sin(np.arange(i, j) * 0.7) * (not axis.canal)
                half_width = axis.full_width / 2 * irregular
                streams.append(Stream(points[i:j], altitude[i:j], left[i:j], tangent[i:j], half_width))
    return streams
