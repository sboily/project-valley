"""Surfaces seen from above: cutting them up, turning them into triangles, reading their altitude."""

import numpy as np
import shapely
from scipy.spatial import Delaunay


def polygons_of(geometry):
    """The polygons of a geometry of any kind, without the empty ones, the lines and the points."""
    return [q for q in getattr(geometry, "geoms", [geometry]) if q.geom_type == "Polygon" and not q.is_empty]


def between_lines(a, b):
    """Surface between two lines of the same number of points."""
    cells = shapely.polygons(np.stack([a[:-1], a[1:], b[1:], b[:-1], a[:-1]], 1))
    return shapely.union_all(shapely.make_valid(cells[shapely.area(cells) > 1e-3]))


def change_within(geometry, zone, change):
    """The surface once `change` is applied to those of its polygons that touch the zone, and to them only."""
    pieces = polygons_of(geometry)
    touched = shapely.intersects(np.array(pieces, object), zone)
    if not touched.any():
        return geometry
    changed = change(shapely.MultiPolygon([q for q, t in zip(pieces, touched, strict=True) if t]))
    return shapely.MultiPolygon([q for q, t in zip(pieces, touched, strict=True) if not t] + polygons_of(changed))


def grid_of_points(bounds, step):
    """Points every `step` metres over a rectangle (x min, y min, x max, y max)."""
    x0, y0, x1, y1 = bounds
    return np.stack(np.meshgrid(np.arange(x0, x1, step), np.arange(y0, y1, step)), -1).reshape(-1, 2)


def largest(polygons):
    return max(polygons, key=lambda polygon: polygon.area, default=None)


def counterclockwise(polygon):
    return shapely.geometry.polygon.orient(polygon)


def cut_into_squares(geometry, side=128.0):
    """Cuts a large surface into squares: the neighbourhood computations then read only a small piece of it."""
    waiting = polygons_of(geometry)
    pieces = []
    while waiting:
        polygon = waiting.pop()
        x0, y0, x1, y1 = polygon.bounds
        if max(x1 - x0, y1 - y0) <= side * 1.01:
            pieces.append(polygon)
            continue
        if x1 - x0 > y1 - y0:
            middle = (x0 + x1) / 2
            halves = shapely.box(x0, y0, middle, y1), shapely.box(middle, y0, x1, y1)
        else:
            middle = (y0 + y1) / 2
            halves = shapely.box(x0, y0, x1, middle), shapely.box(x0, middle, x1, y1)
        for half in halves:
            waiting += polygons_of(shapely.intersection(polygon, half))
    return pieces


def cut_along_grid(geometry, side=1024.0):
    """Cuts a very large surface along the lines of a grid: each tile then reads only a small piece of it."""
    x0, y0, x1, y1 = geometry.bounds
    if max(x1 - x0, y1 - y0) < side:
        return polygons_of(geometry)
    return [
        piece
        for x in np.arange(np.floor(x0 / side) * side, x1, side)
        for y in np.arange(np.floor(y0 / side) * side, y1, side)
        for piece in polygons_of(shapely.intersection(geometry, shapely.box(x, y, x + side, y + side)))
    ]


def outline_points(geometry, offset, step=4.0):
    """Outline of a surface enlarged (offset > 0) or reduced by `offset` metres, as evenly spaced points."""
    if offset:
        geometry = geometry.buffer(offset, quad_segs=2)
    rings = [ring for q in polygons_of(geometry) for ring in [q.exterior, *q.interiors]]
    if not rings:
        return np.zeros((0, 2))
    return np.vstack([shapely.get_coordinates(shapely.segmentize(ring, step))[:-1] for ring in rings])


def _triangles_with_grid(polygon, grid):
    """Delaunay triangles between the outline and extra inner points, `grid` metres apart."""
    outline = shapely.get_coordinates(polygon)
    x0, y0, x1, y1 = polygon.bounds
    first_x, first_y = np.ceil(x0 / grid) * grid, np.ceil(y0 / grid) * grid
    inner = grid_of_points((first_x, first_y, x1, y1), grid)
    if len(inner):
        inner = inner[shapely.contains_xy(polygon.buffer(-grid * 0.35), *inner.T)]
    vertices = np.unique(np.vstack([outline, inner]), axis=0)
    if len(vertices) < 4:
        return vertices, np.zeros((0, 3), int)
    triangles = Delaunay(vertices - vertices.mean(0)).simplices
    centres = vertices[triangles].mean(1)
    return vertices, triangles[shapely.contains_xy(polygon, *centres.T)]


def _triangles_of_outline(polygon):
    cut = shapely.constrained_delaunay_triangles(polygon)
    corners = np.zeros((0, 3, 2)) if cut.is_empty else shapely.get_coordinates(cut).reshape(-1, 4, 2)[:, :3]
    vertices, ranks = np.unique(np.round(corners.reshape(-1, 2), 3), axis=0, return_inverse=True)
    return vertices, ranks.reshape(-1, 3)


def triangulate(geometry, step=4.0, grid=0.0):
    """Triangles of a surface, seen from above in the direct sense, its outline cut every `step` metres.

    grid > 0: extra inner points, so that the surface can follow a relief. Returns the vertices and the triangles.
    """
    all_vertices, all_triangles, count = [], [], 0
    for polygon in polygons_of(geometry):
        polygon = shapely.segmentize(polygon, step)
        vertices, triangles = _triangles_with_grid(polygon, grid) if grid else _triangles_of_outline(polygon)
        if not len(triangles):
            continue
        a, b, c = vertices[triangles[:, 0]], vertices[triangles[:, 1]], vertices[triangles[:, 2]]
        turn = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
        triangles = np.where((turn < 0)[:, None], triangles[:, ::-1], triangles)[np.abs(turn) > 1e-3]
        all_vertices.append(vertices)
        all_triangles.append(triangles + count)
        count += len(vertices)
    if not all_vertices:
        return np.zeros((0, 2)), np.zeros((0, 3), int)
    return np.vstack(all_vertices), np.vstack(all_triangles)


class SurfaceAltitude:
    """Exact altitude of a point on a triangulated surface (markings laid on the junctions)."""

    def __init__(self, vertices, triangles):
        self.corners = vertices[triangles]
        self.tree = shapely.STRtree(shapely.polygons(self.corners[:, :, :2])) if len(triangles) else None

    def __call__(self, points, default):
        """Altitude under each point; that of `default` (one per point) outside the surface."""
        altitude = default.copy()
        if self.tree is None:
            return altitude
        point, triangle = self.tree.query(shapely.points(points), "intersects")
        a, b, c = self.corners[triangle].transpose(1, 0, 2)
        ab, ac, ap = b - a, c - a, np.c_[points[point], np.zeros(len(point))] - a
        area = ab[:, 0] * ac[:, 1] - ac[:, 0] * ab[:, 1]
        area = np.where(np.abs(area) < 1e-9, 1e-9, area)
        # the limits only matter in the slivers, where the division is worth nothing
        u = np.clip((ap[:, 0] * ac[:, 1] - ac[:, 0] * ap[:, 1]) / area, 0, 1)
        v = np.clip((ab[:, 0] * ap[:, 1] - ap[:, 0] * ab[:, 1]) / area, 0, 1 - u)
        altitude[point] = a[:, 2] + u * ab[:, 2] + v * ac[:, 2]
        return altitude
