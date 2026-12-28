"""Buildings of BD TOPO drawn one by one instead of from the laser survey: number -> function (mesh, ground)."""

from workshop.village.landmarks import collegiate, statue


def _drawn_with_another(_mesh, _ground):
    """Nothing: the building is a part of another landmark."""


LANDMARKS = {
    "BATIMENT0000000314796828": collegiate.draw,  # its nave
    "BATIMENT0000000314796827": _drawn_with_another,  # its front, with the two towers
    "BATIMENT0000000314796825": statue.draw,
}
