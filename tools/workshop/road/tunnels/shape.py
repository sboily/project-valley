"""Looks and dimensions of the tunnels, shared by everything that draws them.

Five looks, chosen after the real structure: rock (old bores, stone portal), sprayed (sprayed concrete), concrete (vault
cast ring by ring), modern (light tiles, safety equipment) and gallery (avalanche gallery open onto the valley).
"""

import numpy as np

from workshop.road.structure import Section

ROCK, SPRAYED, CONCRETE, MODERN, GALLERY = "rock", "sprayed", "concrete", "modern", "gallery"
OLD_BORES = ("Infernet", "Commères", "Freney", "Barrage", "Besse")

VAULT_HEIGHT = 5.6  # top of the vault above the road (m)
PAVEMENT = 0.9  # from the edge of the road to the wall (m)
SPRING_HEIGHT = 2.6  # height of the side walls, where the vault starts (m)
OVERHANG = 1.1  # reach of the portals out of the terrain (m)
PORTAL_DEPTH = 7.0  # depth of the portal block (m)
TILED_HEIGHT = 3.2  # height of the tiles in modern tunnels (m)
KERB_HEIGHT = 0.16  # m


def look_of(name, avalanche_gallery):
    """How a tunnel looks, from its name in OpenStreetMap."""
    if avalanche_gallery:
        return GALLERY
    if any(word in name for word in OLD_BORES):
        return ROCK
    if "Chambon" in name:
        return MODERN
    return SPRAYED if "Ardois" in name else CONCRETE


def vault_section(half_openings, points=30):
    """Inner section from left to right, for these half widths between the walls (one per section along the tunnel).

    The normals look inwards; the distance for the texture is folded at the top.
    """
    rise = VAULT_HEIGHT - SPRING_HEIGHT
    first = np.arcsin((TILED_HEIGHT - SPRING_HEIGHT) / rise)
    angle = np.r_[0, first / 2, np.linspace(first, np.pi - first, points), np.pi - first / 2, np.pi]
    wall = np.array([0.16, 0.75, 1.35, 1.95])
    offset = np.r_[np.ones(4), np.cos(angle), -np.ones(4)]
    height = np.r_[wall, SPRING_HEIGHT + rise * np.sin(angle), wall[::-1]]
    mean = float(np.mean(half_openings))
    normal_offset = np.r_[-np.ones(4), -np.cos(angle) / mean, np.ones(4)]
    normal_height = np.r_[np.zeros(4), -np.sin(angle) / rise, np.zeros(4)]
    norm = np.hypot(normal_offset, normal_height)
    unrolled = np.r_[0, np.cumsum(np.hypot(np.diff(offset * mean), np.diff(height)))]
    offset = half_openings[:, None] * offset
    return Section(
        offset,
        np.broadcast_to(height, offset.shape),
        normal_offset / norm,
        normal_height / norm,
        np.minimum(unrolled, unrolled[-1] - unrolled),
    )
