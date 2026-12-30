"""Surface of the route, and the lamps that light it through the towns."""

import numpy as np
import shapely

from workshop.frame import STEP
from workshop.road.tunnels.shape import GALLERY
from workshop.shapes.facets import box

IMAGE_LENGTH = 512  # the distance along the road starts again from a multiple of this in each tile (m)
FULL_DEPTH = 64  # distance to the exit of a tunnel beyond which daylight no longer reaches the road (m)
BETWEEN_LAMPS = 11  # points of the route: 33 m


def lay_roadway(route, tiles):
    """Four bands side by side. Texture coordinates: offset to the left and distance along the road (m). The colours
    tell the shader the half width (/ 10 m), the number of lanes (/ 4) and how deep one is in a tunnel.
    """
    half_width = route.half_width
    done = np.arange(len(route.axis)) * STEP
    depth = _depth_in_tunnel(route)
    for tile, i in route.segments_by_tile(tiles).items():
        colors = np.c_[
            _at_corners(half_width, i).reshape(-1) / 10,
            np.repeat(route.lanes[i] / 4, 4),
            _at_corners(depth, i).reshape(-1),
        ]
        for band in range(4):
            left, right = half_width * (1 - band / 2), half_width * (1 - (band + 1) / 2)
            a, b = _line(route, left), _line(route, right)
            j = i + 1
            uv = np.stack(
                [np.c_[right[i], done[i]], np.c_[right[j], done[j]], np.c_[left[j], done[j]], np.c_[left[i], done[i]]],
                1,
            )
            uv[..., 1] -= np.floor(done[i].min() / IMAGE_LENGTH) * IMAGE_LENGTH
            tiles[tile]["road"].quads("roadway", b[i], b[j], a[j], a[i], uv, colors)


def _line(route, offset):
    return np.c_[route.axis + route.left * offset[:, None], route.altitude]


def _at_corners(values, i):
    """Values of the points of the route at the four corners of the facets of its segments i."""
    return np.stack([values[i], values[i + 1], values[i + 1], values[i]], 1)


def _depth_in_tunnel(route):
    """0 outside and at the portals, 1 from FULL_DEPTH metres inside."""
    depth = np.zeros(len(route.axis))
    for tunnel in route.tunnels:
        if tunnel.look != GALLERY:
            from_start = np.arange(tunnel.end - tunnel.start + 1)
            nearest_exit = np.minimum(from_start, from_start[::-1]) * STEP
            depth[tunnel.start : tunnel.end + 1] = np.clip(nearest_exit / FULL_DEPTH, 0, 1)
    return depth


def light_towns(route, paving, tiles):
    """Tall lamps on both sides alternately, except where a street joins the route."""
    lit = route.built_up & ~route.in_tunnel & route.at_grade
    shapely.prepare(paving.streets_and_car_parks)
    for tile, segments in route.segments_by_tile(tiles).items():
        for side, first in ((-1, 0), (1, 5)):
            for i in segments[lit[segments] & (segments % BETWEEN_LAMPS == first)]:
                foot = route.axis[i] + route.left[i] * side * (route.half_width[i] + 1.45)
                on_street = shapely.contains_xy(paving.streets_and_car_parks, *foot)
                if not on_street and route.axis_tree.query(foot)[0] >= route.half_width[i] + 1.2:
                    _add_lamp(
                        tiles[tile]["structures"], foot, route.tangent[i], -route.left[i] * side, route.altitude[i]
                    )


def _add_lamp(facets, foot, along, inwards, ground):
    """Pole, arm towards the road, light."""
    box(facets, "light_pole", foot, along, 0.055, 0.055, ground, ground + 7.0)
    box(facets, "light_pole", foot + inwards * 0.8, inwards, 0.85, 0.04, ground + 6.92, ground + 7.0)
    box(facets, "light_pole", foot + inwards * 1.7, inwards, 0.32, 0.13, ground + 6.88, ground + 6.98)
