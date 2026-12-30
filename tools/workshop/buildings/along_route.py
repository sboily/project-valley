"""Buildings around the route: those of OpenStreetMap close to it, those of BD TOPO further away.

The areas surveyed up close (workshop/village) bring their own buildings: those of OpenStreetMap are left out there.
"""

import numpy as np
import shapely

from workshop.buildings.barracks import raise_barracks
from workshop.buildings.houses import HIGHEST, LOWEST, Building, raise_building
from workshop.buildings.walls import STOREY
from workshop.frame import tile_of
from workshop.geometry.open_street_map import lambert93
from workshop.shapes.polygons import counterclockwise, largest, polygons_of

NOT_BUILDINGS = ("roof", "ruins", "no", "collapsed")
SURVEYED = 165  # OpenStreetMap was asked for the buildings up to this distance from the route (m)


def rings(element):
    """Outlines of a building of OpenStreetMap, as lists of points."""
    if "geometry" in element:
        return [element["geometry"]]
    return [m["geometry"] for m in element["members"] if m.get("role") == "outer" and m.get("geometry")]


def outside_villages(buildings, villages):
    """The buildings of OpenStreetMap that the areas surveyed up close do not replace."""
    zone = villages.zone
    forecourts = shapely.union_all([forecourt.outline for forecourt in villages.forecourts])

    def centre(element):
        geometry = element.get("geometry") or next(m["geometry"] for m in element["members"] if m.get("geometry"))
        return shapely.Point(np.mean(lambert93(geometry), axis=0))

    def is_canopy(element):
        """The canopy of a petrol station is not a building."""
        if len(element.get("geometry", ())) < 4:
            return False
        return shapely.Polygon(lambert93(element["geometry"])).buffer(0).buffer(-1.0).intersects(forecourts)

    kept = {key: element for key, element in buildings.items() if not zone.contains(centre(element))}
    return {key: element for key, element in kept.items() if not is_canopy(element)}


def footprints(buildings):
    """Outlines, as they are, of buildings of OpenStreetMap."""
    outlines = [shapely.Polygon(lambert93(ring)) for e in buildings.values() for ring in rings(e) if len(ring) > 3]
    return [outline for outline in outlines if outline.is_valid]


def draws_at(place):
    """Random generator that depends only on the place: a building looks the same whatever is built around it."""
    return np.random.default_rng(int(place[0] * 10) ^ int(place[1] * 10))


