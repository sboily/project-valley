"""Reads the timetables of the bus networks (GTFS files, see download/timetables.py)."""

import csv
import io
import zipfile
from dataclasses import dataclass

from workshop.download.timetables import FOLDER

WEEKDAYS = ("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")
ADDED = "1"  # in calendar_dates.txt: the service runs on that day as well


@dataclass(frozen=True)
class Trip:
    line: str  # "6"
    calls: tuple  # of (code of the stop, minutes since midnight)


class Network:
    def __init__(self, file):
        self.archive = zipfile.ZipFile(FOLDER / file)
        self.stops = {stop["stop_id"].split(":")[-1]: stop for stop in self._table("stops")}
        self._exceptions = {}
        for row in self._table("calendar_dates"):
            self._exceptions.setdefault(row["service_id"], {})[row["date"]] = row["exception_type"]
        self._weeks = {row["service_id"]: row for row in self._table("calendar")}
        self.lines = {row["route_id"]: row["route_short_name"].split()[-1] for row in self._table("routes")}

    def _table(self, name):
        with self.archive.open(f"{name}.txt") as file:
            return list(csv.DictReader(io.TextIOWrapper(file, "utf-8-sig")))

    def _runs_on(self, service, day):
        written = day.strftime("%Y%m%d")
        if exception := self._exceptions.get(service, {}).get(written):
            return exception == ADDED
        week = self._weeks.get(service)
        return bool(week) and week["start_date"] <= written <= week["end_date"] and week[WEEKDAYS[day.weekday()]] == "1"

    def place(self, code):
        """Longitude and latitude of a stop."""
        return float(self.stops[code]["stop_lon"]), float(self.stops[code]["stop_lat"])

    def trips(self, day, calling_at):
        """Those of that day that call at one of these stops, in the order of the day."""
        lines = {
            trip["trip_id"]: self.lines[trip["route_id"]]
            for trip in self._table("trips")
            if self._runs_on(trip["service_id"], day)
        }
        calls = {}
        with self.archive.open("stop_times.txt") as file:
            for row in csv.DictReader(io.TextIOWrapper(file, "utf-8-sig")):
                if row["trip_id"] in lines:
                    hours, minutes, _ = row["departure_time"].split(":")
                    call = int(row["stop_sequence"]), row["stop_id"].split(":")[-1], int(hours) * 60 + int(minutes)
                    calls.setdefault(row["trip_id"], []).append(call)
        # the same bus may be announced twice, by the region and by its operator
        trips = {Trip(lines[trip], tuple(call[1:] for call in sorted(found))) for trip, found in calls.items()}
        near = [trip for trip in trips if any(code in calling_at for code, _ in trip.calls)]
        return sorted(near, key=lambda trip: (trip.calls[0][1], trip.line))
