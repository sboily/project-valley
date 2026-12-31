"""The "buses" step: the bus stops along the route, their timetables, and the buses that serve them, for the game
(src/buses/).

Runs after "geometry", whose meshes tell where the posts of the stops can stand. Writes

- buses.json: the lines; the stops, each with its lane, the place of the front of the bus that halts, its post and the
  corners of its yellow line, in the frame of the game; for each season, the runs of a day: rank of the line, lane, then
  for each call the rank of the stop and the time (in minutes since midnight). A run is the part of a trip that follows
  one lane: the bus that comes back makes another one;
- textures/timetables/<rank of the stop>.png: the timetable on its post (posters.py).

The timetables are those of the winter of 2026-2027: AltiGo (Communauté de communes du Briançonnais) and ZOU ! (Région
Provence-Alpes-Côte d'Azur), Licence Ouverte 2.0. AltiGo only publishes the winter: a day before the holidays, when the
ski lifts are closed, stands for the other seasons. The coaches of ZOU ! run in the same way on every ordinary weekday.
"""

import datetime
import json

import numpy as np

from workshop.buses.posters import draw_posters
from workshop.buses.stops import INWARD, OUTWARD, read_stops
from workshop.buses.timetables import Network
from workshop.paths import ASSETS
from workshop.route_file import RouteFile

FILE = ASSETS / "buses.json"
WINTER_DAY = datetime.date(2027, 1, 26)  # that of the game
# {file of the network: {season: day}}
DAYS = {
    "altigo.zip": {"winter": WINTER_DAY, "low": datetime.date(2026, 12, 8)},
    "zou_express.zip": {"winter": WINTER_DAY, "low": WINTER_DAY},
}
FEWEST_CALLS = 4  # shorter runs only cross the route
# Lines whose buses are seen on the road: name on the front of the bus towards Briançon and towards Grenoble, vehicle
LINES = {
    "6": ("Briançon", "Le Monêtier", "city_bus"),
    "55": ("Briançon", "Grenoble", "coach"),
    "76": ("Oulx", "Le Monêtier", "coach"),
}


def main():
    route = RouteFile()
    networks = {file: Network(file) for file in DAYS}
    stops = read_stops(route, networks.values())
    known = {code for stop in stops for code in stop.codes}
    trips = {
        season: [trip for file, network in networks.items() for trip in network.trips(DAYS[file][season], known)]
        for season in ("winter", "low")
    }
    runs = {season: _runs(found, stops) for season, found in trips.items()}
    posters = draw_posters(stops, {season: _calls(found, stops) for season, found in trips.items()})
    _write(route, stops, runs, posters)
    counts = ", ".join(f"{len(found)} runs in the season {season!r}" for season, found in runs.items())
    print(f"{sum(stop.post is not None for stop in stops)} bus stops, {len(posters)} timetables, {counts}")


def _halves(trip, stops):
    """The calls of a trip at our stops, first towards Grenoble, then towards Briançon: (lane, [(stop, minute)])."""
    ranks = {(code, stop.lane): rank for rank, stop in enumerate(stops) for code in stop.codes}
    # both directions are compared along the lane that leads to Briançon
    outward = {code: stops[rank].along for (code, lane), rank in ranks.items() if lane == OUTWARD}
    length = max(outward.values())
    outward |= {
        code: length - stops[rank].along
        for (code, lane), rank in ranks.items()
        if lane == INWARD and code not in outward
    }
    calls = [(code, minute) for code, minute in trip.calls if code in outward]
    if not calls:
        return
    turn = int(np.argmin([outward[code] for code, _ in calls]))
    for lane, half in ((INWARD, calls[: turn + 1]), (OUTWARD, calls[turn:])):
        found = []
        for code, minute in half:
            rank = ranks.get((code, lane))
            if rank is not None and (not found or stops[rank].along > stops[found[-1][0]].along):
                found.append((rank, minute))
        yield lane, found


def _runs(trips, stops):
    names = list(LINES)
    runs = []
    for trip in trips:
        if trip.line in LINES:
            for lane, calls in _halves(trip, stops):
                run = (names.index(trip.line), lane, calls)
                if len(calls) >= FEWEST_CALLS and run not in runs:  # some trips are written twice
                    runs.append(run)
    return sorted(runs, key=lambda run: run[2][0][1])


def _calls(trips, stops):
    """{(rank of the stop, line): [minutes]}, for the posters."""
    calls = {}
    for trip in trips:
        for _, half in _halves(trip, stops):
            for rank, minute in half:
                calls.setdefault((rank, trip.line), set()).add(minute)
    return {key: sorted(minutes) for key, minutes in calls.items()}


def _write(route, stops, runs, posters):
    def in_game(place):
        east, north, altitude = place
        return [round(east - route.origin_east, 2), round(altitude, 2), round(route.origin_north - north, 2)]

    content = {
        "lines": [
            {"number": number, "ends": [outward, inward], "vehicle": vehicle}
            for number, (outward, inward, vehicle) in LINES.items()
        ],
        "stops": [
            {
                "name": stop.name,
                "lane": stop.lane,
                "place": [round(value, 2) for value in stop.place],
                "aside": round(stop.aside, 2),
                **({"post": in_game(stop.post), "heading": round(stop.heading, 1)} if stop.post else {}),
                **({"zigzag": [in_game(corner) for corner in stop.zigzag]} if stop.zigzag else {}),
                **({"timetable": True} if rank in posters else {}),
            }
            for rank, stop in enumerate(stops)
        ],
        "runs": {
            season: [[line, lane, *(value for call in calls for value in call)] for line, lane, calls in found]
            for season, found in runs.items()
        },
    }
    FILE.write_text(json.dumps(content, ensure_ascii=False, separators=(",", ":")), encoding="utf8")
