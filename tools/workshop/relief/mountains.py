"""Detailed mountains all along the route: relief, photo, buildings and forest surveyed tile by tile, up to 6 km from
the road.

- relief: nested triangles drawn from LiDAR HD on a 2 m grid; fine in the cliffs and gullies, large on smooth slopes.
  The allowed error grows with the distance to the road: less than a pixel on the screen from the road;
- buildings: outlines and heights of BD TOPO, drawn simply;
- forest: see workshop/vegetation/forest.py;
- light: share of hidden sky and cast shadow of the slopes, in the colour of the vertices.

Reads data/massif. Writes the mesh, the relief image and the trees of the tiles that the "corridor" of the road does not
hold already.
"""

import json
from typing import NamedTuple

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

from workshop.buildings.along_route import draws_at
from workshop.buildings.houses import HIGHEST, LOWEST, Building, raise_building
from workshop.download.corridor import MOUNTAINS_FROM
from workshop.frame import STEP, TILE, photo_uv, tile_corner
from workshop.geometry.workers import share_out
from workshop.paths import ASSETS, DATA, MESHES, TEXTURES
from workshop.relief import fine_relief
from workshop.relief.nested_triangles import nested_triangles
from workshop.relief.skirts import edges_of, with_skirt
from workshop.relief.slope_light import SlopeLight
from workshop.shapes.facets import Facets
from workshop.vegetation.forest import Stands, surveyed_trees, tree_buffer

MARGIN = 16  # the 1 m survey of a tile goes beyond it by this much on each side (m)
CELL = 2.0  # spacing of the grid from which the triangles are drawn (m)
SKIRT = 14.0  # depth of the skirts that hide the joints between tiles (m)
BLEND_START, BLEND = 6000, 1000  # distance to the route from which the light fades, and over which it does (m)
PROCESSES = 12


class Survey(NamedTuple):
    """1 m grids of a tile, first row to the north."""

    ground: np.ndarray  # altitude (m)
    vegetation: np.ndarray  # height of what stands on the ground (m)


