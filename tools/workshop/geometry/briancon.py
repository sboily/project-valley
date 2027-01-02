"""Street furniture and the station shuttle. All positions are in Lambert-93 until written to route.json."""

import csv
import json
from itertools import pairwise
from zipfile import ZipFile

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d, maximum_filter1d
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

from workshop.download.briancon import SHOPS
from workshop.download.corridor import to_lambert93
from workshop.download.timetables import FOLDER
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH
from workshop.road import briancon_parking
from workshop.shapes.polylines import distances_along

# Signs describe the business at this address, without reproducing brands or logos.
TRADES = {
    "bakery": "BOULANGERIE",
    "pastry": "PÂTISSERIE",
    "confectionery": "CONFISERIE",
    "butcher": "BOUCHERIE",
    "cheese": "FROMAGERIE",
    "deli": "ÉPICERIE FINE",
    "convenience": "ÉPICERIE",
    "supermarket": "SUPERMARCHÉ",
    "greengrocer": "PRIMEUR",
    "wine": "CAVE",
    "alcohol": "CAVE",
    "restaurant": "RESTAURANT",
    "cafe": "CAFÉ",
    "bar": "BAR",
    "fast_food": "SNACK",
    "chocolate": "CHOCOLATERIE",
    "ice_cream": "GLACIER",
    "bicycle": "CYCLES",
    "sports": "SPORTS",
    "outdoor": "MONTAGNE",
    "ski": "SKI",
    "gift": "SOUVENIRS",
    "clothes": "PRÊT-À-PORTER",
    "shoes": "CHAUSSURES",
    "jewelry": "BIJOUTERIE",
    "beauty": "INSTITUT",
    "hairdresser": "COIFFURE",
    "cosmetics": "PARFUMERIE",
    "perfumery": "PARFUMERIE",
    "florist": "FLEURISTE",
    "books": "LIBRAIRIE",
    "newsagent": "PRESSE",
    "tobacco": "TABAC",
    "art": "GALERIE",
    "optician": "OPTIQUE",
    "pharmacy": "PHARMACIE",
    "bank": "BANQUE",
    "post_office": "LA POSTE",
    "cinema": "CINÉMA",
    "hotel": "HÔTEL",
    "car_repair": "GARAGE",
    "car": "AUTOMOBILES",
    "laundry": "LAVERIE",
    "mobile_phone": "TÉLÉPHONIE",
    "furniture": "MOBILIER",
    "hardware": "QUINCAILLERIE",
    "toys": "JOUETS",
    "stationery": "PAPETERIE",
}
# Waypoints at junctions, in order of travel. Street directions and the circles come from the road graph.
LOOP = [
    (986773, 6427789),
    (986765, 6427740),
    (986798, 6428079),
    (986764, 6428495),
    (986833, 6428547),
    (986820, 6428536),
    (986764, 6428495),
    (986798, 6428079),
    (986773, 6427789),
]


def _game(xy, altitude):
    return [round(float(xy[0] - ORIGIN_EAST), 2), round(float(altitude), 2), round(float(ORIGIN_NORTH - xy[1]), 2)]


def _fronts(houses):
    """Eligible shop fronts, with their normal pointing out into the street."""
    for rank, house in enumerate(houses):
        if house.footprint.area < 32 or (house.topo.get("hauteur") or 10) < 3.2:
            continue
        outline = shapely.orient_polygons(house.moved_footprint)
        for a, b in pairwise(np.array(outline.exterior.coords)):
            length = np.linalg.norm(b - a)
            if length >= 3.2:
                yield (a + b) / 2, (b - a) / length, length, rank


def _businesses():
    for element in json.loads(SHOPS.read_text())["elements"]:
        tags = element["tags"]
        title = TRADES.get(tags.get("shop") or tags.get("amenity") or tags.get("tourism"))
        if title:
            point = element.get("center", element)
            yield to_lambert93([point["lon"]], [point["lat"]])[0], title


