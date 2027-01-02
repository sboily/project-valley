"""Public parks, Briançon. Plans in metres east and south in the game (briancon.json).

Outlines, footways, bridges and street furniture adapted from OpenStreetMap contributors (ODbL),
adjusted to IGN BD ORTHO and the streets as built. Beds, planting and play equipment are authored.
Paths have full widths. Furniture faces south at 0°, east at 90°. Only spans carry explicit levels,
since the terrain under a bridge is the bed of the lake.
"""

import json
from functools import cache
from itertools import pairwise
from pathlib import Path

import numpy as np
import shapely as sh

from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, TILE, tile_of
from workshop.gardens.planting import Plants
from workshop.gardens.species import HEIGHTS
from workshop.paths import ASSETS

ORIGIN = np.array([ORIGIN_EAST, ORIGIN_NORTH])
SENSE = np.array([1, -1])
BLOOMS = ("pink_mound", "red_mound", "yellow_mound", "lavender", "rudbeckia", "cosmos")


def _places(coords):
    return ORIGIN + np.reshape(coords, (-1, 2)) * SENSE


@cache
def plans():
    """Also cover gardens outside the narrow strip either side of the main route."""
    sites = json.loads(Path(__file__).with_name("briancon.json").read_text())
    tiles = {}
    for name, site in sites.items():
        p = np.vstack([_places(points) for points in site["lawns"]])
        west, south = tile_of(p.min(0) - 5)
        east, north = tile_of(p.max(0) + 5)
        for x in range(west, east + 1):
            for y in range(south, north + 1):
                tiles.setdefault((x, y), {})[name] = site
    return tiles


def _line(coords):
    return sh.LineString(_places(coords))


def _areas(sites):
    paths, turf, mats, clear = [], [], [], []
    for site in sites.values():
        turf.extend(sh.Polygon(_places(ring)) for ring in site["lawns"])
        clear.extend(sh.Polygon(_places(ring)) for ring in site.get("clear", []))
        paths.extend(_line(line).buffer(width / 2, quad_segs=5) for width, *line in site["paths"])
        mats.extend(sh.Polygon(_places(ring)) for ring in site.get("play", []))
        for kind, x, z, _ in site["furniture"]:
            clear.append(sh.Point(_places([x, z])[0]).buffer(3.2 if kind == "pavilion" else 1.4))
        for _, x, _, z, u, _, v in site.get("spans", []):
            clear.append(_line([x, z, u, v]).buffer(2))
        for _, *line in site.get("railings", []):
            clear.append(_line(line).buffer(0.65))
    play = sh.union_all(mats).buffer(0.65).buffer(-0.65)
    gravel = sh.union_all(paths).buffer(0.75).buffer(-0.75).simplify(0.055)
    margin = gravel.union(play).buffer(0.16, quad_segs=3)
    turf = sh.union_all(turf)
    lawn = turf.difference(margin)
    keep_free = sh.union_all([margin.buffer(0.42), *clear])
    return (
        [lawn, gravel.difference(play), margin.difference(gravel).difference(play), play],
        keep_free,
        turf.boundary,
    )


def tended_ground(tile):
    """Keep tall grass, wild shrubs and rocks off the mown ground and its entrances."""
    if tile not in plans():
        return None
    areas, clear, _ = _areas(plans()[tile])
    managed = sh.union_all([*areas, clear]).buffer(1.0)
    sh.prepare(managed)
    return managed


def _surface(ground, area, occupied):
    """Split at every terrain edge. A single chord would either float or disappear on the slopes."""
    local = sh.transform(area, lambda p: p - ground.corner).difference(occupied)
    faces = ground.terrain_facets(local)
    pieces = sh.intersection(faces, local)
    triangles = sh.get_parts(sh.constrained_delaunay_triangles(pieces[sh.area(pieces) > 1e-5]))
    triangles = triangles[sh.area(triangles) > 1e-5]
    xy = sh.get_coordinates(sh.orient_polygons(triangles, exterior_cw=True)).reshape(-1, 4, 2)[:, :3].reshape(-1, 2)
    height = ground.altitudes(xy + ground.corner)
    points = np.c_[xy[:, 0], height + 0.028, -xy[:, 1]].reshape(-1, 3, 3)
    return points[np.isfinite(points).all(axis=(1, 2))].astype("<f4")


def _furniture(ground, name, site):
    def local(point, altitude):
        dx, dy = point - ground.corner
        return [round(float(dx), 3), round(float(altitude), 3), round(float(-dy), 3)]

    for kind, x, z, degrees in site["furniture"]:
        p = _places([x, z])
        if tile_of(p[0]) != ground.tile:
            continue
        level = ground.altitudes(p)[0]
        if np.isfinite(level) and ground.to_roads(p)[0] > 1.5 and ground.to_houses(p)[0] > 0.6:
            yield [kind, local(p[0], level), degrees, name]
    yield from _spans(ground, name, site, local)


