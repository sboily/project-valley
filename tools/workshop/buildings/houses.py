"""Buildings raised from an outline and a height: walls with windows, pitched or flat roof.

Close to the road they have chimneys, eaves and parapets; those seen from afar only (`plain`) are drawn more simply.
"""

from dataclasses import dataclass

import numpy as np
import shapely
import shapely.ops

from workshop.frame import photo_uv, tile_corner
from workshop.shapes.facets import box
from workshop.shapes.polygons import counterclockwise

LOWEST, HIGHEST = 2.8, 105  # plausible heights (m)
STOREY = 3  # m
BAY = 3.2  # width of a wall that carries one window (m)
HIGH_GROUND = 900  # altitude from which the houses are chalets with steeper roofs (m)
SLATE_GROUND = 950  # altitude from which the roofs are of slate (m)
WALL_TINTS = (
    (1, 0.98, 0.93),
    (0.98, 0.91, 0.78),
    (0.95, 0.86, 0.7),
    (0.9, 0.88, 0.86),
    (1, 0.93, 0.82),
    (0.88, 0.8, 0.7),
    (0.96, 0.84, 0.74),
)
WOOD = np.array([0.5, 0.42, 0.34])  # tint of the eaves
ROOF_THICKNESS = 0.2  # m


@dataclass
class Building:
    outline: shapely.Polygon  # Lambert-93, counterclockwise, without holes
    height: float  # from the ground to the middle of the roof (m)
    ground: float  # altitude of the ground around it
    foot: float  # altitude of the foot of the walls, buried
    altitude: float  # of the place, for the style
    tile: tuple
    plain: bool = False  # seen from afar only

    @property
    def top(self):
        return self.ground + self.height


class PitchedRoof:
    """Two slopes on each side of a ridge that follows the length of the building."""

    def __init__(self, building):
        corners = np.array(building.outline.minimum_rotated_rectangle.exterior.coords)[:4]
        long, wide = corners[1] - corners[0], corners[2] - corners[1]
        if np.hypot(*long) < np.hypot(*wide):
            long, wide = wide, long
        self.length = np.hypot(*long)
        self.half_width = np.hypot(*wide) / 2
        self.along = long / self.length
        self.across = np.array([-self.along[1], self.along[0]])
        self.centre = corners.mean(0)
        self.rise = min(self.half_width * (0.62 if building.altitude > HIGH_GROUND else 0.5), 5.5)
        self.eaves = max(building.top - self.rise * 0.5, building.ground + 2.7)

    @staticmethod
    def suits(building):
        """Neither too large, nor too high, nor too far from a rectangle."""
        area = building.outline.area
        return area < 650 and building.height < 17 and area / building.outline.minimum_rotated_rectangle.area > 0.5

    def offset(self, places):
        """Distance to the ridge, positive on one side."""
        return (np.asarray(places)[:, :2] - self.centre) @ self.across

    def altitude(self, places):
        return self.eaves + self.rise * (1 - np.abs(self.offset(places)) / self.half_width)

    def ridge(self):
        return shapely.LineString([self.centre - self.along * 200, self.centre + self.along * 200])


def raise_building(facets, building, draws):
    """Adds a building; draws: random generator that decides on what is not known."""
    material, tint = _choose_walls(building, draws)
    corners = np.array(building.outline.exterior.coords)[:-1]
    if PitchedRoof.suits(building):
        roof = PitchedRoof(building)
        _add_walls(facets, building, corners, roof.eaves, (material, tint), draws)
        _add_gables(facets, corners, roof, material, tint)
        _add_pitched_roof(facets, building, roof, draws)
    else:
        _add_walls(facets, building, corners, building.top, (material, tint), draws)
        _add_flat_roof(facets, building, corners)


def _choose_walls(building, draws):
    """Image and tint of the walls."""
    area, high_ground = building.outline.area, building.altitude > HIGH_GROUND
    if building.height > 11 or area > 900:
        # those seen from afar use few materials: each one costs a draw call per tile
        facade = "old" if not building.plain and area < 1100 and draws.random() < 0.6 else "modern"
    else:
        facade = "chalet" if high_ground and (building.plain or draws.random() < 0.6) else "house"
    tint = np.ones(3) if facade == "chalet" else np.array(WALL_TINTS[draws.integers(len(WALL_TINTS))])
    return "facade_" + facade, tint


def _add_walls(facets, building, corners, top, look, draws):
    """One facet per wall, up to the altitude `top`; the image shows four bays and four storeys."""
    n = len(corners)
    following = np.roll(corners, -1, 0)
    length = np.hypot(*(following - corners).T)
    storeys = max(1, round((top - building.ground) / STOREY))
    bays = np.where(length < 1.9, 0, np.maximum(1, np.round(length / BAY)))
    left = draws.integers(0, 4, n) / 4
    right = left + np.where(bays > 0, bays / 4, 0.02)
    low = np.full(n, (building.foot - building.ground) / max(top - building.ground, 0.1) * storeys / 4)
    high = np.full(n, storeys / 4)
    foot = np.full(n, building.foot)
    a, b = np.c_[corners, foot], np.c_[following, foot]
    up = [0, 0, top - building.foot]
    uv = np.stack([np.c_[left, low], np.c_[right, low], np.c_[right, high], np.c_[left, high]], 1)
    material, tint = look
    facets.quads(material, a, b, b + up, a + up, uv, tint)


