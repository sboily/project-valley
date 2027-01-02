"""Footprints (polygons) of what is paved: main road, streets with rounded joints, islands, car parks, pavements."""

from collections import defaultdict

import numpy as np
import shapely
from scipy.spatial import cKDTree

from workshop.download.briancon import STREETS, TOWN
from workshop.road import briancon_parking
from workshop.road.aerial_photo import PAVEMENTS
from workshop.road.model import StreetSurfaces
from workshop.road.twin_carriageways import roadway_of_bridge, shared_bridges
from workshop.roundabouts.designs import design_at
from workshop.shapes.polygons import change_within, polygons_of
from workshop.shapes.polylines import runs

PAVEMENT = 1.75  # width (m)
BESIDE_ROUTE = 12.0  # farthest place of the other carriageway of the route (m)
NARROW_FRONT = 3.2  # in an old town, the ground is paved up to the facades that are closer than this to a street (m)
STRAIGHT_ON = -0.5  # cosine between two streets that leave a place in opposite directions
LARGE_HOLE = 420.0  # m²: beyond that, what the streets surround is terrain and not an island


def _main_road(route):
    """The road itself, in pieces of sixty points, without its bridges and closed tunnels."""
    away = route.left * route.half_width[:, None]
    left, right = route.axis + away, route.axis - away
    bands = []
    for i, j in route.runs(route.at_grade):
        for start in range(i, max(j - 1, i + 1), 60):
            end = min(start + 61, j)
            if end - start > 1:
                band = shapely.Polygon(np.vstack([right[start:end], left[start:end][::-1]]))
                bands.append(band if band.is_valid else shapely.make_valid(band))
    return shapely.union_all(bands)


def _streets(streets, others):
    """The streets on the ground, with a disc at each junction; others: polygons to be added."""
    pieces = []
    half_widths = defaultdict(list)  # of the streets that meet at each node
    places = {}
    for street in streets:
        on_ground = not street.level
        if on_ground:
            line = shapely.LineString(street.points[:, :2])
            pieces.append(line.buffer(street.half_width, cap_style="flat", quad_segs=5))
            places[street.start], places[street.end] = street.points[0, :2], street.points[-1, :2]
        half_widths[street.start].append(street.half_width if on_ground else 0)
        half_widths[street.end].append(street.half_width if on_ground else 0)
    for node, widths in half_widths.items():
        if node in places and min(widths) > 0 and len(widths) > 1:
            pieces.append(shapely.Point(places[node]).buffer(sorted(widths)[-2], quad_segs=6))
    return shapely.union_all([*pieces, *_ends_of_bridges(streets), *others])


def _ends_of_bridges(streets):
    """Where a street leaves its bridge at an angle: the wedge between the end of the deck and that of the paving."""
    ends = defaultdict(list)
    for street in streets:
        for node, end, ahead in ((street.start, 0, street.tangent[0]), (street.end, -1, -street.tangent[-1])):
            across = street.left[end] * street.half_width
            ends[node].append((street.level, ahead, street.points[end, :2] + [across, -across]))
    return [
        shapely.MultiPoint(np.vstack([deck, paving])).convex_hull
        for around in ends.values()
        for level, ahead, deck in around
        for other_level, other_ahead, paving in around
        if level > 0 and other_level == 0 and ahead @ other_ahead < STRAIGHT_ON
    ]


def _ends_of_branches(route):
    """Where a street goes on as a branch, or a branch as a street: what is left between them when they are not quite in
    line."""
    ends = np.array([end for s in route.stretches()[1:] for end in (s.start, s.stop - 1)], int)
    pieces = []
    for street in route.streets:
        for node, points in ((street.start, slice(None, 2)), (street.end, slice(-2, None))):
            if node not in route.ends_of_branch or street.level:
                continue
            end = ends[np.hypot(*(route.axis[ends] - street.points[points][0, :2]).T).argmin()]
            along = route.next_to(end, np.array([-1, 0, 1]))
            sections = [
                (street.points[points, :2], street.left[points] * street.half_width),
                (route.axis[along], route.left[along] * route.half_width[along, None]),
            ]
            corners = [middle + side * away for middle, away in sections for side in (1, -1)]
            pieces.append(shapely.MultiPoint(np.vstack(corners)).convex_hull)
    return pieces