def _spans(ground, name, site, local):
    for kind, x, h, z, u, k, v in site.get("spans", []):
        a, b = _places([x, z, u, v])
        if tile_of((a + b) / 2) == ground.tile:
            for end, height in ((a, h), (b, k)) if kind == "bridge" else ((a, h),):
                gap = height - ground.altitudes(end[None])[0]
                if not 0 <= gap <= 0.18:
                    raise ValueError(f"{name}: {kind} landing at {end} is {gap:.2f} m above ground")
            yield [kind, local(a, h), local(b, k)]
    for kind, *coords in site.get("railings", []):
        points = sh.get_coordinates(_line(coords).segmentize(3.5))
        # Clip before sampling, so adjoining tiles share the very same endpoint.
        frame = sh.box(*ground.corner, *(ground.corner + TILE))
        for a, b in pairwise(points):
            cut = sh.get_coordinates(sh.LineString([a, b]).intersection(frame))
            if len(cut) != 2 or np.linalg.norm(cut[1] - cut[0]) < 0.06:
                continue
            levels = ground.altitudes(cut)
            samples = np.linspace(*cut, 7)
            if (
                np.isfinite(levels).all()
                and ground.to_built(samples).min() > 0.2
                and ground.to_roads(samples).min() > 0.85
            ):
                yield [kind, local(cut[0], levels[0]), local(cut[1], levels[1])]


def _plantings(sites):
    for site in sites.values():
        for kind, height, x, z in site.get("trees", []):
            yield kind, _places([x, z])[0], height
        for border, *coords in site.get("borders", []):
            line = _line(coords)
            # Same seed across tile boundaries. Plant staggered double rows along the paths.
            rng = np.random.default_rng(round(sum(coords) * 10))
            hedge = border == "hedge"
            kinds = ["clipped_bush"] if hedge else rng.choice(BLOOMS, 2, replace=False)
            for p in sh.get_coordinates(line.segmentize(0.68 if hedge else 0.32)):
                kind = rng.choice(kinds)
                height = 1.25 if hedge else HEIGHTS[kind]
                yield kind, p, height * rng.uniform(0.91, 1.12)
                if not hedge:
                    yield kind, p + rng.uniform(-0.32, 0.32, 2), height * rng.uniform(0.8, 1.05)


def furnish(garden, replaced, grown, flowers):
    """Write a Pascal string of furnishings and four length-prefixed arrays of local XYZ triangles.
    The lawn vertices are followed by one float per vertex giving the distance from the outer edge.
    """
    ground = garden.ground
    sites = plans()[garden.tile]
    areas, clear, boundary = _areas(sites)
    outline = sh.transform(sh.union_all(areas), lambda p: p - ground.corner)
    occupied = ground.occupied_ground(outline)
    objects = [item for name, site in sites.items() for item in _furniture(ground, name, site)]
    header = json.dumps(objects, ensure_ascii=False, separators=(",", ":")).encode()
    file = ASSETS / "parks" / f"{garden.tile[0]}_{garden.tile[1]}.parks"
    with file.open("wb") as stream:
        stream.write(len(header).to_bytes(4, "little"))
        stream.write(header)
        for rank, area in enumerate(areas):
            triangles = _surface(ground, area, occupied)
            stream.write(triangles.nbytes.to_bytes(4, "little"))
            stream.write(triangles)
            if rank == 0:
                # The outer edge fades into the surrounding vegetation. Edges along paths stay crisp.
                positions = triangles.reshape(-1, 3)[:, [0, 2]] * SENSE + ground.corner
                distance = sh.distance(sh.points(positions), boundary)
                stream.write(np.clip(distance, 0, 3).astype("<f4"))

    sh.prepare(clear)
    water = ground.water_edges().intersection(outline.convex_hull)
    sh.prepare(water)

    def blocked(points):
        return sh.contains_xy(clear, *points.T) | sh.contains_xy(water, *(points - ground.corner).T)

    replaced = np.union1d(replaced, np.flatnonzero(blocked(garden.places_of_trees)))
    rows = [r for r in _plantings(sites) if tile_of(r[1]) == garden.tile]
    kinds = np.array([r[0] for r in rows], "U24")
    places = np.array([r[1] for r in rows]).reshape(-1, 2)
    plants = Plants(kinds, places, ground.altitudes(places), np.array([r[2] for r in rows]))
    small = np.isin(kinds, BLOOMS)
    free = np.isfinite(plants.altitudes) & (ground.to_built(places) > np.where(small, 0.12, 0.5))
    paved = areas[1].union(areas[3])
    free &= ~sh.contains_xy(paved, *places.T)
    free &= (plants.heights < 2.5) | ~sh.contains_xy(paved.buffer(0.65), *places.T)
    trees = Plants.together([grown[~blocked(grown.places)], plants[free & ~small]])
    blooms = Plants.together([flowers[~blocked(flowers.places)], plants[free & small]])
    return replaced, trees, blooms
