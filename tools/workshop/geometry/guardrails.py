"""Steel guardrails where the terrain drops behind the shoulder of the route."""

import numpy as np
import shapely
from scipy.ndimage import binary_closing, binary_opening

from workshop.frame import STEP
from workshop.shapes.facets import Edge, box, ribbon
from workshop.shapes.polylines import runs

DROP = 2.3  # height of the bank, 8 m from the road, that calls for a guardrail (m)
OFFSET = 0.55  # from the edge of the road (m)
TURNED_AWAY = (1.3, 0.75, 0.3)  # extra offset of the first and last points, so that nobody runs into the ends (m)
# section of the beam: (offset, height) lines from top to bottom, forming two waves
BEAM = ((0.0, 0.74), (-0.06, 0.66), (0.0, 0.58), (-0.06, 0.5), (0.0, 0.42))
BARRIER = 1.2  # height of the invisible wall that stops the cars (m)


def add_guardrails(route, paving, wooden_rails, tiles, say):
    """wooden_rails: {side: where a log rail already stands}. Notes in the route where the guardrails are."""
    around_streets = paving.streets_and_car_parks.buffer(1.4, quad_segs=2)
    shapely.prepare(around_streets)
    shapely.prepare(paving.pavements)
    route.guardrails = {}
    for side in (-1, 1):
        free = ~route.beside_dam[side] & ~wooden_rails[side]
        route.guardrails[side] = _dangerous(route, side, (around_streets, paving.pavements), free)
    offsets = {side: _offsets(route, mask) for side, mask in route.guardrails.items()}
    for tile, segments in route.segments_by_tile().items():
        for side, mask in route.guardrails.items():
            kept = segments[mask[segments] & mask[segments + 1]]
            if len(kept):
                _add_beam(tiles[tile]["guardrails"], route, side, offsets[side], kept)
                _add_barrier(tiles[tile]["wall"], route, side, offsets[side], kept)
    say(f"guardrails: {sum(m.sum() for m in route.guardrails.values()) * STEP / 1000:.1f} km")


def _dangerous(route, side, obstacles, free):
    """Points of the route that need a guardrail on one side (1: left), except in front of a street or a pavement."""
    on_ground = route.at_grade & ~route.in_tunnel
    beyond = route.axis + route.left * (side * (route.half_width + 8))[:, None]
    drop = on_ground & (route.ground(*beyond.T) < route.altitude - DROP)
    drop = binary_opening(binary_closing(np.pad(drop, 9), iterations=4), iterations=3)[9:-9]
    place = route.axis + route.left * (side * (route.half_width + OFFSET))[:, None]
    distance, k = route.axis_tree.query(place)
    drop &= on_ground & free & (distance > route.half_width[k] + 0.35)  # not on another carriageway of the route
    for obstacle in obstacles:
        drop &= ~shapely.contains_xy(obstacle, *place.T)
    drop = binary_opening(np.pad(drop, 3), iterations=2)[3:-3]
    drop[:3] = drop[-3:] = False
    return drop


def _offsets(route, mask):
    """Distance from the axis to the guardrail of one side."""
    away = np.zeros(len(mask))
    for a, b in runs(mask):
        if b - a > 6:
            for n, extra in enumerate(TURNED_AWAY):
                away[[a + n, b - 1 - n]] = extra
    return route.half_width + OFFSET + away


def _line(route, side, offset, height):
    return np.c_[route.axis + route.left * (side * offset)[:, None], route.altitude + height]


def _add_beam(facets, route, side, offset, segments):
    """Beam seen from both sides, and its posts."""
    v = np.arange(len(route.axis)) * STEP / 4
    for upper, lower in zip(BEAM[:-1], BEAM[1:], strict=True):
        a, b = (_line(route, side, offset + out, height) for out, height in (upper, lower))
        for left, right in ((b, a), (a, b)) if side < 0 else ((a, b), (b, a)):
            ribbon(facets, "steel", Edge(left, 0.0), Edge(right, 0.1), v, segments)
    for i in segments:
        post = route.axis[i] + route.left[i] * side * (offset[i] + 0.06)
        box(facets, "steel", post, route.tangent[i], 0.06, 0.05, route.altitude[i] - 0.5, route.altitude[i] + 0.68)


def _add_barrier(facets, route, side, offset, segments):
    """Two walls back to back that only the physics engine sees."""
    v = np.arange(len(route.axis)) * STEP / 4
    for distance, facing in ((offset, 1), (offset + 0.35, -1)):
        top, bottom = _line(route, side, distance, BARRIER), _line(route, side, distance, -0.6)
        left, right = (top, bottom) if side * facing > 0 else (bottom, top)
        ribbon(facets, "steel", Edge(left, 0.0), Edge(right, 1.0), v, segments)
