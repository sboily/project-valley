"""Survey of the places modelled building by building (workshop/village): one folder of data/ each.

- buildings.json: outlines from BD TOPO;
- laser.npz: altitude of the ground and of the roofs every 50 cm, from the laser survey (LiDAR HD);
- roofs.npz: tint of each roof on the aerial photo;
- walls.json: ramparts and retaining walls of OpenStreetMap, only for a fortified town.
"""

import json
from typing import NamedTuple

import numpy as np
import shapely

from workshop.download import client, ign
from workshop.download.corridor import Area, to_degrees, to_lambert93
from workshop.download.files import whole_file
from workshop.paths import DATA

SIDE = 512  # of one request (m)
LASER_PIXELS, PHOTO_PIXELS = 2, 5  # per metre
SHADOW = 45  # percentage of the pixels of a roof considered to be in the shade
FEWEST_PIXELS = 20  # of a roof whose tint can be judged


class Zone(NamedTuple):
    name: str
    area: Area
    base: float  # altitude from which the laser survey counts (m)
    fortified: bool = False

    def squares(self):
        """Rank of each square, from the south-west corner."""
        columns = range((self.area.east - self.area.west) // SIDE)
        rows = range((self.area.north - self.area.south) // SIDE)
        return [(column, row) for column in columns for row in rows]

    def square(self, column, row):
        west, south = self.area.west + column * SIDE, self.area.south + row * SIDE
        return Area(west, south, west + SIDE, south + SIDE)

    def mosaic(self, pixels, bands, kind):
        """Empty picture of the whole zone, `pixels` per metre."""
        width, height = self.area.east - self.area.west, self.area.north - self.area.south
        return np.zeros((height * pixels, width * pixels, *bands), kind)

    def place(self, column, row, pixels):
        """Where a square goes in the mosaic, whose first row is in the north."""
        rows = (self.area.north - self.area.south) // SIDE
        side = SIDE * pixels
        return np.s_[(rows - 1 - row) * side : (rows - row) * side, column * side : (column + 1) * side]


ZONES = [
    Zone("monetier", Area(975392, 6435840, 977952, 6437888), 1500.0),
    Zone("bourg", Area(937280, 6444928, 938304, 6445952), 700.0),
    # from Le Monêtier to Briançon: each one shares a strip of 24 m with the next one, see EDGE in village/area.py
    Zone("guibertes", Area(977928, 6434500, 979464, 6436548), 1500.0),
    Zone("serre_barbin", Area(979440, 6434724, 979952, 6435748), 1500.0),
    Zone("villeneuve", Area(979440, 6432700, 982000, 6434748), 1500.0),
    Zone("chantemerle", Area(981976, 6431700, 983512, 6433748), 1500.0),
    Zone("saint_chaffrey", Area(983488, 6429672, 986560, 6432744), 1500.0),
    Zone("sainte_catherine", Area(986112, 6426136, 988160, 6428184), 1200.0),
    Zone("briancon", Area(986112, 6428160, 988160, 6429696), 1300.0, fortified=True),
    # the hamlets of Le Monêtier on the way down from the Lautaret: Le Lauzet and Les Boussardes, then Le Casset
    Zone("lauzet", Area(972288, 6440000, 973824, 6441536), 1700.0),
    Zone("casset", Area(973900, 6437532, 974924, 6438556), 1600.0),
]
WALLS = client.Overpass((client.MAIN, client.KUMI, client.PRIVATE_COFFEE), attempts=8, timeout=60, pause=3)
KINDS_OF_WALLS = "city_wall|retaining_wall|wall"


def _buildings(zone, file):
    found = ign.objects("BDTOPO_V3:batiment", zone.area)
    with whole_file(file) as out:
        out.write(json.dumps(dict(type="FeatureCollection", features=found), ensure_ascii=False).encode())
    print(zone.name, len(found), "buildings", flush=True)


def _laser_survey(zone, file):
    layers = dict(ground=ign.GROUND, surface=ign.TOPS)
    mosaics = {name: zone.mosaic(LASER_PIXELS, (), "i2") for name in layers}

    def survey(task):
        name, square = task
        altitude = ign.grid(layers[name], zone.square(*square), LASER_PIXELS * SIDE, LASER_PIXELS * SIDE)
        centimetres = np.clip(np.round((altitude - zone.base) * 100), -32768, 32767)
        mosaics[name][zone.place(*square, LASER_PIXELS)] = centimetres

    client.in_parallel(survey, [(name, square) for square in zone.squares() for name in layers])
    with whole_file(file) as out:
        np.savez_compressed(out, x0=zone.area.west, y1=zone.area.north, z0=zone.base, **mosaics)
    print(zone.name, "laser survey", flush=True)


def _aerial_photo(zone):
    whole = zone.mosaic(PHOTO_PIXELS, (3,), "u1")

    def take(square):
        picture = ign.photo(zone.square(*square), PHOTO_PIXELS * SIDE, PHOTO_PIXELS * SIDE)
        whole[zone.place(*square, PHOTO_PIXELS)] = np.asarray(picture.convert("RGB"))

    client.in_parallel(take, zone.squares())
    return whole


def _tint(outline, photo, zone):
    """Linear colour of the sunlit part of a roof, or None if too little of it is seen."""
    without_edges = outline.buffer(-0.6)
    seen = without_edges if without_edges.area > 4 else outline
    west, south, east, north = seen.bounds
    step = 1 / PHOTO_PIXELS
    x, y = np.meshgrid(np.arange(west, east, step) + step / 2, np.arange(south, north, step) + step / 2)
    within = shapely.contains_xy(seen, x, y)
    column = ((x[within] - zone.area.west) * PHOTO_PIXELS).astype(int)
    row = ((zone.area.north - y[within]) * PHOTO_PIXELS).astype(int)
    known = (row >= 0) & (column >= 0) & (row < photo.shape[0]) & (column < photo.shape[1])
    if known.sum() < FEWEST_PIXELS:
        return None
    colour = photo[row[known], column[known]] / 255.0
    lightness = colour.mean(1)
    colour = colour[lightness >= np.percentile(lightness, SHADOW)]
    return np.median(np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4), 0)


def _roof_tints(zone, buildings, file):
    photo = _aerial_photo(zone)
    names, tints = [], []
    for building in json.loads(buildings.read_text())["features"]:
        ring = building["geometry"]["coordinates"][0][0]
        tint = _tint(shapely.Polygon(np.array(ring)[:, :2]).buffer(0), photo, zone)
        if tint is not None:
            names.append(building["properties"]["cleabs"])
            tints.append(tint)
    with whole_file(file) as out:
        np.savez(out, key=np.array(names), tint=np.array(tints))
    print(zone.name, len(names), "roofs", flush=True)


def _walls(zone, file):
    west, south, east, north = zone.area
    longitudes, latitudes = to_degrees(np.array([west, east]), np.array([south, north]))
    box = f"{latitudes[0]:.5f},{longitudes[0]:.5f},{latitudes[1]:.5f},{longitudes[1]:.5f}"
    answer = WALLS.ask(f'[out:json][timeout:50][bbox:{box}];way[barrier~"^({KINDS_OF_WALLS})$"];out geom;')
    if answer is None:
        raise client.DownloadError(f"Overpass: no walls for {zone.name}")
    walls = []
    for way in answer.json()["elements"]:
        line = to_lambert93([p["lon"] for p in way["geometry"]], [p["lat"] for p in way["geometry"]])
        walls.append(dict(id=way["id"], tags=way["tags"], line=np.round(line, 2).tolist()))
    with whole_file(file) as out:
        out.write(json.dumps(walls, ensure_ascii=False).encode())
    print(zone.name, len(walls), "walls", flush=True)


def survey_villages():
    for zone in ZONES:
        folder = DATA / zone.name
        if zone.fortified and not (folder / "walls.json").exists():
            _walls(zone, folder / "walls.json")
        buildings, laser, roofs = folder / "buildings.json", folder / "laser.npz", folder / "roofs.npz"
        if not buildings.exists():
            _buildings(zone, buildings)
        if not laser.exists():
            _laser_survey(zone, laser)
        if not roofs.exists():
            _roof_tints(zone, buildings, roofs)
