"""Streets, pavements, islands and roundabouts: one sheet per tile, laid at the altitude of the roads."""

from dataclasses import dataclass, replace

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download.briancon import town_tiles
from workshop.frame import TILE, tile_corner, tile_square
from workshop.road.aerial_photo import LAWN, PAVED
from workshop.roundabouts.designs import design_at
from workshop.roundabouts.lay import decorate
from workshop.shapes.polygons import SurfaceAltitude, change_within, largest, polygons_of, triangulate
from workshop.shapes.polylines import distances_along

KERB = 0.16  # width of the stone kerb (m)
SETTS = 2.0  # what the image of the paving of an old town covers (m)
PAVED_ISLAND = 14  # an island smaller than this is paved, a larger one is a lawn (m²)
BRIANCON = frozenset(town_tiles())
CROSSING = np.array([986776.9, 6428136.06])  # Rue Georges Bermond Gonnet, see Railway.CROSSING


def _upper_town(places, altitude):
    """Keep the upper bends from dipping towards the lane below the rampart.

    Local planes from the surveyed centre line (east, north, elevation and grade).
    Fade into the rest of the junction before reaching the lower lane.
    """
    for centre, height, grade in (
        ((987599.40, 6428950.49), 1347.25, (-0.015, -0.036)),
        ((987600.50, 6428995.74), 1336.41, (0.190, 0.157)),
        # Chemin du Barry. Keep the nearly level inside of the fork separate
        # from the steep branch along the wall.
        ((987333.00, 6429006.65), 1297.29, (0.008, 0.0)),
    ):
        delta = places - centre
        weight = np.clip((2.55 - np.linalg.norm(delta, axis=1)) / 1.35, 0, 1)
        altitude += weight * (height + delta @ grade - altitude)


@dataclass
class FlowerBed:
    """Grassy mound in the middle of a roundabout."""

    centre: np.ndarray
    radius: float  # m
    height: float  # m
    heart: shapely.Polygon  # the whole mound
    lawn: shapely.Geometry | None = None  # what is left of it between the flowers of a design; None without a design

    def altitude(self, road, inside):
        """Altitude of the lawn, `inside` metres from its edge; road: altitude of the road there."""
        t = np.clip(inside / (self.radius * 0.75), 0, 1)
        return road + 0.16 + self.height * t * t * (3 - 2 * t)


@dataclass
class Raised:
    """A surface higher than the road."""

    shape: shapely.Geometry
    height: float  # m
    material: str


