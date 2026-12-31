"""The "walkways" step: where people walk in the towns and villages along the route, for the game (src/people/).

Reads the meshes of the "geometry" step: the middle of the pavements, of the streets of the old town and of the squares,
then what joins them. Writes walkways.bin, little-endian 32-bit numbers:

- how many nodes, ways and points;
- per way: node at its start, node at its end, its number of points, its kind (network.py) + 8 x its liveliness (0 to
  3), and its length in centimetres;
- per point, five floats: x, y, z in the frame of the game, room on each side of the line (m), and where the road is:
  1 to the left of someone who follows the line, -1 to the right, 0 on both sides or nowhere.
"""

import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

from workshop.download.briancon import town_tiles
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, TILE, tile_corner
from workshop.geometry.workers import share_out
from workshop.paths import ASSETS, MESHES
from workshop.route_file import RouteFile
from workshop.shapes.polylines import tangents, to_the_left
from workshop.walkways.ground import ROAD, STREET, has_pavement
from workshop.walkways.links import Points, Terrain, cross_at_zebras, go_on
from workshop.walkways.network import ALONG_PAVEMENT, draw, smooth, tidy
from workshop.walkways.tile import read

FILE = ASSETS / "walkways.bin"
REACH = 250.0  # distance from the itinerary outside Briançon (m)
SHORTEST = 30.0  # walks shorter than this in all are left out (m)
PROCESSES = 8
NEAR_SHOP = 35.0  # m
BY_THE_ROUTE = 16.0  # m
QUIET, ORDINARY, LIVELY, OLD_TOWN = range(4)


def main():
    route = RouteFile()
    axis = cKDTree(route.plan)
    names = _tiles_along(route)
    tiles = share_out(read, names, PROCESSES, 1)
    network = draw(np.vstack([tile.cells for tile in tiles]), np.concatenate([tile.room for tile in tiles]))
    tidy(network)
    smooth(network)
    terrain, points = Terrain(tiles), Points(network)
    zebras = cross_at_zebras(points, terrain, np.vstack([tile.zebras for tile in tiles]))
    streets = go_on(points, terrain)
    points.finish()
    network.ways = [way for way in network.ways if np.isfinite(terrain.under(way.points[:, :2])[1]).any()]
    _keep_long_walks(network, axis, set(town_tiles()) if route.briancon else set())
    _write(network, terrain, _liveliness(network, names, axis, route.briancon))
    length = sum(way.length for way in network.ways) / 1000
    print(f"{length:.0f} km of walkways, {zebras} zebra crossings, {streets} other crossings")


def _tiles_along(route):
    near = set(town_tiles()) if route.briancon else set()
    for east in (-REACH, 0, REACH):
        for north in (-REACH, 0, REACH):
            near |= {tuple(name) for name in np.floor((route.plan + [east, north]) / TILE).astype(int).tolist()}
    return [name for name in sorted(near) if has_pavement(name)]


def _keep_long_walks(network, axis, town):
    """Keep walks near the route and across the town, dropping isolated short pieces."""
    ways = [
        way
        for way in network.ways
        if tuple(way.points[0, :2] // TILE) in town or axis.query(way.points[:, :2])[0].min() < REACH
    ]
    parent = np.arange(network.count)

    def root(node):
        while parent[node] != node:
            parent[node] = parent[parent[node]]
            node = parent[node]
        return node

    for way in ways:
        parent[root(way.start)] = root(way.end)
    total = np.zeros(network.count)
    for way in ways:
        total[root(way.start)] += way.length
    network.ways = [way for way in ways if total[root(way.start)] > SHORTEST]
    kept = np.unique([node for way in network.ways for node in (way.start, way.end)])
    number = np.full(network.count, -1)
    number[kept] = np.arange(len(kept))
    network.count = len(kept)
    for way in network.ways:
        way.start, way.end = int(number[way.start]), int(number[way.end])


def _liveliness(network, names, axis, town):
    """Shops draw people, and so do the paved streets of the old town; there are fewer away from the main road."""
    shops, setts = [np.zeros((0, 2))], [np.zeros((0, 2))]
    if town.get("shops"):
        shops.append(np.array([(ORIGIN_EAST + p[0], ORIGIN_NORTH - p[2]) for p, *_ in town["shops"]]))
    for name in names:
        with np.load(MESHES / f"{name[0]}_{name[1]}.npz") as mesh:
            for key, places in (("village|shop_signs", shops), ("streets|setts", setts)):
                if f"{key}|v" in mesh.files:
                    corners = mesh[f"{key}|v"].astype(float)[mesh[f"{key}|f"].reshape(-1, 3), :2]
                    places.append(corners.mean(1) + tile_corner(name))
    shops, setts = cKDTree(np.vstack(shops)), cKDTree(np.vstack(setts))
    found = []
    for way in network.ways:
        middle = way.points[len(way.points) // 2, :2]
        old = setts.query(middle)[0] < 4.0
        lively = shops.query(way.points[:, :2])[0].min() < NEAR_SHOP
        by_route = axis.query(middle)[0] < BY_THE_ROUTE
        found.append(OLD_TOWN if old else LIVELY if lively else ORDINARY if by_route else QUIET)
    return found


def _write(network, terrain, liveliness):
    ways, points = [], []
    for way, lively in zip(network.ways, liveliness, strict=True):
        line = way.points
        altitude = _altitude(line, terrain)
        side = _side_of_road(line, terrain) if way.kind == ALONG_PAVEMENT else np.zeros(len(line))
        ways.append((way.start, way.end, len(line), way.kind + 8 * lively, round(way.length * 100)))
        east, north = line[:, 0] - ORIGIN_EAST, line[:, 1] - ORIGIN_NORTH
        points.append(np.c_[east, altitude, -north, line[:, 2], side])
    points = np.vstack(points).astype("<f4")
    head = np.array([network.count, len(ways), len(points)], "<i4")
    FILE.write_bytes(head.tobytes() + np.array(ways, "<i4").tobytes() + points.tobytes())


def _altitude(line, terrain):
    altitude = terrain.under(line[:, :2])[1]
    known = np.isfinite(altitude)
    rank = np.arange(len(line))
    return np.interp(rank, rank[known], altitude[known])


def _side_of_road(line, terrain):
    left = to_the_left(tangents(line))
    seen = []
    for side in (1, -1):
        kinds = [terrain.under(line[:, :2] + left * side * (line[:, 2:3] + beyond))[0] for beyond in (0.4, 0.9)]
        seen.append(np.isin(kinds, (STREET, ROAD)).any(0).astype(float))
    return np.sign(np.round(gaussian_filter1d(seen[0] - seen[1], 1.0, mode="nearest")))


if __name__ == "__main__":
    main()
