"""Mesh of the terrain around the route: triangles between the points of terrain_points.py, open where a road passes."""

from dataclasses import dataclass

import numpy as np
from scipy.spatial import Delaunay

from workshop.download.briancon import TOWN
from workshop.frame import STEP, TILE, photo_uv
from workshop.geometry.footprints import Footprints, nearest
from workshop.geometry.steady_triangles import go_back, previous_triangles
from workshop.geometry.terrain_points import gather_points
from workshop.road.tunnels.shape import GALLERY, VAULT_HEIGHT
from workshop.shapes.facets import vertex_normals

EDGE_BLEND = 16  # distance over which the ground goes from the verge of a road to the meadow (m)


@dataclass
class Terrain:
    vertices: np.ndarray  # (n, 3), Lambert-93
    faces: np.ndarray  # (m, 3)
    normals: np.ndarray
    colors: np.ndarray  # red: distance to the edge of the road; green and blue: hidden sky and shadow of the slopes
    tile_rank: np.ndarray  # of each face, see Relief.rank
    mesh: "Triangulation"

    def altitude(self, x, y):
        """Of the mesh at these places, roads and other openings bridged over."""
        return self.mesh.under(np.c_[x, y])[1]


class Triangulation:
    """Triangles between points seen from above; `kept`: those that are part of the terrain."""

    def __init__(self, points):
        self.points = points
        self.places = points[:, :2].copy()
        self.centre = self.places.mean(0)  # Lambert-93 is too far from zero for an accurate triangulation
        self.triangles = Delaunay(self.places - self.centre)
        self.faces, neighbors = self.triangles.simplices.copy(), self.triangles.neighbors.copy()
        clockwise = self._twice_the_area() < 0
        self.faces[clockwise], neighbors[clockwise] = self.faces[clockwise, ::-1], neighbors[clockwise, ::-1]
        self.group = go_back(self.faces, neighbors, previous_triangles(self.places))
        self.by_group = np.argsort(self.group, kind="stable")
        self.first_of_group = np.r_[0, np.cumsum(np.bincount(self.group))]
        self.area = self._twice_the_area()
        self.centres = self.places[self.faces].mean(1)
        self.kept = np.ones(len(self.faces), bool)

    def _twice_the_area(self):
        """Negative for the clockwise triangles."""
        a, b, c = (self.places[self.faces[:, k]] for k in range(3))
        return (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])

    def under(self, places):
        """Triangle under each place, and its altitude there."""
        found = self.triangles.find_simplex(places - self.centre)
        weights = self._weights(found, places)
        # scipy only knows the triangles as they were before go_back: the right one is in the same group
        group = self.group[found]
        size = self.first_of_group[group + 1] - self.first_of_group[group]
        astray = np.flatnonzero((found >= 0) & (size > 1) & (weights.min(1) < 0))
        for k in range(size[astray].max(initial=0)):
            astray = astray[size[astray] > k]
            candidate = self.by_group[self.first_of_group[group[astray]] + k]
            its_weights = self._weights(candidate, places[astray])
            better = its_weights.min(1) > weights[astray].min(1)
            found[astray[better]], weights[astray[better]] = candidate[better], its_weights[better]
        return found, (self.points[self.faces[found], 2] * weights).sum(1)

    def _weights(self, triangles, places):
        """Of the three corners at each place; one of them is negative outside the triangle."""
        a, b, c = np.moveaxis(self.places[self.faces[triangles]] - places[:, None], 1, 0)
        weights = np.stack([b[:, 0] * c[:, 1] - b[:, 1] * c[:, 0], c[:, 0] * a[:, 1] - c[:, 1] * a[:, 0]], 1)
        weights /= np.maximum(self.area[triangles], 1e-9)[:, None]
        return np.c_[weights, 1 - weights.sum(1)]

    def blocking(self, places, road, low, high):
        """Triangles kept that pass between `low` and `high` metres above the road at these places."""
        found, altitude = self.under(places)
        return found[(found >= 0) & self.kept[found] & (altitude > road + low) & (altitude < road + high)]


def build_terrain(relief, route, paving, water, streams, mountains, say):
    footprints = Footprints(route, paving, water, streams)
    points, along_roads = gather_points(relief, route, footprints, streams, mountains)
    say(f"triangulating {len(points)} points (including {along_roads} along the roads)…")
    mesh = Triangulation(points)
    say("   triangulated")
    column, row = np.floor(mesh.centres.T / TILE).astype(int)
    tile_rank = np.array([relief.rank.get(tile, -1) for tile in zip(column.tolist(), row.tolist(), strict=True)])
    mesh.kept = (tile_rank >= 0) & (np.abs(mesh.area) > 1e-4) & ~_across_roads(mesh, route, footprints)
    _clear_roads(mesh, route, say)
    _check_tunnels(mesh, route, say)
    faces = mesh.faces[mesh.kept]
    shading = mountains.shading(*mesh.places.T)
    return Terrain(
        points,
        faces,
        vertex_normals(points, faces),
        np.c_[_away_from_roads(mesh.places, route), shading],
        tile_rank[mesh.kept],
        mesh,
    )


