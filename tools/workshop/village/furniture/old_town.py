"""Streets of an old town: the channel of running water in the middle, the lanterns on the facades, the well."""

import numpy as np
import shapely

from workshop.shapes.polylines import distances_along, resample, tangents, to_the_left
from workshop.village.drawing.colours import CONCRETE, LIGHT_STONE, STONE, WROUGHT_IRON, linear
from workshop.village.drawing.panel import axes
from workshop.village.furniture.spot import Box

CHANNEL, BORDER = 0.22, 0.32  # half width of the water, width of the slabs on both sides (m)
ABOVE = 0.03, 0.03, 0.07  # the water, the outer and the inner edges of the slabs, above the setts (m)
RUNNING_WATER = linear("3d5054")
LANTERN_HEIGHT, BRACKET = 3.9, 0.75  # m
SIGHT = 9.0  # a facade is looked for up to this distance from the middle of the street (m)
WARM_LIGHT = linear("f3e3bd")


def channel(mesh, places, altitudes):
    """The "gargouille" of Briançon: water between two rows of slabs. places: (n, 2), down the middle of the street."""
    left, done = to_the_left(tangents(places)), distances_along(places)
    inner, outer = CHANNEL, CHANNEL + BORDER

    def at(rank, aside, height):
        return np.r_[places[rank] + left[rank] * aside, altitudes[rank] + height]

    # from the right to the left of the street: (aside, height) of the edges of each band
    water, low, high = ABOVE
    bands = [
        ("v_stone", (-outer, low), (-inner, high), STONE),
        ("v_stone", (-inner, high), (-inner, water), STONE * 0.6),
        ("pool_water", (-inner, water), (inner, water), RUNNING_WATER),
        ("v_stone", (inner, water), (inner, high), STONE * 0.6),
        ("v_stone", (inner, high), (outer, low), STONE),
    ]
    for i in range(len(places) - 1):
        for material, one, other, colour in bands:
            corners = [at(i, *one), at(i + 1, *one), at(i + 1, *other), at(i, *other)]
            uv = [(done[i], one[0]), (done[i + 1], one[0]), (done[i + 1], other[0]), (done[i], other[0])]
            mesh.quad(material, corners, uv, colour)


def lantern(spot):
    """On a bracket; the spot is at the foot of the facade, and faces the street.

    road/street_lamps.py finds the lit face by its size: 0.48 x 0.18 m.
    """
    panel, iron = spot.panel(0.6), WROUGHT_IRON
    u, z = 0.3, LANTERN_HEIGHT
    panel.box("light_pole", (u - 0.02, u + 0.02), (z + 0.55, z + 0.59), (0, BRACKET), iron)
    panel.quad("light_pole", [(u, z + 0.1, 0.0), (u, z + 0.14, 0.0), (u, z + 0.55, 0.5), (u, z + 0.5, 0.5)], iron)
    panel.quad("light_pole", [(u, z + 0.5, 0.5), (u, z + 0.55, 0.5), (u, z + 0.14, 0.0), (u, z + 0.1, 0.0)], iron)
    middle = BRACKET - 0.05
    panel.box("light_pole", (u - 0.26, u + 0.26), (z + 0.36, z + 0.55), (middle - 0.12, middle + 0.12), iron)
    glass = (u - 0.24, u + 0.24), (z, z + 0.36), (middle - 0.09, middle + 0.09)
    panel.box("v_lacquer", *glass, WARM_LIGHT * 0.7, sides="flrk")
    panel.box("lamp_neutral", *glass, WARM_LIGHT, sides="b")


def well(spot, _values, _rng):
    """Round wall, two posts and their beam."""
    mesh, centre, z = spot.mesh, spot.centre, spot.base
    foot, rim = np.r_[centre, z - 0.4], np.r_[centre, z + 0.95]
    mesh.tube("v_stone", foot, rim, 1.0, LIGHT_STONE * 0.8, 16)
    mesh.tube("pool_water", rim, rim + [0, 0, 0.01], 0.74, linear("10181a"), 16)
    along, _ = axes(spot.heading)
    for side in (-1, 1):
        mesh.block("v_stone", centre + along * side * 0.95, along, (0.16, 0.16), (z, z + 2.5), CONCRETE)
    mesh.block("v_stone", centre, along, (1.2, 0.18), (z + 2.5, z + 2.75), CONCRETE, underside=True)
    mesh.tube("light_pole", np.r_[centre, z + 1.5], np.r_[centre, z + 2.5], 0.015, WROUGHT_IRON, 5)
    return [Box(2.0, 2.0, 1.2)]


def facades_along(line, footprints, spacing):
    """Places for the lanterns, on one side of the street then on the other: (foot of the facade, heading)."""
    tree, found = shapely.STRtree(footprints), []
    places = resample(line, spacing)
    for k, (place, left) in enumerate(zip(places, to_the_left(tangents(places)), strict=True)):
        aside = left if k % 2 else -left
        sight = shapely.LineString([place, place + aside * SIGHT])
        walls = [sight.intersection(footprints[j]) for j in tree.query(sight, "intersects")]
        if walls and (distance := min(shapely.distance(shapely.Point(place), wall) for wall in walls)) > 1:
            found.append((place + aside * distance, np.degrees(np.arctan2(*-aside))))
    return found