def _add_gables(facets, corners, roof, material, tint):
    """What closes the walls between the eaves and the roof."""
    corners = _with_ridge_ends(corners, roof)
    following = np.roll(corners, -1, 0)
    a, b = np.maximum(roof.altitude(corners), roof.eaves), np.maximum(roof.altitude(following), roof.eaves)
    raised = (a > roof.eaves + 0.02) | (b > roof.eaves + 0.02)
    if not raised.any():
        return
    corners, following, a, b = corners[raised], following[raised], a[raised], b[raised]
    n = len(corners)
    eaves = np.full(n, roof.eaves)
    uv = np.tile([[0.0, 0.0], [0.02, 0.0], [0.02, 0.02], [0.0, 0.02]], (n, 1, 1))  # a plain corner of the image
    low = np.c_[corners, eaves], np.c_[following, eaves]
    facets.quads(material, *low, np.c_[following, b], np.c_[corners, a], uv, tint)


def _with_ridge_ends(corners, roof):
    """The outline with a point more wherever a wall crosses the ridge."""
    following = np.roll(corners, -1, 0)
    here, there = roof.offset(corners), roof.offset(following)
    line = []
    for i, corner in enumerate(corners):
        line.append(corner)
        if here[i] * there[i] < -1e-6:
            line.append(corner + (following[i] - corner) * here[i] / (here[i] - there[i]))
    return np.array(line)


def _add_pitched_roof(facets, building, roof, draws):
    eaves = building.outline.buffer(0.5, join_style="mitre", mitre_limit=2)
    eaves = shapely.Polygon(eaves.exterior) if eaves.geom_type == "Polygon" else building.outline
    slate = building.altitude > SLATE_GROUND or not building.plain and draws.random() < 0.12
    tint = np.ones(3) * draws.uniform(0.75, 1.1)
    stretch = np.hypot(1, roof.rise / roof.half_width)
    for side in shapely.ops.split(eaves, roof.ridge()).geoms:
        places, faces = _triangles(side)
        altitude = roof.altitude(places)
        uv = np.c_[(places - roof.centre) @ roof.along, np.abs(roof.offset(places)) * -stretch] / 3.0
        facets.triangles("roof_slate" if slate else "roof_tile", np.c_[places, altitude], faces, uv, tint)
        if not building.plain:
            facets.triangles("kerb", np.c_[places, altitude - ROOF_THICKNESS], faces[:, ::-1], uv, WOOD)
    if building.plain:
        return
    edge = np.array(counterclockwise(eaves).exterior.coords)[:-1]
    following = np.roll(edge, -1, 0)
    a, b = roof.altitude(edge), roof.altitude(following)
    low = np.c_[edge, a - ROOF_THICKNESS], np.c_[following, b - ROOF_THICKNESS]
    facets.quads("kerb", *low, np.c_[following, b], np.c_[edge, a], None, WOOD)
    if draws.random() < 0.7:
        place = (
            roof.centre + roof.along * roof.length * draws.uniform(-0.28, 0.28) + roof.across * roof.half_width * 0.2
        )
        ridge = roof.eaves + roof.rise
        box(facets, "kerb", place, roof.along, 0.28, 0.4, roof.eaves + roof.rise * 0.5, ridge + 0.75)


def _add_flat_roof(facets, building, corners):
    """Flat roof, seen on the aerial photo, a little lower than the parapet."""
    top = building.top
    places, faces = _triangles(building.outline)
    photo = photo_uv(places - np.array(tile_corner(building.tile)))
    facets.triangles("roof_flat", np.c_[places, np.full(len(places), top - 0.35)], faces, photo)
    if building.plain:
        return
    inner = building.outline.buffer(-0.3, join_style="mitre")
    if inner.geom_type != "Polygon" or len(inner.exterior.coords) - 1 != len(corners):
        return
    inner = np.array(counterclockwise(inner).exterior.coords)[:-1]
    inner = np.roll(inner, -np.argmin(np.hypot(*(inner - corners[0]).T)), 0)

    def line(places, altitude):
        return np.c_[places, np.full(len(places), altitude)]

    following, inner_following = np.roll(corners, -1, 0), np.roll(inner, -1, 0)
    facets.quads("kerb", line(corners, top), line(following, top), line(inner_following, top), line(inner, top))
    low = line(inner_following, top - 0.4), line(inner, top - 0.4)
    facets.quads("kerb", *low, line(inner, top), line(inner_following, top))


def _triangles(polygon):
    """Vertices and counterclockwise faces of a polygon."""
    pieces = shapely.constrained_delaunay_triangles(polygon).geoms
    places = np.vstack([np.array(piece.exterior.coords)[:3] for piece in pieces])
    faces = np.arange(len(places)).reshape(-1, 3)
    u, v = places[faces[:, 1]] - places[faces[:, 0]], places[faces[:, 2]] - places[faces[:, 0]]
    clockwise = u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0] < 0
    faces[clockwise] = faces[clockwise][:, ::-1]
    return places, faces