def _rounded_corners(paved):
    """What rounds off the inner angles of the junctions."""
    corners = []
    for polygon in polygons_of(paved):
        outline = shapely.Polygon(polygon.exterior)
        rounded = outline.buffer(5, quad_segs=4).buffer(-5, quad_segs=4).difference(outline)
        corners += [q for q in polygons_of(rounded) if 0.15 < q.area < 45]
        # A street grid has nearly all its junctions on the *interior* rings.
        # Round the asphalt first so the kerb, walkways and tyres all see the
        # same corner. Leave small traffic islands to _fill_holes.
        for ring in polygon.interiors:
            block = shapely.Polygon(ring)
            if block.area <= LARGE_HOLE or not block.intersects(STREETS):
                continue
            inset = block.buffer(-3.2, quad_segs=5).buffer(3.2, quad_segs=5)
            corners += [q for q in polygons_of(block.difference(inset)) if 0.04 < q.area < 16 and STREETS.covers(q)]
    return corners


def _fill_holes(paved, roundabouts, buildings):
    """The small holes become islands, the large ones stay terrain. Returns what is paved around the islands, and the
    islands: [(polygon, its roundabout or None)]."""
    paving, islands = [], []
    built = shapely.STRtree(buildings)
    centres = [shapely.Point(roundabout.centre) for roundabout in roundabouts]
    holes = [shapely.Polygon(ring) for polygon in polygons_of(paved) for ring in polygon.interiors]
    for hole in holes:
        if hole.area < 5:
            paving.append(hole)
            continue
        around = (o for o, centre in zip(roundabouts, centres, strict=True) if hole.contains(centre))
        roundabout = next(around, None)
        if (hole.area > LARGE_HOLE and not roundabout) or len(built.query(hole, "intersects")):
            continue
        rounded = hole.buffer(-0.8, quad_segs=6).buffer(0.45, quad_segs=6)
        island = max(polygons_of(rounded), key=lambda q: q.area, default=None)
        design = roundabout and design_at(roundabout.centre)
        if design and design.radius:
            island = shapely.Point(roundabout.centre).buffer(design.radius)
        if island is None or island.area < 2.5:
            paving.append(hole)
        else:
            paving.append(hole.difference(island))
            islands.append((island, roundabout))
    return paving, islands


