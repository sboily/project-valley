"""Puts the stones, the earth of the flower beds and the sculptures on the islands that geometry/pavings.py has laid."""

import numpy as np
import shapely

from workshop.roundabouts.sculptures import SCULPTURES, Stand
from workshop.shapes.polygons import polygons_of, triangulate
from workshop.village.drawing.colours import STONE, linear
from workshop.village.drawing.mesh import MeshBuilder, Piece

EARTH = linear("4a3b2c")
ABOVE_LAWN = 0.05  # m
EDGE = 0.28, 0.32  # low walls: thickness, height above the lawn (m)


def decorate(design, centre, ground, tile_facets, tile_size):
    """ground: function that gives the altitude of the island at places (n, 2)."""
    mesh = MeshBuilder(None)
    rng = np.random.default_rng(int(sum(design.centre)))

    def above(east, north):
        return float(ground(centre + [[east, north]])[0])

    for bed in design.beds:
        outline = shapely.affinity.translate(bed.outline, *centre)
        _lay_earth(mesh, outline, ground)
        if bed.edged:
            _edge(mesh, outline, ground, inside_only=(centre, 15.0))
    if design.wall and design.heart is not None:
        _edge(mesh, design.heart, ground, height=design.wall)
    for sculpture in design.sculptures:
        place = np.array([sculpture.east, sculpture.north])

        def there(east, north, place=place):
            return above(*(place + [east, north]))

        SCULPTURES[sculpture.kind](Stand(mesh, centre + place, sculpture.heading, there, rng))
    tile = int(centre[0] // tile_size), int(centre[1] // tile_size)
    if tile in tile_facets:
        Piece(centre, mesh.meshes(), mesh.obstacles, np.zeros(2)).lay_into(tile_facets[tile])


def _lay_earth(mesh, outline, ground):
    for piece in polygons_of(outline):
        places, faces = triangulate(piece, 0.8, 0.8)
        points = places[faces].reshape(-1, 2)
        mesh.triangles("v_plaster", np.c_[points, ground(points) + ABOVE_LAWN], points, EARTH)


def _edge(mesh, outline, ground, inside_only=None, height=EDGE[1]):
    """Low wall of flat stones along an outline; inside_only: (centre, radius) outside which there is none."""
    for polygon in polygons_of(outline):
        line = shapely.get_coordinates(shapely.segmentize(shapely.geometry.polygon.orient(polygon).exterior, 0.9))
        middle = (line[:-1] + line[1:]) / 2
        for a, b, m in zip(line[:-1], line[1:], middle, strict=True):
            if inside_only and np.hypot(*(m - inside_only[0])) > inside_only[1]:
                continue
            along = (b - a) / np.hypot(*(b - a))
            low = float(ground(m[None])[0])
            shade = 0.9 + 0.25 * abs(np.sin(m[0] * 7.1 + m[1] * 3.3))
            levels = low - 0.35, low + height
            mesh.block("v_stone", m, along, (np.hypot(*(b - a)) / 2 + 0.02, EDGE[0] / 2), levels, STONE * shade)