def _across_roads(mesh, route, footprints):
    """Triangles stretched across the route, across its tunnels or in front of their portals."""
    distance, k = nearest(route.axis_tree, mesh.centres)
    half_width = route.half_width[k]
    altitude = mesh.points[mesh.faces, 2].mean(1)
    elsewhere = footprints.beyond_the_ends(mesh.centres, k, 0) | footprints.under_a_bridge(mesh.centres, k)
    on_road = route.at_grade[k] & (distance < half_width - 0.02) & ~elsewhere
    under_vault = altitude < route.altitude[k] + VAULT_HEIGHT + 0.4
    in_tunnel = route.in_closed_tunnel[k] & (distance < half_width + 1.6) & under_vault
    before_portal = np.zeros(len(mesh.faces), bool)
    near = np.flatnonzero(distance < 40)
    before_portal[near] = route.tunnel_relief.closing_facets(mesh.points, mesh.faces[near])
    return on_road | in_tunnel | before_portal


def _clear_roads(mesh, route, say):
    """No piece of relief may enter the clearance of the roads: the small triangles that cover them are removed."""
    offsets = np.array([-0.8, -0.4, 0, 0.4, 0.8])
    across = route.half_width[:, None] * offsets
    places = (route.axis[:, None] + route.left[:, None] * across[..., None]).reshape(-1, 2)
    on_route = mesh.blocking(places, np.repeat(route.altitude, 5), -0.05, 4.6)
    places = np.vstack([_across_street(street) for street in route.streets])
    in_streets = mesh.blocking(places, np.concatenate([np.repeat(s.altitude, 3) for s in route.streets]), 0.02, 4.0)
    # On a hillside (D902) a sliver of terrain can form a step between cross sections.
    # Near bridge abutments the steep banks can touch the road over just a few centimetres.
    for bridge, steps, across in ((False, 16, 3), (True, 80, 9)):
        town = [s for s in route.streets if s.municipality == TOWN and (s.level > 0) == bridge]
        if town:
            _clear_between_sections(mesh, town, steps, across)
    inside = route.car_parks.inner_points(3.0, 1.2)
    in_car_parks = mesh.blocking(inside, route.street_height(*inside.T), 0.02, 4.0)
    say(f"   car parks: {len(in_car_parks)} blocked points out of {len(inside)}")
    say(
        f"relief: {mesh.kept.sum()} triangles; blocked road points: {len(on_route)} / {5 * len(route.axis)} "
        f"on the route, {len(in_streets)} / {len(places)} in the streets"
    )
    mesh.kept[np.concatenate([on_route, in_streets, in_car_parks])] = False


def _clear_between_sections(mesh, streets, steps, count):
    """Sweep between successive sections, in batches to bound the number of terrain queries."""
    sections = []
    for street in streets:
        xy = _across_street(street, count)
        sections.append(np.c_[xy, np.repeat(street.altitude, count)].reshape(-1, count, 3))
    a = np.vstack([p[:-1] for p in sections]).reshape(-1, 3)
    b = np.vstack([p[1:] for p in sections]).reshape(-1, 3)
    for t in range(steps + 1):
        samples = a + (b - a) * (t / steps)
        blocked = mesh.blocking(samples[:, :2], samples[:, 2], 0.02, 4.0)
        mesh.kept[blocked] = False


def _across_street(street, count=3):
    """Sample both lanes and the centre line at each section."""
    across = street.half_width * np.linspace(-0.7, 0.7, count)
    return (street.points[:, None, :2] + street.left[:, None] * across[None, :, None]).reshape(-1, 2)


def _check_tunnels(mesh, route, say):
    """The relief must cover the tunnels without a hole, and not enter them: prints where it does not."""
    for tunnel in route.tunnels:
        if tunnel.look == GALLERY:
            continue
        i = np.repeat(np.arange(tunnel.start + 1, tunnel.end), 15)
        half_width = route.half_width[i]
        across = np.tile(np.linspace(-1, 1, 15), tunnel.end - tunnel.start - 1) * (half_width + 7)
        found, altitude = mesh.under(route.axis[i] + route.left[i] * across[:, None])
        hole = ~mesh.kept[found]
        too_low = altitude - route.altitude[i] < VAULT_HEIGHT + 0.8
        intrusion = mesh.kept[found] & (np.abs(across) < half_width + 1.5) & too_low
        kilometres = sorted({round(float(k) * STEP / 1000, 2) for k in i[hole | intrusion]})
        found = f"{hole.sum()} holes and {intrusion.sum()} intrusions out of {len(i)} points"
        say(f"   cover {tunnel.name or 'unnamed'} : {found}, km", kilometres[:8])


def _away_from_roads(places, route):
    """0 at the edge of the roads, 1 from EDGE_BLEND metres away."""
    distance, k = nearest(route.axis_tree, places)
    away = np.where(route.at_grade[k], np.clip((distance - route.half_width[k]) / EDGE_BLEND, 0, 1), 1.0)
    streets = route.street_height
    distance, k = nearest(streets.street_tree, places)
    return np.minimum(away, np.clip((distance - streets.street_half_width[k]) / EDGE_BLEND + 0.05, 0, 1))


def tile_mesh(terrain, faces, corner):
    """Arrays of the terrain of one tile, named as Blender will read them.

    faces: those of the tile; corner: its south-west corner.
    """
    used, faces = np.unique(faces, return_inverse=True)
    vertices = terrain.vertices[used] - [*corner, 0.0]
    return {
        "terrain|ground|v": vertices.astype("f4"),
        "terrain|ground|f": faces.reshape(-1, 3).astype("i4"),
        "terrain|ground|u": photo_uv(vertices).astype("f4"),
        "terrain|ground|n": terrain.normals[used].astype("f4"),
        "terrain|ground|c": terrain.colors[used].astype("f4"),
    }