class Mountains:
    """tiles: those surveyed in detail; outside: those among them that are not in the corridor of the road."""

    def __init__(self, around_route, axis, backdrop):
        """around_route: tiles of the terrain there; axis: that of the route; backdrop: buildings of BD TOPO."""
        file = DATA / "massif" / "cells.json"
        self.tiles = [tuple(c) for c in json.loads(file.read_text())] if file.exists() else []
        self._known = set(self.tiles)
        self.outside = [tile for tile in self.tiles if tile not in around_route]
        self.backdrop = backdrop
        self.route = cKDTree(axis)
        self.surveyed_route = cKDTree(axis[int(MOUNTAINS_FROM * 1000 / STEP) :: 10])
        if self.tiles:
            self.light = SlopeLight(self.tiles)
            self.stands = Stands()

    def covers(self, tile):
        return tile in self._known

    def shading(self, x, y):
        """(n, 2) hidden sky and cast shadow, from 0 to 1; zero outside the area, with a blend at its edge."""
        out = np.zeros((len(x), 2))
        if not self.tiles:
            return out
        covered = np.isin(_tile_key(x // TILE, y // TILE), _tile_key(*np.array(self.tiles).T))
        x, y = x[covered], y[covered]
        distance = self.surveyed_route.query(np.c_[x, y], workers=1)[0]
        weight = np.clip((BLEND_START - distance) / BLEND, 0, 1)
        out[covered] = np.stack(self.light.at(x, y), 1) * weight[:, None]
        return out

    def read(self, tile):
        with np.load(DATA / "massif" / f"{tile[0]}_{tile[1]}.npz") as grids:
            ground = grids["ground"].astype("f4") / 50 + float(grids["z0"])
            return Survey(ground, grids["high"].astype("f4") / 5)

    def trees(self, tile, buildings):
        """Trees of a tile, except where there are buildings (tree of their outlines)."""
        return surveyed_trees(tile, self.read(tile).vegetation, buildings, self.stands, self.shading)

    def build_outside(self, say):
        """Writes the files of the tiles outside the corridor, in several processes."""
        if not self.outside:
            return
        Image.new("RGBA", (4, 4), (0, 0, 0, 0)).save(TEXTURES / "control" / "neutral.png")
        count = np.array(share_out(self._build_tile, self.outside, PROCESSES))
        say(
            f"high mountains: {len(self.outside)} cells off the corridor, {count[:, 0].sum()} triangles, "
            f"{count[:, 1].sum()} trees, {count[:, 2].sum()} triangles of buildings"
        )

    def _build_tile(self, tile):
        """Returns the numbers of triangles, trees, and triangles of buildings."""
        name = f"{tile[0]}_{tile[1]}"
        survey = self.read(tile)
        relief = _SmoothRelief(tile, survey.ground)
        houses = self._houses(tile, relief)
        mesh = self._mesh(tile, relief)
        np.savez(MESHES / f"{name}.npz", **houses, **{f"mountain|ground|{k}": a for k, a in mesh.items()})
        around = np.pad(survey.ground, MARGIN, mode="edge")
        fine_relief.write(TEXTURES / "relief" / f"{name}.png", fine_relief.shade(around, 1.0))
        trees = surveyed_trees(tile, survey.vegetation, self.backdrop.tree, self.stands, self.shading)
        if len(trees):
            # the feet are buried, more so where the mesh follows the survey less closely
            feet = relief.altitude(*trees.places.T) - 0.2 - 0.12 * _tolerance(self.route.query(trees.places)[0])
            (ASSETS / "trees" / f"{name}.trees").write_bytes(tree_buffer(tile, trees, feet))
        return len(mesh["f"]), len(trees), sum(len(a) for k, a in houses.items() if k.endswith("|f"))

    def _mesh(self, tile, relief):
        """Arrays of the ground, named as Blender will read them."""
        corner_x, corner_y = tile_corner(tile)
        line = np.arange(TILE // int(CELL) + 1) * CELL
        y, x = np.meshgrid(line, line, indexing="ij")  # first row to the south
        altitudes = relief.on_grid(x, y)
        distance = self.route.query(np.c_[x.ravel() + corner_x, y.ravel() + corner_y])[0].reshape(x.shape)
        triangles = nested_triangles(altitudes, _tolerance(distance))
        last = len(line) - 1
        used, faces = np.unique(triangles[..., 1] * (last + 1) + triangles[..., 0], return_inverse=True)
        faces = faces.reshape(-1, 3)
        row, column = used // (last + 1), used % (last + 1)
        vertices = np.c_[column * CELL, row * CELL, altitudes[row, column]]
        slope_y, slope_x = np.gradient(gaussian_filter(altitudes, 0.6), CELL)
        normals = np.c_[-slope_x[row, column], -slope_y[row, column], np.ones(len(used))]
        normals /= np.linalg.norm(normals, axis=1)[:, None]
        edges = _border(faces, row, column, last)
        vertices, normals, faces = with_skirt(vertices, normals, faces, edges, SKIRT)
        inside = vertices[:, :2].clip(0.1, TILE - 0.1)
        shading = self.shading(inside[:, 0] + corner_x, inside[:, 1] + corner_y)
        return {
            "v": vertices.astype("f4"),
            "f": faces.astype("i4"),
            "u": photo_uv(vertices).astype("f4"),
            "n": normals.astype("f4"),
            "c": np.c_[np.ones(len(vertices)), shading].astype("f4"),
        }

    def _houses(self, tile, relief):
        """Arrays of the buildings, seen from afar only."""
        facets, arrays = Facets(), {}
        for n in self.backdrop.in_tile.get(tile, ()):
            outline = self.backdrop.simple_outline(n)
            if outline is None:
                continue
            ground = relief.altitude(*np.array(outline.exterior.coords)[:-1].T)
            building = Building(
                outline,
                float(np.clip(self.backdrop.heights[n] or 5.0, LOWEST, HIGHEST)),
                float(np.median(ground)),
                ground.min() - 3.0,  # the ground of the mesh may be a little lower than the survey
                ground.mean(),
                tile,
                plain=True,
            )
            raise_building(facets, building, draws_at((outline.centroid.x, outline.centroid.y)))
        facets.write_into(arrays, "backdrop", np.array([*tile_corner(tile), 0.0]))
        return arrays


class _SmoothRelief:
    """Ground of a tile without the noise of the 1 m survey."""

    def __init__(self, tile, ground):
        self.west, south = tile_corner(tile)
        self.north = south + TILE
        self.ground = gaussian_filter(ground, 0.7)

    def _at(self, rows, columns):
        return map_coordinates(self.ground, [rows, columns], order=1, mode="nearest")

    def altitude(self, x, y):
        return self._at(self.north + MARGIN - y - 0.5, x - self.west + MARGIN - 0.5)

    def on_grid(self, x, y):
        """x, y: grids of places counted from the south-west corner of the tile."""
        altitudes = self._at((TILE + MARGIN - y).ravel() - 0.5, (x + MARGIN).ravel() - 0.5)
        return altitudes.reshape(y.shape).astype(float)


def _tile_key(i, j):
    """One number per tile."""
    return i.astype(int) * 100000 + j.astype(int)


def _tolerance(distance):
    """Allowed difference between the mesh and the survey, from the distance to the road (m)."""
    return np.clip(distance * 0.0008, 0.35, 2.6)


def _border(faces, row, column, last):
    """Edges of the triangles that lie on the border of the tile, as pairs of vertices."""
    edges = edges_of(faces)
    a, b = edges.T
    on_border = [(line[a] == line[b]) & np.isin(line[a], (0, last)) for line in (column, row)]
    return edges[on_border[0] | on_border[1]]