def _shops(houses, roads, soil):
    centre, axis, lengths, ranks = map(np.array, zip(*_fronts(houses), strict=True))
    tree = cKDTree(centre)
    facades = shapely.STRtree([house.moved_footprint for house in houses])
    normal = np.c_[axis[:, 1], -axis[:, 0]]
    used = []
    for spot, title in _businesses():
        distance, indices = tree.query(spot, k=24, distance_upper_bound=24)
        options = []
        for d, i in zip(distance, indices, strict=True):
            if not np.isfinite(d):
                break
            face = centre[i]
            outside = normal[i]
            road = roads.geometries[roads.nearest(shapely.Point(face + outside * 5))]
            towards = np.array(road.interpolate(road.project(shapely.Point(face))).coords[0]) - face
            if towards @ outside < np.linalg.norm(towards) * 0.42:
                continue
            if len(facades.query(shapely.Point(face + outside * 1.1), "dwithin", distance=0.95)):
                continue
            width = min(9.4, lengths[i] - 0.36)
            if any(np.linalg.norm(face - p) < (width + w) / 2 + 0.25 for p, w in used):
                continue
            options.append((d + 0.54 * np.linalg.norm(towards), i, width))
        if not options:
            continue
        _, i, width = min(options)
        face = centre[i]
        used.append((face, width))
        base = soil(*(face + normal[i] * 0.55)[:, None])[0]
        house = houses[ranks[i]]
        house.shop_fronts.append((face - house.recess, base + 3.35))
        yield [_game(face, base), normal[i].round(5).tolist(), round(float(width), 2), title]


def _stops():
    with ZipFile(FOLDER / "altigo.zip") as source:
        rows = csv.DictReader(source.read("stops.txt").decode("utf-8-sig").splitlines())
        for row in rows:
            name = row["stop_name"]
            if row["location_type"] == "1" or not name.startswith("BRIANCON-"):
                continue
            place = to_lambert93([float(row["stop_lon"])], [float(row["stop_lat"])])[0]
            if 6426000 < place[1] < 6428980 and row["stop_id"] not in ("100", "101"):
                yield place, name.split("-", 1)[1].strip().split("-")[0].strip().removeprefix("CENTRE COMMERCIAL ")


def _posts(streets, houses, soil):
    wide = [s for s in streets if not s.roundabout and s.half_width >= 1.55]
    roads = shapely.STRtree([shapely.LineString(s.points[:, :2]) for s in wide])
    walls = shapely.STRtree([h.moved_footprint for h in houses])
    taken = []
    for place, name in _stops():
        p = shapely.Point(place)
        i = roads.nearest(p)
        road = roads.geometries[i]
        if road.distance(p) > 17 or road.length < 10:
            continue
        # Leave room for the give-way sign and the pedestrian crossing on entry to a roundabout.
        margin = min(12, road.length / 2)
        at = np.clip(road.project(p), margin, road.length - margin)
        if name == "RUE MORAND" and wide[i].name == "Avenue du Général de Gaulle":
            # Keep the shelter clear of the crossing and the end of the parking row.
            at = road.project(shapely.Point(986792, 6428120))
        along = np.diff(shapely.get_coordinates([road.interpolate(at + q) for q in (-1, 1)]), axis=0)[0]
        normal = np.array([-along[1], along[0]]) / np.linalg.norm(along)
        centre = np.array(road.interpolate(at).coords[0])
        if (place - centre) @ normal > 0:
            normal = -normal
        foot = centre - normal * (wide[i].half_width + 0.68)
        point = shapely.Point(foot)
        if any(np.linalg.norm(q - foot) < 7 for q in taken) or len(walls.query(point, "dwithin", distance=0.36)):
            continue
        if any(
            roads.geometries[k].distance(point) < wide[k].half_width + 0.3
            for k in roads.query(point, "dwithin", distance=7)
        ):
            continue
        taken.append(foot)
        shelter = not len(walls.query(shapely.Point(foot - normal), "dwithin", distance=2.2))
        yield [_game(foot, soil(*foot[:, None])[0]), normal.round(5).tolist(), name, shelter]


