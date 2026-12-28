"""Surface of the rivers, lakes and streams. The colour of the vertices: direction and strength of the current."""

from dataclasses import dataclass

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.frame import TILE, tile_corner, tile_square
from workshop.paths import DATA
from workshop.road import water as rivers
from workshop.shapes.polygons import polygons_of, triangulate
from workshop.shapes.polylines import resample, tangents

SAME_RIVER = 60  # distance to an axis beyond which the water does not flow (m)


@dataclass
class Waters:
    surface: shapely.Geometry  # rivers and lakes
    axes: list  # lines followed by the current of the rivers
    streams: list  # permanent streams too narrow to have a surface in BD TOPO


def flood(relief, route, paving, say):
    """Reads the rivers, the lakes and the streams, and digs their beds into the relief."""
    surface, axes, stream_lines = rivers.read_water(DATA, relief, TILE)
    roads = shapely.union_all([paving.main_road, paving.streets_and_car_parks, paving.pavements]).buffer(2, quad_segs=2)
    surface = surface.difference(roads)
    lakes = rivers.read_lakes(DATA, surface, relief)
    surface, lakes = route.dam.join_lake(surface, lakes)
    rivers.dig_river_beds(relief, surface, TILE, lakes)
    streams = rivers.trace_streams(stream_lines, relief, route, surface, roads)
    kilometres = sum(len(s.points) for s in streams) * 3 / 1000
    say(f"water: {surface.area / 1e4:.0f} ha, {kilometres:.0f} km of streams")
    return Waters(surface, axes, streams)


def lay_water(relief, waters, tiles):
    _lay_rivers(relief, waters, tiles)
    for stream in waters.streams:
        _lay_stream(stream, tiles)


def _lay_rivers(relief, waters, tiles):
    lines = [resample(axis[:, :2], 8.0) for axis in waters.axes]
    axis, direction = cKDTree(np.vstack(lines)), np.vstack([tangents(line) for line in lines])
    pieces = polygons_of(waters.surface.buffer(1.3, quad_segs=2))
    tree = shapely.STRtree(pieces)
    pieces = np.array(pieces, object)
    for tile in tiles:
        square = tile_square(tile)
        found = tree.query(square, "intersects")
        if not len(found):
            continue
        cut = [p for c in shapely.intersection(pieces[found], square) for p in polygons_of(c) if p.area > 0.5]
        places, faces = triangulate(shapely.MultiPolygon(cut), 6.0, 10.0)
        if not len(faces):
            continue
        level = relief(*places.T, "water")
        faces = faces[np.isfinite(level[faces]).all(1)]
        if len(faces):
            distance, k = axis.query(places)
            colors = np.c_[direction[k] * 0.5 + 0.5, np.where(distance < SAME_RIVER, _strength(relief, places), 0.0)]
            vertices, uv = np.c_[places, np.nan_to_num(level)], places - np.array(tile_corner(tile))
            tiles[tile]["water"].triangles("water", vertices, faces, uv, colors)


def _strength(relief, places):
    """Strength of the current, from the slope of the water; none in the lakes."""
    x, y = places.T
    along_x = relief(x + 8, y, "water") - relief(x - 8, y, "water")
    along_y = relief(x, y + 8, "water") - relief(x, y - 8, "water")
    slope = np.nan_to_num(np.hypot(along_x, along_y) / 16)
    return np.clip(0.12 + slope * 9, 0, 1) * (slope > 0.0008)


def _lay_stream(stream, tiles):
    offset = stream.left * (stream.half_width + 0.55)[:, None]
    left, right = np.c_[stream.points + offset, stream.altitude], np.c_[stream.points - offset, stream.altitude]
    strength = np.clip(0.25 - np.gradient(stream.altitude, 3.0) * 3, 0.25, 1)
    current = np.c_[stream.tangent * 0.5 + 0.5, strength]
    middles = np.floor((stream.points[:-1] + stream.points[1:]) / 2 / TILE).astype(int)
    for tile in np.unique(middles, axis=0):
        if tuple(tile) not in tiles:
            continue
        i = np.flatnonzero((middles == tile).all(1))
        corners = right[i], right[i + 1], left[i + 1], left[i]
        uv = np.stack([corner[:, :2] - tile * TILE for corner in corners], 1)
        colors = np.stack([current[i], current[i + 1], current[i + 1], current[i]], 1).reshape(-1, 3)
        tiles[tuple(tile)]["water"].quads("water", *corners, uv, colors)
