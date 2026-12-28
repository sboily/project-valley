"""Draws the tunnels and the galleries of the route: lining, lighting, equipment and portals."""

from workshop.road.structure import Structure
from workshop.road.tunnels.equipment import equip, hang_lamps
from workshop.road.tunnels.gallery import Gallery
from workshop.road.tunnels.portals import Portal
from workshop.road.tunnels.shape import GALLERY, MODERN, ROCK
from workshop.road.tunnels.vault import line_tunnel
from workshop.signs import panels


def build_tunnels(route, tile_facets, tile, atlas, say):
    """tile_facets: {tile: {group: Facets}}; atlas: sheet of the signs, on which those of the tunnels are added."""
    panels.emergency_call(atlas)
    for rank, (start, end, look, name) in enumerate(route.tunnels):
        structure = Structure(route, tile_facets, tile, start, end)
        if look == GALLERY:
            Gallery(structure, route.ground).build()
            continue
        line_tunnel(structure, look, 100 + 10 * rank)
        hang_lamps(structure, look)
        if look == MODERN:
            equip(structure, atlas)
        for at_start in (True, False):
            Portal(structure, at_start, look == ROCK).build(atlas, name)
    lengths = (
        f"{name or 'unnamed'} ({look}, {(end - start) * route.step:.0f} m)" for start, end, look, name in route.tunnels
    )
    say("tunnels:", ", ".join(lengths))