def _path(streets):
    """Route by common nodes, including where fitting a ring has shifted its mouth a little."""
    nodes = {}
    links = {}
    for s in streets:
        a, b = [nodes.setdefault(k, len(nodes)) for k in (s.start, s.end)]
        length = distances_along(s.points[:, :2])[-1]
        # Use the one-way drop-off lane on arrival, leave the through lane clear.
        cost = length * (4 if not s.one_way and s.half_width < 2.6 else 1)
        if s.one_way and np.linalg.norm(s.points[0, :2] - LOOP[0]) < 2:
            cost *= 0.5
        links[a, b] = (cost, s, 1)
        if not s.one_way:
            links[b, a] = (cost, s, -1)
    graph = csr_matrix(([v[0] for v in links.values()], np.array(list(links)).T), shape=(len(nodes), len(nodes)))
    points = np.zeros((len(nodes), 2))
    for s in streets:
        points[[nodes[s.start], nodes[s.end]]] = s.points[[0, -1], :2]
    turns = cKDTree(points).query(LOOP)[1]
    for a, b in pairwise(turns):
        _, prev = dijkstra(graph, indices=a, return_predecessors=True)
        leg = []
        while b != a:
            if prev[b] < 0:
                raise ValueError(f"No public street for station shuttle to {points[b]}")
            _, s, d = links[prev[b], b]
            leg.append((s, d))
            b = prev[b]
        yield from reversed(leg)


def _lane(streets):
    rows = []
    for s, d in _path(streets):
        inset = 0 if s.one_way else min(1.63, max(s.half_width - 1.42, 0))
        centre = s.points[:, :2] - s.left * inset * d
        rows.extend(np.c_[centre, s.altitude][::d][:-1])
    path = np.array([*rows, rows[0]])
    along = distances_along(path[:, :2])
    samples = np.linspace(0, along[-1], round(along[-1]), endpoint=False)
    lane = np.stack([np.interp(samples, along, column) for column in path.T], 1)
    return gaussian_filter1d(lane, 2.4, axis=0, mode="wrap")


def _clear_kerbs(lane, paving, splitters):
    """Give the shuttle room to turn past the tips of the traffic islands."""
    edges = [*shapely.get_parts(paving.pavements), *(i for i, _ in paving.islands), *splitters]
    tree = shapely.STRtree(edges)
    path = lane[:, :2]
    samples = shapely.points(path)
    pairs = tree.query(samples, "dwithin", distance=1.35)
    if not pairs.size:
        return
    i, j = pairs
    across = np.roll(path, -2, axis=0) - np.roll(path, 2, axis=0)
    across = np.c_[across[:, 1], -across[:, 0]] / np.linalg.norm(across, axis=1)[:, None]
    nearest = shapely.shortest_line(samples[i], tree.geometries[j])
    offset = shapely.get_coordinates(shapely.get_point(nearest, -1)) - path[i]
    side = (across[i] * offset).sum(1)
    clearance = 1.35 - np.linalg.norm(offset, axis=1)
    # Start steering before reaching the island and unwind over several metres.
    shift = np.zeros(len(path))
    for sign in (-1, 1):
        need = np.zeros(len(path))
        np.maximum.at(need, i, np.where(side * sign < 0, clearance, 0))
        shift += sign * maximum_filter1d(need, 7, mode="wrap")
    path += across * gaussian_filter1d(shift, 2.4, mode="wrap")[:, None]


def _station_road(route, paving):
    rows = briancon_parking.station(route)
    if not rows:
        return {}
    walls = []
    for axis, points in briancon_parking.boundaries(rows[0]):
        height = paving.laid(axis, route.street_height(*axis.T))
        walls.append([_game(p, h) for p, h in zip(points, height, strict=True)])
    return dict(walls=walls, parking=[row.furnish(route, paving) for row in rows])


def describe(route, villages, paving):
    areas = [area for area in villages.areas if area.name in ("briancon", "sainte_catherine")]
    houses = [h for area in areas for h in area.houses]
    streets = [
        s
        for s in route.streets
        if not s.private and 984400 < s.points[0, 0] < 989200 and 6425700 < s.points[0, 1] < 6429800
    ]
    roads = shapely.STRtree([shapely.LineString(s.points[:, :2]) for s in streets])
    lane = _lane(streets)
    _clear_kerbs(lane, paving, route.splitter_islands)
    posts = list(_posts(streets, houses, route.soil))
    shops = list(_shops(houses, roads, route.soil))
    central = briancon_parking.centre(route)
    return dict(
        shops=shops,
        stops=posts,
        lane=[_game(p[:2], p[2]) for p in lane],
        central=central.furnish(route, paving) if central else [],
        station_road=_station_road(route, paving),
    )
