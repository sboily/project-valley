"""Snowbanks left by the snowplough on each side of the road, and the poles that mark it out high in the mountains.

Reads the meshes of the "geometry" step. Writes snow/<tile>.snow: numbers of vertices, indices and poles; six floats per
vertex (place in the tile, offset from the edge of the road, distance along the road, opening), the indices, then four
floats per pole (place, orientation). Nothing in front of streets, car parks, pavements, buildings, nor on bridges and
in tunnels. The height comes from the game (snowdrift.gdshader): it follows the altitude and the chosen snow line.
"""

from collections import defaultdict
from dataclasses import dataclass, field

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d, minimum_filter1d
from scipy.spatial import cKDTree

from workshop.paths import ASSETS, ASSETS_OF_ROUTE, BRANCH, MESHES
from workshop.route_file import RouteFile
from workshop.shapes.polylines import tangents, to_the_left

STEP = 2.0  # along the road (m)
FIRST_SNOWBANKS = 650.0  # altitude (m)
FIRST_POLES = 1480.0  # altitude (m)
BETWEEN_POLES = 24  # m
OFFSETS = np.array([-0.22, 0.12, 0.45, 0.85, 1.35, 1.95, 2.8])  # from the edge of the road towards the meadow (m)
OBSTACLES = ("streets", "parkings", "pavements", "buildings", "village")
REACH = 16  # nothing further from the axis of the road matters (m)


class Surroundings:
    """Ground and obstacles near the road, read tile by tile when they are needed."""

    def __init__(self, tile, axis):
        self.tile = tile
        self.axis = axis
        self._read = {}

    def _near(self, cell):
        if cell not in self._read:
            ground, obstacles = [np.zeros((0, 3, 3))], [np.zeros((0, 3, 3))]
            file = MESHES / f"{cell[0]}_{cell[1]}.npz"
            mesh = np.load(file) if file.exists() else {}
            for key in mesh:
                group, material, what = key.split("|")
                if what != "f" or group not in ("terrain", *OBSTACLES):
                    continue
                vertices = mesh[f"{group}|{material}|v"].astype(float) + [cell[0] * self.tile, cell[1] * self.tile, 0]
                triangles = vertices[mesh[key]]
                near = self.axis.query(triangles[:, :, :2].mean(1), distance_upper_bound=REACH)[0] < REACH
                (ground if group == "terrain" else obstacles).append(triangles[near])
            ground = np.concatenate(ground)
            shadows = shapely.polygons(np.concatenate(obstacles)[..., :2])
            shadows = shadows[shapely.area(shadows) > 1e-4]
            self._read[cell] = ground, shapely.STRtree(shapely.polygons(ground[..., :2])), shapely.STRtree(shadows)
        return self._read[cell]

    def _by_tile(self, points):
        cells = np.floor(points / self.tile).astype(int)
        for cell in np.unique(cells, axis=0):
            yield np.flatnonzero((cells == cell).all(1)), self._near(tuple(cell))

    def altitude(self, points):
        """Altitude of the ground under each point; nothing where there is none."""
        altitude = np.full(len(points), np.nan)
        for i, (ground, tree, _) in self._by_tile(points):
            point, triangle = tree.query(shapely.points(points[i]), "intersects")
            a, b, c = ground[triangle].transpose(1, 0, 2)
            p = points[i[point]]
            normal = np.cross(b - a, c - a)
            ok = np.abs(normal[:, 2]) > 1e-9
            a, p, normal = a[ok], p[ok], normal[ok]
            slope = normal[:, 0] * (p[:, 0] - a[:, 0]) + normal[:, 1] * (p[:, 1] - a[:, 1])
            altitude[i[point[ok]]] = a[:, 2] - slope / normal[:, 2]
        return altitude

    def cluttered(self, points, radius):
        found = np.zeros(len(points), bool)
        for i, (_, _, obstacles) in self._by_tile(points):
            touched = obstacles.query(shapely.points(points[i]), "dwithin", distance=radius)[0]
            found[i[np.unique(touched)]] = True
        return found


@dataclass
class Tile:
    """What one .snow file will hold."""

    vertices: list = field(default_factory=list)
    triangles: list = field(default_factory=list)
    poles: list = field(default_factory=list)
    ranks: dict = field(default_factory=dict)  # (place along the road, side) -> first vertex of this cross-section

    def add(self, file):
        """What another .snow file holds: that of the route, along a branch."""
        content = file.read_bytes()
        vertices, indices, poles = np.frombuffer(content, "<i4", 3)
        ends = np.cumsum([12, vertices * 24, indices * 4, poles * 16])
        parts = [
            np.frombuffer(content[a:b], kind)
            for a, b, kind in zip(ends[:-1], ends[1:], ("<f4", "<i4", "<f4"), strict=True)
        ]
        self.triangles += (parts[1].reshape(-1, 3) + len(self.vertices)).tolist()
        self.vertices += parts[0].reshape(-1, 6).tolist()
        self.poles += parts[2].reshape(-1, 4).tolist()

    def write(self, file):
        vertices = np.array(self.vertices, "<f4").reshape(-1, 6)
        triangles = np.array(self.triangles, "<i4").reshape(-1, 3)
        poles = np.array(self.poles, "<f4").reshape(-1, 4)
        counts = np.array([len(vertices), triangles.size, len(poles)], "<i4")
        file.write_bytes(counts.tobytes() + vertices.tobytes() + triangles.tobytes() + poles.tobytes())
        return vertices.nbytes + triangles.nbytes


