"""Inside of the bored tunnels: lining, outer shell, pavements, reflectors, and what stops the car."""

from dataclasses import dataclass

import numpy as np

from workshop.road.structure import PLAIN_CONCRETE, Paint, Section, every_few, lay_pavement
from workshop.road.tunnels.shape import (
    KERB_HEIGHT,
    MODERN,
    OVERHANG,
    PAVEMENT,
    ROCK,
    SPRAYED,
    TILED_HEIGHT,
    VAULT_HEIGHT,
    vault_section,
)

LAWN = Paint("lawn", False, 1 / 3.0)
BETWEEN_REFLECTORS = 8.0  # m


@dataclass(frozen=True)
class Roughness:
    material: str
    depth: float  # of the bumps (m)
    smooth_ends: float  # length without bumps at each end (m)


ROUGHNESS = {ROCK: Roughness("tun_rock", 0.62, 5.5), SPRAYED: Roughness("tun_sprayed", 0.22, 1.5)}


def noise(x, y, seed):
    """Continuous noise between 0 and 1, seamless from one tile to the next."""
    values = np.random.default_rng(seed).random((256, 256))
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = x - i, y - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)

    def corner(di, dj):
        return values[(i + di) % 256, (j + dj) % 256]

    return (corner(0, 0) * (1 - u) + corner(1, 0) * u) * (1 - v) + (corner(0, 1) * (1 - u) + corner(1, 1) * u) * v


def _bumpy(tunnel, along, section, unrolled, roughness, seed):
    """The same section with the bumps of the rock or of the sprayed concrete."""
    s, u = np.meshgrid(along, unrolled, indexing="ij")
    bumps = (
        0.5 * noise(s / 3.2, u / 2.3, seed)
        + 0.32 * noise(s / 1.5 + 7, u / 1.2, seed + 1)
        + 0.18 * noise(s / 0.8, u / 0.75 + 3, seed + 2)
    )
    to_exit = np.minimum(along - tunnel.start, tunnel.end - along)
    inside = np.clip((to_exit - roughness.smooth_ends) / 1.2, 0, 1)[:, None]
    above_foot = np.clip((section.height - 0.16) / 0.8, 0.25, 1)
    bumps = np.clip((bumps - 0.28) / 0.5, 0, 1) * roughness.depth * inside * above_foot
    return Section(
        section.offset - section.normal_offset * bumps,
        section.height - section.normal_height * bumps,
        section.normal_offset,
        section.normal_height,
        unrolled,
    )


def _rows(section, rows):
    """The section, for some of the places along the tunnel."""
    return section._replace(offset=section.offset[rows], height=section.height[rows])


def _line_with_bumps(tunnel, look, along, section, unrolled, seed):
    roughness = ROUGHNESS[look]
    bumpy = _bumpy(tunnel, along, section, unrolled, roughness, seed)
    paint = Paint(roughness.material)
    if look != ROCK or tunnel.length <= 30:
        tunnel.sheet(paint, along, bumpy, relief=True)
        return
    # first metres lined with stone
    to_exit = np.minimum(along - tunnel.start, tunnel.end - along)
    inside = np.flatnonzero(~(to_exit < roughness.smooth_ends + 0.4))
    rock = slice(max(inside[0] - 1, 0), inside[-1] + 2)
    tunnel.sheet(paint, along[rock], _rows(bumpy, rock), relief=True)
    for end in (slice(None, inside[0]), slice(inside[-1] + 1, None)):
        tunnel.sheet(Paint("tun_stone"), along[end], _rows(section, end))


def _line_smoothly(tunnel, look, along, section):
    """Tiles or concrete up to TILED_HEIGHT, then the vault."""
    above = np.flatnonzero(~(section.height[0] <= TILED_HEIGHT + 1e-6))
    walls = Paint("tun_tiles" if look == MODERN else "tun_vault")
    for wall in (slice(0, above[0]), slice(above[-1] + 1, None)):
        tunnel.sheet(walls, along, section.between(wall))
    tunnel.sheet(Paint("tun_vault"), along, section.between(slice(above[0] - 1, above[-1] + 2)))


def _lay_clearance(tunnel, along, step, section, unrolled, bumps):
    """Simplified lining for the collisions, `bumps` metres inside the smooth one."""
    rows = every_few(along, max(1, round(4.5 / step)))
    count = section.offset.shape[1]
    points = np.r_[0, 3, np.linspace(5, count - 6, 9).round().astype(int), count - 4, count - 1]
    inner = Section(
        (section.offset - section.normal_offset * bumps)[rows],
        (section.height - section.normal_height * bumps)[rows],
        section.normal_offset,
        section.normal_height,
        unrolled,
    )
    tunnel.sheet(Paint("concrete"), along[rows], inner.between(points), group="clearance")


def _lay_outer_shell(tunnel, look, along, half_opening, thickness):
    """Stops the sun and closes the relief."""
    half_width, top = half_opening + thickness, VAULT_HEIGHT + thickness
    paint = Paint("tun_stone") if look == ROCK else Paint("concrete", False, PLAIN_CONCRETE)
    for side in (1, -1):
        tunnel.band(paint, along, (side * half_width, -1.6), (side * half_width, top), (side, 0))
    tunnel.band(LAWN, along, (half_width, top), (-half_width, top), (0, 1))


def lay_reflector(tunnel, along, side):
    """Small light block on the kerb."""
    offset = side * (tunnel.frame(along).half_width + 0.07)
    tunnel.block_along("delineator", along, offset, (KERB_HEIGHT, 0.235), (0.06, 0.035))


def places_of_reflectors(tunnel):
    first = np.ceil(tunnel.start / BETWEEN_REFLECTORS) * BETWEEN_REFLECTORS
    return np.arange(first, tunnel.end, BETWEEN_REFLECTORS)


def line_tunnel(tunnel, look, seed):
    """Lining, shell and pavements of a bored tunnel. seed: of its bumps."""
    rough = look in ROUGHNESS
    step = 0.75 if rough else 1.5
    start, end = tunnel.start - OVERHANG, tunnel.end + OVERHANG
    along = np.linspace(start, end, max(4, int((end - start) / step)) + 1)
    half_opening = tunnel.frames(along).half_width + PAVEMENT
    section = vault_section(half_opening, 38 if rough else 30)
    unrolled = np.r_[0, np.cumsum(np.hypot(np.diff(section.offset[0]), np.diff(section.height[0])))]
    if rough:
        _line_with_bumps(tunnel, look, along, section, unrolled, seed)
        bumps, thickness = ROUGHNESS[look].depth * 0.6, ROUGHNESS[look].depth + 0.15
    else:
        _line_smoothly(tunnel, look, along, section)
        bumps, thickness = 0.0, 0.5
    _lay_clearance(tunnel, along, step, section, unrolled, bumps)
    _lay_outer_shell(tunnel, look, along, half_opening, thickness)
    for side in (1, -1):
        lay_pavement(tunnel, along, side, half_opening - PAVEMENT, half_opening + thickness)
        for place in places_of_reflectors(tunnel):
            lay_reflector(tunnel, place, side)