def _built_up_zones(route, houses):
    """Surroundings of the streets and of the road lined with houses. Notes where the route is so,
    and where it has pavements all the same: route.built_up, route.kerbs."""
    middles = cKDTree(np.array([house.centroid.coords[0] for house in houses]))

    def lined_with_houses(points):
        return np.array([len(near) for near in middles.query_ball_point(points, 34)]) >= 4

    zones = []
    for street in route.streets:
        if street.level or street.private:
            continue
        if street.municipality == TOWN and street.urban and (street.half_width >= 2.45 or street.one_way):
            # In the lower town, pavements follow short streets and continue around junctions too.
            zones.append(shapely.LineString(street.points[:, :2]).buffer(street.half_width + 3.2, quad_segs=3))
            continue
        if not street.urban or street.importance > 5 or len(street.points) < 6:
            continue
        points = street.points[:, :2]
        zones += [
            shapely.LineString(points[i:j]).buffer(street.half_width + 3.2, quad_segs=3)
            for i, j in runs(lined_with_houses(points))
            if j - i > 8
        ]
    built_up = lined_with_houses(route.axis) & route.at_grade & (route.speed <= 50)
    built_up = np.convolve(built_up, np.ones(21), "same") > 8
    stretches = [(stretch, *sorted(route.axis_tree.query([stretch.start, stretch.end])[1])) for stretch in PAVEMENTS]
    for stretch, first, last in stretches:
        route.kerbs[first : last + 1] = True
        built_up[first : last + 1] |= stretch.lamps
    route.footway = np.where((built_up | route.kerbs) & route.on_bridge, PAVEMENT, 0.0)
    built_up &= route.at_grade
    route.built_up = built_up
    zones += [
        shapely.LineString(route.axis[i:j]).buffer(float(route.half_width[i:j].max()) + 2.6, quad_segs=3)
        for beside_road, shortest in ((built_up, 16), (route.kerbs & route.at_grade, 2))
        for i, j in route.runs(beside_road)
        if j - i >= shortest
    ]
    bare = []
    for stretch, first, last in stretches:
        zones += _along_other_carriageway(route, first, last)
        around = shapely.LineString(route.axis[first : last + 1])
        bare += [around.buffer(side * 8.0, single_sided=True) for side in (1, -1) if side not in stretch.sides]
    return shapely.union_all(zones).difference(shapely.union_all(bare))


def _along_other_carriageway(route, first, last):
    """Surroundings of the carriageway towards Grenoble, where the route follows the other one."""
    found = []
    for street in route.streets:
        if street.one_way and not street.level and not street.roundabout:
            distance, k = route.axis_tree.query(street.points[:, :2])
            beside = (distance < BESIDE_ROUTE) & (k >= first) & (k <= last)
            found += [
                shapely.LineString(street.points[i:j, :2]).buffer(street.half_width + 2.6, quad_segs=3)
                for i, j in runs(beside)
                if j - i > 1
            ]
    return found


def _decks_with_footways(route, shared):
    """Keep the pavement across a bridge approach from forming a step over the roadway."""
    decks = [
        shapely.LineString(s.points[:, :2]).buffer(s.half_width + 0.22, cap_style="square")
        for s in route.streets
        if s.level > 0 and s.municipality == TOWN
    ]
    for i, j in runs(route.footway > 0):
        axis, half_width = roadway_of_bridge(route, shared, i)
        line = shapely.LineString(axis[i - 1 : j + 1])
        decks.append(line.buffer(half_width[i:j].max() + 2 * PAVEMENT, cap_style="flat"))
    return shapely.union_all(decks)


def _pavements(paved, zones, buildings):
    """Along the streets lined with houses, going around the car parks; they stop at the buildings."""
    pavements = paved.buffer(PAVEMENT, quad_segs=3).difference(paved).intersection(zones)
    holes = [shapely.Polygon(ring) for polygon in polygons_of(paved) for ring in polygon.interiors]
    pavements = pavements.difference(shapely.union_all([hole for hole in holes if hole.area < LARGE_HOLE]))
    near = [building.buffer(0.05) for building in buildings if building.distance(zones) < 1]
    return pavements.difference(shapely.union_all(near))


def _add_squares(pavements, squares, islands, paved, buildings):
    """Cobbled squares: the island surrounded by streets that one of them covers is no longer a lawn."""
    shapely.prepare(squares)

    def covered(island, roundabout):
        return not roundabout and island.intersection(squares).area > 0.3 * island.area

    taken = [island for island, roundabout in islands if covered(island, roundabout)]
    islands = [(island, roundabout) for island, roundabout in islands if not covered(island, roundabout)]
    cobbled = shapely.union_all([squares, *taken])
    built = shapely.union_all([building.buffer(0.05) for building in buildings if building.intersects(cobbled)])
    streets_around = shapely.clip_by_rect(paved, *cobbled.buffer(5).bounds)
    return pavements.union(cobbled.difference(streets_around).difference(built)), islands


