"""Signs at the entrance and at the exit of the towns and villages along the route."""

import numpy as np

from workshop.signs import panels
from workshop.signs.site import INWARD, OUTWARD, widened

NAMES = {  # as they are written on the signs
    "La Salle des Alpes": "La Salle-les-Alpes",
    "Le Péage de Vizille": "Péage-de-Vizille",
    "Le Bourg d'Oisans": "Le Bourg-d'Oisans",
    "Le Freney d'Oisans": "Le Freney-d'Oisans",
}
SIZE_OF_PLACE = {"city": 0, "town": 1, "village": 2}  # the largest first; the others come after
SMALLER = 3


def _main_place(places, kilometre):
    """Name of the largest of these places; of the nearest one, if several are of the same size."""

    def rank(place):
        return SIZE_OF_PLACE.get(place["type"], SMALLER), abs(place["km"] - kilometre)

    return min(places, key=rank)["name"]


class TownSigns:
    def __init__(self, roadside, places):
        """places: towns, villages, hamlets and passes along the route, dictionaries with a name, a type and a km."""
        self.roadside = roadside
        self.traits = roadside.traits
        self.places = places
        self.entrances = []  # (point of the axis, heading of those who enter)

    def _plant(self, name, rank, heading):
        """Entrance on one side of the road, exit on the other. heading: of those who enter."""
        self.entrances.append((rank, heading))
        atlas, two_way = self.roadside.plates.atlas, self.traits.two_way[rank]
        for leaving, towards in ((False, heading), (True, -heading)):
            if towards == OUTWARD or two_way:
                self.roadside.plant(panels.built_up_area(atlas, name, leaving), rank, towards, 1.5, 1.4)

    def _far_from_others(self, rank, distance):
        return all(abs(rank - other) * self.traits.route.step >= distance for other, _ in self.entrances)

    def _entering(self, rank, name, limits):
        """Two surveyed boundaries outrank a label that may lie on a bypass or a parallel street."""
        others = [k for k, other in limits if other == name and abs(k - rank) * self.traits.route.step >= 60]
        if others:
            return OUTWARD if np.mean(others) > rank else INWARD
        kilometre = self.traits.kilometre(rank)
        centres = {place["name"]: place["km"] for place in self.places}
        centre = next((km for other, km in centres.items() if other in name or name in other), None)
        if centre is not None and abs(centre - kilometre) > 0.12:
            return OUTWARD if centre > kilometre else INWARD
        return INWARD

    def plant_mapped(self, mapped):
        """At the town limits recorded in OpenStreetMap. mapped: [MappedSign]."""
        limits = []
        for sign in mapped:
            distance, rank = self.traits.route.axis_tree.query(sign.place)
            name = sign.tags.get("name")
            if distance <= 25 and name:
                limits.append((int(rank), NAMES.get(name, name)))
        for rank, name in sorted(limits):
            # A second sign inside the same settlement can belong to a side road.
            same = [k for k, other in limits if other == name]
            if rank in (min(same), max(same)) and self._far_from_others(rank, 60):
                self._plant(name, rank, self._entering(rank, name, limits))

    def plant_missing(self):
        """Around the stretches limited to 50 km/h and lined with houses, where nothing is recorded."""
        traits, route = self.traits, self.traits.route
        lined = route.built_up | widened(route.built_up, 41)
        slow = widened((route.speed_limit <= 50) & lined, 9)
        for start, end in route.runs(slow & traits.two_way):
            if (end - start) * route.step < 300:
                continue
            first, last = traits.kilometre(start) - 0.5, traits.kilometre(end) + 0.5
            near = [place for place in self.places if first < place["km"] < last and place["type"] != "col"]
            if not near:
                continue
            name = _main_place(near, traits.kilometre((start + end) / 2))
            for rank, heading in ((start, OUTWARD), (end - 1, INWARD)):
                if self._far_from_others(rank, 500) and 40 < rank < traits.count - 40:
                    self._plant(name, rank, heading)

    def entrances_by_heading(self):
        """heading -> points of the axis (one far away if there is none)."""
        return {
            heading: np.array([rank for rank, other in self.entrances if other == heading] or [-(10**6)])
            for heading in (OUTWARD, INWARD)
        }