class Paver:
    def __init__(self, route, tiles, ramps=None):
        self.route, self.tiles = route, tiles
        self.ramps = ramps
        self.squares = {tile: tile_square(tile) for tile in tiles}

    def _kerb_height(self, places, height):
        """Match the rail heads and slope down to a 1 cm lip at pedestrian crossings."""
        distance = np.linalg.norm(places - CROSSING, axis=1)
        rise = height * np.clip((distance - 4.9) / 3.2, 0, 1)
        if self.ramps is not None:
            distance = self.ramps.query(places, distance_upper_bound=2.7)[0]
            rise = np.minimum(rise, 0.01 + (height - 0.01) * np.clip((distance - 1.4) / 1.3, 0, 1))
        return rise

    def altitude(self, places):
        return self.route.street_height(*places.T)

    def _by_tile(self, shape):
        """The surface cut along the edges of the tiles."""
        pieces = polygons_of(shape)
        tree = shapely.STRtree(pieces)
        pieces = np.array(pieces, object)
        for tile, square in self.squares.items():
            found = tree.query(square, "intersects")
            if len(found):
                cut = shapely.intersection(pieces[found], square)
                yield tile, shapely.MultiPolygon([p for c in cut for p in polygons_of(c) if p.area > 0.02])

    def _triangles_by_tile(self, shape, spacing=4.0, inner=0.0, roadway=False):
        """Tile, vertices seen from above and faces of each piece; inner: spacing of the points added inside, if any."""
        for tile, piece in self._by_tile(shape):
            # Keep long diagonals from carrying the slope of a side street across a junction.
            if roadway and tile in BRIANCON:
                vertices, faces = triangulate(piece, 1.65, 1.8)
            else:
                vertices, faces = triangulate(piece, spacing, inner)
            if len(faces):
                yield tile, vertices, faces

    def lay_streets(self, streets, old_town):
        """Returns the surface laid, from which the exact altitude of the markings is read."""
        all_vertices, all_faces, count = [], [], 0
        asphalt = change_within(streets, old_town, lambda shape: shape.difference(old_town))
        for material, shape in (("roadway", asphalt), ("setts", streets.intersection(old_town))):
            for tile, places, faces in self._triangles_by_tile(shape, roadway=True):
                height = self.altitude(places)
                if tile == (1928, 12556) and material == "roadway":
                    _upper_town(places, height)
                vertices = np.c_[places, height]
                if material == "roadway":  # 50 m from the axis: no marking
                    uv, colour = np.c_[np.full(len(places), 50.0), places[:, 1] - tile[1] * TILE], (0.0, 0.0, 0.0)
                else:
                    uv, colour = (places - np.array(tile_corner(tile))) / SETTS, (1.0, 1.0, 1.0)
                self.tiles[tile]["streets"].triangles(material, vertices, faces, uv, colour)
                all_vertices.append(vertices)
                all_faces.append(faces + count)
                count += len(vertices)
        return SurfaceAltitude(np.vstack(all_vertices), np.vstack(all_faces))

    def lay_flat(self, shape, height, material, scale=3.0):
        """scale: metres covered by one repetition of the image."""
        for tile, places, faces in self._triangles_by_tile(shape):
            vertices = np.c_[places, self.altitude(places) + self._kerb_height(places, height)]
            uv = (places - np.array(tile_corner(tile))) / scale
            self.tiles[tile]["pavements"].triangles(material, vertices, faces, uv)

    def lay_with_kerb(self, raised):
        """Raised surface with its stone kerb: top, flat edge, upright edge."""
        inside = raised.shape.buffer(-KERB, join_style="mitre", mitre_limit=1.5)
        if self.ramps is not None:
            # Refine both sides of the kerbstone so even a long straight edge
            # has vertices on the level part and on each shoulder of the ramp.
            near = shapely.union_all(shapely.buffer(shapely.points(self.ramps.data), 3.0, quad_segs=2))
            raised.shape = change_within(raised.shape, near, lambda shape: shapely.segmentize(shape, 0.7))
            inside = change_within(inside, near, lambda shape: shapely.segmentize(shape, 0.7))
        self.lay_flat(inside, raised.height, raised.material)
        self.lay_flat(raised.shape.difference(inside), raised.height, "kerb", 2.0)
        for polygon in polygons_of(raised.shape):
            outwards = shapely.geometry.polygon.orient(polygon)  # the surface is on the left of all its outlines
            for outline in (outwards.exterior, *outwards.interiors):
                self._lay_kerb(outline, raised.height)

    def _lay_kerb(self, outline, height):
        """Upright face along a closed line, turned towards the right of the line."""
        line = shapely.get_coordinates(shapely.segmentize(outline, 4.0))
        a, b = line[:-1], line[1:]
        bottom_a, bottom_b = self.altitude(a), self.altitude(b)
        u = distances_along(line) / 2
        tile_of_each = np.floor((a + b) / 2 / TILE).astype(int)
        for tile in np.unique(tile_of_each, axis=0):
            if tuple(tile) not in self.tiles:
                continue
            i = (tile_of_each == tile).all(1)
            low, high = np.zeros(i.sum()), np.full(i.sum(), 0.1)
            uv = np.stack(
                [np.c_[u[:-1][i], low], np.c_[u[1:][i], low], np.c_[u[1:][i], high], np.c_[u[:-1][i], high]], 1
            )
            self.tiles[tuple(tile)]["pavements"].quads(
                "kerb",
                np.c_[a[i], bottom_a[i] - 0.12],
                np.c_[b[i], bottom_b[i] - 0.12],
                np.c_[b[i], bottom_b[i] + self._kerb_height(b[i], height)],
                np.c_[a[i], bottom_a[i] + self._kerb_height(a[i], height)],
                uv,
            )

    def lay_roundabout(self, island, roundabout):
        """Paved ring, then grassy mound and what stands on it; returns the mound, if there is room for one."""
        centre = shapely.Point(roundabout.centre)
        if not island.contains(centre):
            centre = island.representative_point()
        design = design_at(roundabout.centre)
        ring = design.ring if design else min(1.6, np.sqrt(island.area / np.pi) * 0.3)
        heart = largest(polygons_of(island.buffer(-ring))) if design is None or design.mound else None
        middle = np.array(centre.coords[0])
        if heart is not None and design and design.lawn is not None:
            heart = largest(polygons_of(heart.intersection(shapely.affinity.translate(design.lawn, *middle))))
        if heart is None:
            self.lay_with_kerb(Raised(island, 0.14, "pavement"))
            if design:
                decorate(design, middle, lambda places: self.altitude(places) + 0.14, self.tiles, TILE)
            return None
        self.lay_with_kerb(Raised(island.difference(heart), 0.14, design.paving if design else "pavement"))
        radius = np.sqrt(heart.area / np.pi)
        height = design.mound if design else min(1.3, 0.11 * radius)
        bed = FlowerBed(middle, radius, height, heart)
        shapely.prepare(heart)

        def ground(places):
            return bed.altitude(self.altitude(places), shapely.distance(heart.exterior, shapely.points(places)))

        for tile, places, faces in self._triangles_by_tile(heart, 2.5, 2.0):
            uv = (places - np.array(tile_corner(tile))) / 3.0
            self.tiles[tile]["pavements"].triangles("lawn", np.c_[places, ground(places)], faces, uv)
        if design:
            decorate(replace(design, heart=heart), middle, ground, self.tiles, TILE)
            planted = [shapely.affinity.translate(flowers.outline, *middle) for flowers in design.beds]
            bed.lawn = heart.difference(shapely.union_all(planted))
        return bed