def _up_to_the_facades(streets, town, squares, walls, buildings):
    """The streets and squares of an old town: one single paving, from one facade to the other."""
    inside = streets.intersection(town.buffer(NARROW_FRONT))
    built = shapely.union_all([building.buffer(0.02) for building in buildings if building.intersects(town)])
    wide = inside.buffer(NARROW_FRONT, join_style="mitre", mitre_limit=2).intersection(town)
    wide = wide.union(squares).difference(built).difference(walls)
    wide = wide.buffer(-0.35, join_style="mitre").buffer(0.35, join_style="mitre")
    return shapely.union_all([q for q in polygons_of(wide) if q.intersection(inside).area > 0.5])


def _without_slivers(pavements):
    pieces = np.array(polygons_of(pavements), object)
    town = shapely.intersects(pieces, STREETS)
    elsewhere = shapely.MultiPolygon(pieces[~town])
    opened = elsewhere.buffer(-0.55).buffer(0.55, join_style="mitre", mitre_limit=2).buffer(-0.02).buffer(0.02)
    # The mitres on the ends of clipped footways can grow back across the
    # carriageway. Keep round noses even at driveways and changes of width.
    local = shapely.MultiPolygon(pieces[town])
    rounded = local.buffer(-0.64, quad_segs=4).buffer(0.64, quad_segs=4)
    return shapely.MultiPolygon([q for shape in (opened, rounded) for q in polygons_of(shape) if q.area > 11])


def paved_surfaces(route, buildings, houses, car_parks, squares, old_town, town_squares):
    """Footprints of the route, of its streets, of their car parks and of their pavements.

    buildings: their outlines; houses: those that show, one by one, which streets are lined with houses;
    squares: cobbled squares, to be added to the pavements; old_town: where the streets have no pavements and are paved
    from one facade to the other; town_squares: paved in the same way.
    """
    main_road = _main_road(route)
    shared = shared_bridges(route)
    others = route.flares + [bridge.gap_on_ground for bridge in shared] + _ends_of_branches(route)
    central = briancon_parking.centre(route)
    station_rows = briancon_parking.station(route)
    others.extend(row.strip() for row in station_rows)
    if central:
        others.append(central.strip())
    streets = _streets(route.streets, others)
    if route.ramparts:
        walls = route.ramparts.footprint
        streets = change_within(streets, walls, lambda shape: shape.difference(walls))
        streets = change_within(
            streets,
            old_town,
            lambda shape: shape.union(_up_to_the_facades(shape, old_town, town_squares, walls, buildings)),
        )
    paved = shapely.union_all([main_road, streets])
    paving, islands = _fill_holes(paved, route.roundabouts, buildings)
    fillets = shapely.union_all(_rounded_corners(paved) + paving)
    streets = shapely.union_all([streets, fillets]).difference(main_road)
    streets = shapely.MultiPolygon([q for q in polygons_of(streets) if q.area > 0.3])
    parks = car_parks.find_outlines(main_road, streets, buildings)
    shapely.prepare(parks)
    islands = [(island, roundabout) for island, roundabout in islands if roundabout or not island.intersects(parks)]
    everything = shapely.union_all([main_road, streets, parks])
    pavements = _pavements(everything, _built_up_zones(route, houses), buildings)
    if central or station_rows:
        pavements = pavements.union(briancon_parking.footways(central, station_rows, buildings, everything))
    pavements = pavements.difference(_decks_with_footways(route, shared))
    if route.ramparts:
        without = old_town.union(route.ramparts.footprint)
        pavements = change_within(pavements, without, lambda shape: shape.difference(without))
    pavements, islands = _add_squares(pavements, squares, islands, everything, buildings)
    return StreetSurfaces(
        main_road=main_road,
        streets=streets,
        everything=everything,
        car_parks=parks,
        streets_and_car_parks=shapely.union_all([streets, parks]),
        islands=islands,
        shared_bridges=shared,
        pavements=_without_slivers(pavements),
    )
