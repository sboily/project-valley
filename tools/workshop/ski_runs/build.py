"""The "ski-runs" step: the runs of the valley of Serre Chevalier and the routes of the skiers, for the game
(src/world/ski_runs/).

Reads data/ski_runs.json and the survey of the mountains. Also cuts the trees in the way. Writes:

- ski_runs.json: the routes and the snow guns, in the frame of the game: x to the east, y up, z to the south;
- ski_runs.bin: the borders of all the routes, eight 32-bit numbers per point: x, y and z of the left one, from the
  origin of the route, and what the run is like; x, y and z of the right one, and how much higher the ground is
  halfway than a straight line. What it is like: its level (0 to 3), plus 4 where the snow is groomed, or 8 where it is
  and another route already goes there;
- ski_runs.png: where the snow is groomed.
"""

import json

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.paths import ASSETS
from workshop.route_file import RouteFile
from workshop.shapes.polylines import runs
from workshop.ski_lifts import ground
from workshop.ski_runs import picture
from workshop.ski_runs.borders import PACE, between_borders
from workshop.ski_runs.clearing import clear
from workshop.ski_runs.routes import chain
from workshop.ski_runs.survey import DOWNHILL, read_survey

FILE, BORDERS, PICTURE = (ASSETS / f"ski_runs.{kind}" for kind in ("json", "bin", "png"))
STEP = 20  # rounding of the places, per metre
ABOVE = 0.0004, 0.9  # the ground of the game is simpler, the further from the road: raised by this share, at most (m)
GROOMED = 4  # added to the level of a run
ON_A_RUN = 60  # a snow gun further than this from any run has been left behind (m)


def main():
    survey, road = read_survey(), cKDTree(RouteFile().plan)
    areas = shapely.STRtree(survey.areas)
    routes = [route for pieces in chain(survey.ways) for route in between_borders(pieces, areas)]
    zones = survey.areas + [zone for route in routes for zone in _groomed_zones(route)]
    described, points, first = [], [], 0
    for route in routes:
        origin, borders = _borders(route, road)
        described.append(_describe(route, origin, borders, first))
        points.append(borders)
        first += len(borders)
    BORDERS.write_bytes(np.vstack(points).astype("<f4").tobytes())
    guns = _snow_guns(survey.snow_guns, routes)
    content = dict(pace=PACE, frame=picture.draw(PICTURE, zones), routes=described, snow_guns=guns)
    FILE.write_text(json.dumps(content, separators=(",", ":")))
    lengths = {
        kind: sum(len(r.level) for r in routes if r.kind == kind) * PACE / 1000 for kind in {r.kind for r in routes}
    }
    print(f"{len(routes)} routes:", ", ".join(f"{length:.0f} km {kind}" for kind, length in lengths.items()), end=", ")
    print(f"{len(content['snow_guns'])} snow guns, {clear(zones)} trees and bushes cut")


def _groomed_zones(route):
    """Outlines of the groomed parts, in short pieces: a route may cross itself."""
    for first, last in runs(route.groomed):
        for k in range(first, last - 1):
            quad = shapely.Polygon([route.left[k], route.left[k + 1], route.right[k + 1], route.right[k]])
            yield quad if quad.is_valid else quad.convex_hull


def _borders(route, road):
    """The origin of a route in the game, and its rows of eight numbers."""
    share, most = ABOVE
    left, right = (
        np.c_[side, height + np.minimum(road.query(side)[0] * share, most)]
        for side, height in zip((route.left, route.right), route.heights.T, strict=True)
    )
    origin = left[0].round()
    left, right = ((_in_game(side - origin) * STEP).round() / STEP for side in (left, right))
    looks = route.level + GROOMED * route.groomed * (1 + route.again)
    return _in_game(origin - (ORIGIN_EAST, ORIGIN_NORTH, 0)), np.c_[left, looks, right, route.hump]


def _describe(route, origin, borders, first):
    places = np.vstack([borders[:, :3], borders[:, 4:7]])
    return dict(
        kind=route.kind,
        origin=origin.tolist(),
        first=first,
        points=len(borders),
        lowest=np.floor(places.min(0)).tolist(),
        highest=np.ceil(places.max(0)).tolist(),
    )


def _snow_guns(places, routes):
    """x, y, z in the game and the angle of each one, turned towards the nearest downhill run."""
    altitude = ground.altitude(places)
    middle = np.vstack([(route.left + route.right) / 2 for route in routes if route.kind == DOWNHILL])
    distance, nearest = cKDTree(middle).query(places)
    kept = np.isfinite(altitude) & (distance < ON_A_RUN)
    towards = middle[nearest] - places
    turn = np.arctan2(towards[:, 0], -towards[:, 1])
    spots = _in_game(np.c_[places, altitude] - (ORIGIN_EAST, ORIGIN_NORTH, 0))
    return np.c_[spots, turn][kept].round(2).tolist()


def _in_game(places):
    """From x, y, altitude."""
    x, y, z = np.moveaxis(np.asarray(places, float), -1, 0)
    return np.stack([x, z, -y], -1)


if __name__ == "__main__":
    main()