class Builder:
    """Raises the buildings one after the other, off the roads and without overlaps."""

    def __init__(self, relief, route, paving, tiles):
        self.relief, self.route, self.tiles = relief, route, tiles
        self.streets = paving.streets
        self.wide_streets = self.streets.buffer(0.3, quad_segs=1)
        self.axis = route.plan(every=3)
        self.near_route = self.axis.buffer(float(route.half_width.max()) + 1)
        for shape in (self.streets, self.axis, self.near_route):
            shapely.prepare(shape)
        self.outlines = []

    def _off_streets(self, outline, area):
        """The outline without what encroaches on a street; None if less than 70 % of `area` is left."""
        if not self.streets.intersects(outline):
            return outline
        rest = largest(polygons_of(outline.difference(self.wide_streets)))
        return None if rest is None or rest.area < 0.7 * area else rest

    def add_surveyed(self, buildings):
        """Buildings of OpenStreetMap; returns their number."""
        count = 0
        for element in buildings.values():
            tags = element["tags"]
            if tags["building"] in NOT_BUILDINGS or tags.get("location") == "underground":
                continue
            for ring in rings(element):
                shape = self._usable_shape(ring)
                if shape is None:
                    continue
                outline = counterclockwise(shapely.Polygon(shape.exterior))
                self.outlines.append(outline)
                centre = np.array(shape.centroid.coords[0])
                if tile_of(centre) in self.tiles:
                    self._raise_surveyed(outline, centre, tags)
                    count += 1
        return count

    def _usable_shape(self, ring):
        """Simplified shape of a building that hinders no road, or None."""
        if len(ring) < 4 or ring[0] != ring[-1]:
            return None
        outline = shapely.Polygon(lambert93(ring)).simplify(0.25)
        if not outline.is_valid:
            outline = outline.buffer(0)
        if outline.geom_type != "Polygon" or not 12 < outline.area < 60000:
            return None
        _, k = self.route.axis_tree.query(np.array(outline.centroid.coords[0]))
        if self.near_route.intersects(outline) and outline.distance(self.axis) < self.route.half_width[k] + 0.6:
            return None
        rest = self._off_streets(outline, outline.area)
        return rest if rest is None or rest is outline else rest.simplify(0.2)

    def _raise_surveyed(self, outline, centre, tags):
        corners = np.array(outline.exterior.coords)[:-1]
        x, y = _places_inside(outline, corners)
        ground = self.route.ground(x, y)
        height = _written_height(tags)
        if height is None:
            height = np.percentile(self.relief(x, y, "surface") - self.relief(x, y), 70)
            if height < 2.6:
                levels = tags.get("building:levels", "")
                height = float(levels) * STOREY + 1 if levels.isdigit() else 3.6
        building = Building(
            outline,
            float(np.clip(height, LOWEST, HIGHEST)),
            float(np.median(ground)),
            min(self.route.ground(*corners.T).min(), self.route.soil(*corners.T).min()) - 0.6,
            self.route.soil,
            ground.mean(),
            tile_of(centre),
            front=self._nearest_road(centre),
        )
        if tags["building"] == "military":
            raise_barracks(self.tiles[building.tile], building, draws_at(centre))
        else:
            raise_building(self.tiles[building.tile]["buildings"], building, draws_at(centre))

    def _nearest_road(self, place):
        """Nearest point of the axis of a road or of a street."""
        trees = self.route.axis_tree, self.route.street_height.street_tree
        found = [tree.query(place) for tree in trees]
        distance, nearest = min(found)
        return trees[found.index((distance, nearest))].data[nearest]

    def add_backdrop(self, backdrop):
        """Buildings of BD TOPO where OpenStreetMap was not asked, or does not know them; returns their number."""
        surveyed = shapely.STRtree(self.outlines)
        count = 0
        for tile in self.tiles:
            for n in backdrop.in_tile.get(tile, ()):
                outline = self._backdrop_outline(backdrop, n, surveyed)
                if outline is not None:
                    self._raise_backdrop(outline, backdrop.heights[n], tile, draws_at(backdrop.centres[n]))
                    self.outlines.append(outline)
                    count += 1
        return count

    def _backdrop_outline(self, backdrop, n, surveyed):
        if self.route.axis_tree.query(backdrop.centres[n])[0] < SURVEYED:
            return None
        outline = backdrop.simple_outline(n)
        if outline is None:
            return None
        if sum(self.outlines[k].intersection(outline).area for k in surveyed.query(outline)) > 0.15 * outline.area:
            return None
        rest = self._off_streets(outline, shapely.area(backdrop.outlines[n]))
        if rest is None or rest is outline:
            return rest
        return counterclockwise(shapely.Polygon(rest.exterior).simplify(0.2))

    def _raise_backdrop(self, outline, height, tile, draws):
        corners = np.array(outline.exterior.coords)[:-1]
        ground = self.route.ground(*corners.T)
        height = height or np.percentile(self.relief(*corners.T, "surface") - self.relief(*corners.T), 70)
        building = Building(
            outline,
            float(np.clip(height, LOWEST, HIGHEST)),
            float(np.median(ground)),
            min(ground.min(), self.route.soil(*corners.T).min()) - 0.8,
            self.route.soil,
            ground.mean(),
            tile,
            plain=True,
        )
        raise_building(self.tiles[tile]["buildings"], building, draws)


def _places_inside(outline, corners):
    """x and y of places every 2 m inside a building, or its corners if it is too small."""
    x0, y0, x1, y1 = outline.bounds
    x, y = np.meshgrid(np.arange(x0 + 0.7, x1, 2), np.arange(y0 + 0.7, y1, 2))
    x, y = x.ravel(), y.ravel()
    inside = shapely.contains_xy(outline, x, y)
    return (x[inside], y[inside]) if inside.any() else corners.T


def _written_height(tags):
    try:
        return float(tags["height"].replace("m", "").replace(",", "."))
    except (KeyError, ValueError):
        return None


def add_buildings(relief, route, paving, buildings, village_outlines, backdrop, tiles, say):
    """Returns the outlines of all the buildings, those of the villages included."""
    builder = Builder(relief, route, paving, tiles)
    surveyed = builder.add_surveyed(buildings)
    builder.outlines += village_outlines
    further = builder.add_backdrop(backdrop)
    say(f"buildings: {surveyed} along the route, {further} further away")
    return builder.outlines