def lay_pavings(route, paving, old_town, tiles):
    """old_town: where the streets are paved with setts.

    Returns the altitude probe of the streets, and the flower beds of the roundabouts.
    """
    paver = Paver(route, tiles)
    streets = paver.lay_streets(paving.streets, old_town)
    route.car_parks.draw(tiles, paver.squares, paver.altitude)
    plain = [island for island, roundabout in paving.islands if roundabout is None]
    small = shapely.MultiPolygon([i for i in plain if i.area < PAVED_ISLAND])
    large = shapely.MultiPolygon([i for i in plain if i.area >= PAVED_ISLAND])
    for raised in (
        Raised(paving.kerbs, 0.12, "kerb"),
        Raised(small, 0.14, "pavement"),
        Raised(large, 0.14, "lawn"),
        Raised(shapely.union_all(route.splitter_islands), 0.13, "pavement"),
        Raised(shapely.union_all([island.kinds[PAVED] for island in route.islands]), 0.14, "pavement"),
        Raised(shapely.union_all([island.kinds[LAWN] for island in route.islands]), 0.14, "lawn"),
    ):
        paver.lay_with_kerb(raised)
    beds = [paver.lay_roundabout(island, roundabout) for island, roundabout in paving.islands if roundabout is not None]
    return streets, [bed for bed in beds if bed is not None]


def lay_footways(route, paving, tiles):
    """Wait for the actual painted crossings, including omissions at short junctions."""
    ramps = cKDTree(np.vstack(paving.landings)) if paving.landings else None
    Paver(route, tiles, ramps).lay_with_kerb(Raised(paving.pavements, 0.13, "pavement"))