class Snowbanks:
    def __init__(self, route):
        self.route = route
        plan = route.plan
        self.tangent = tangents(plan)
        self.normal = to_the_left(self.tangent)
        self.known = np.arange(len(plan)) * route.step
        self.along = np.arange(0, self.known[-1], STEP)
        self.centre = np.c_[self._every_step(plan[:, 0]), self._every_step(plan[:, 1])]
        self.altitude = self._every_step(route.points[:, 1])
        self.axis = cKDTree(self.centre)
        self.surroundings = Surroundings(route.tile, self.axis)
        self.tiles = defaultdict(Tile)
        self.length = 0

    def _every_step(self, values):
        return np.interp(self.along, self.known, values)

    def _beside(self, side, offset):
        """The points at this distance from the edge of the road."""
        plan, away = self.route.plan, side * (self.route.half_width + offset)
        return np.c_[
            self._every_step(plan[:, 0] + self.normal[:, 0] * away),
            self._every_step(plan[:, 1] + self.normal[:, 1] * away),
        ]

    def _cell(self, point):
        return tuple(np.floor(point / self.route.tile).astype(int))

    def _place(self, cell, point, altitude):
        """In the frame of the tile: x = east, y = up, z = south."""
        return (
            point[0] - cell[0] * self.route.tile,
            altitude,
            -(point[1] - cell[1] * self.route.tile),
        )

    def _profile(self, lines, allowed):
        """Altitudes across the snowbank, one line per offset, and where the ground lets it lie."""
        heights = np.tile(self.altitude, (len(OFFSETS), 1))
        candidates = np.flatnonzero(allowed)
        for k, offset in enumerate(OFFSETS):
            if offset > 0.05:
                heights[k] = np.nan
                heights[k, candidates] = self.surroundings.altitude(lines[k][candidates])
        rise = heights[-1] - self.altitude
        flat = np.isfinite(heights).all(0) & (np.abs(heights[3] - self.altitude) < 1.6) & (rise < 3.2) & (rise > -3.5)
        heights = np.where(np.isfinite(heights), heights, self.altitude)
        heights[0] -= 0.05
        heights[1:] -= 0.03
        heights[-1] -= 0.12
        return heights, allowed & flat

    def _opening(self, side, allowed):
        """0 without snow, 1 with a whole snowbank, softly in between."""
        i = np.flatnonzero(allowed)
        near, far = self._beside(side, 0.5)[i], self._beside(side, 1.7)[i]
        allowed[i[self.surroundings.cluttered(near, 0.7) | self.surroundings.cluttered(far, 0.8)]] = False
        # never on another part of the route (hairpins, dual carriageways)
        distance = self.axis.query(self._beside(side, 1.2), distance_upper_bound=60)[0]
        allowed &= distance > self._every_step(self.route.half_width) + 0.9
        opening = gaussian_filter1d(minimum_filter1d(allowed.astype(float), 3), 1.1)
        opening[~allowed] = 0
        return np.where(opening < 0.04, 0, opening)

    def _lay_bank(self, side, lines, heights, opening):
        for i in np.flatnonzero(opening[:-1] + opening[1:] > 0):
            cell = self._cell((self.centre[i] + self.centre[i + 1]) / 2)
            tile = self.tiles[cell]
            for j in (i, i + 1):
                if (j, side) not in tile.ranks:
                    tile.ranks[(j, side)] = len(tile.vertices)
                    for k, offset in enumerate(OFFSETS):
                        place = self._place(cell, lines[k][j], heights[k, j])
                        tile.vertices.append((*place, offset, j * STEP % 4096.0, opening[j]))
            a, b = tile.ranks[(i, side)], tile.ranks[(i + 1, side)]
            for m in range(len(OFFSETS) - 1):
                pair = [(a + m, a + m + 1, b + m + 1), (a + m, b + m + 1, b + m)]
                tile.triangles += pair if side < 0 else [t[::-1] for t in pair]

    def _plant_poles(self, side, heights, opening):
        step = int(BETWEEN_POLES / STEP)
        places = np.arange(step // 2 if side > 0 else 0, len(self.along), step)
        line = self._beside(side, 0.75)
        for i in places[(opening[places] > 0.9) & (self.altitude[places] > FIRST_POLES)]:
            cell = self._cell(self.centre[i])
            tangent = self.tangent[int(self.along[i] / self.route.step)]
            place = self._place(cell, line[i], heights[3, i])
            self.tiles[cell].poles.append((*place, np.arctan2(tangent[0], tangent[1])))

    def lay(self, side):
        in_the_open = np.ones(len(self.along), bool)
        for start, end in self.route.tunnels:
            in_the_open &= (self.along < start * 1000 - 3) | (self.along > end * 1000 + 3)
        lines = [self._beside(side, offset) for offset in OFFSETS]
        heights, allowed = self._profile(lines, (self.altitude > FIRST_SNOWBANKS) & in_the_open)
        opening = self._opening(side, allowed)
        self._lay_bank(side, lines, heights, opening)
        self._plant_poles(side, heights, opening)
        self.length += int((opening > 0.5).sum() * STEP)


def main():
    snowbanks = Snowbanks(RouteFile())
    for side in (1, -1):
        snowbanks.lay(side)
    folder = ASSETS / "snow"
    folder.mkdir(exist_ok=True)
    for old in folder.glob("*.snow"):
        old.unlink()
    if BRANCH:
        for (i, j), tile in snowbanks.tiles.items():
            if (of_route := ASSETS_OF_ROUTE / "snow" / f"{i}_{j}.snow").exists():
                tile.add(of_route)
    size = sum(tile.write(folder / f"{i}_{j}.snow") for (i, j), tile in snowbanks.tiles.items())
    poles = sum(len(tile.poles) for tile in snowbanks.tiles.values())
    print(
        f"snowbanks: {snowbanks.length / 1000:.1f} km of roadside, {poles} poles, "
        f"{len(snowbanks.tiles)} tiles, {size / 1e6:.1f} MB"
    )
