"""Last cell of the sheet: three designs of wheels, and the wood of the picnic tables."""

import numpy as np
from PIL import Image, ImageDraw

from workshop.cars.sheet import CELL, CENTRES, RIM

QUARTER = CELL // 2  # each of them takes a quarter of the cell; the wood is in the top right one
RUBBER, DARK = ((20, 20, 21), (215, 0, 128)), ((13, 13, 14), (190, 0, 60))
METAL, SHADE = ((164, 166, 170), (62, 215, 128)), ((92, 94, 97), (90, 200, 108))
STEEL, CAP = ((58, 59, 61), (110, 120, 120)), ((150, 152, 155), (90, 150, 140))


class _Wheel:
    def __init__(self, images, centre):
        self.draws, self.centre = [ImageDraw.Draw(image) for image in images], np.array(centre)

    def disc(self, radius, surface, centre=(0, 0)):
        x, y = self.centre + centre
        for draw, fill in zip(self.draws, surface, strict=True):
            draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=fill)

    def spoke(self, angles, radii, surface):
        """Four corners: two near the hub, two near the rim; angles and radii go together."""
        corners = [
            tuple(self.centre + r * np.array([np.cos(a), np.sin(a)])) for a, r in zip(angles, radii, strict=True)
        ]
        for draw, fill in zip(self.draws, surface, strict=True):
            draw.polygon(corners, fill=fill)

    def tyre(self):
        self.disc(250, RUBBER)
        for radius, tone in ((232, 25), (226, 17), (196, 24), (190, 18)):  # ribs of the side
            self.disc(radius, ((tone, tone, tone + 1), (205, 0, 128)))

    def nuts(self, count, radius, surface):
        for angle in np.arange(count) * 2 * np.pi / count:
            self.disc(6, surface, radius * np.array([np.cos(angle), np.sin(angle)]))


def _alloy(wheel, count, half_near, half_far):
    """Rim with `count` spokes, given by their half angles near the hub and near the rim."""
    wheel.tyre()
    wheel.disc(RIM, METAL)
    wheel.disc(RIM - 12, SHADE)
    wheel.disc(RIM - 20, DARK)
    wheel.disc(98, ((40, 40, 42), (120, 160, 70)))  # brake
    wheel.disc(60, DARK)
    for angle in np.arange(count) * 2 * np.pi / count + 0.3:
        for grown, surface in ((1.35, SHADE), (1.0, METAL)):
            near, far = half_near * grown, half_far * grown
            wheel.spoke((angle - near, angle + near, angle + far, angle - far), (36, 36, RIM - 8, RIM - 8), surface)
    wheel.disc(48, METAL)
    wheel.nuts(5, 33, DARK)
    wheel.disc(19, SHADE)


def _steel(wheel):
    """Painted steel with round holes, and a small cap."""
    wheel.tyre()
    wheel.disc(RIM, CAP)
    wheel.disc(RIM - 10, STEEL)
    for angle in np.arange(12) * 2 * np.pi / 12:
        wheel.disc(17, DARK, 128 * np.array([np.cos(angle), np.sin(angle)]))
    wheel.disc(92, CAP)
    wheel.disc(84, STEEL)
    wheel.nuts(5, 62, CAP)
    wheel.disc(40, CAP)


def draw_wheels_and_wood(wood):
    colour = Image.new("RGB", (CELL, CELL), RUBBER[0])
    finish = Image.new("RGB", (CELL, CELL), RUBBER[1])
    wheels = [_Wheel((colour, finish), centre) for centre in CENTRES]
    _alloy(wheels[0], 5, 0.34, 0.17)
    _alloy(wheels[1], 11, 0.17, 0.055)
    _steel(wheels[2])
    colour.paste(wood.resize((QUARTER, QUARTER)).convert("RGB"), (QUARTER, 0))
    ImageDraw.Draw(finish).rectangle((QUARTER, 0, CELL, QUARTER), fill=(215, 0, 128))
    colour.putalpha(0)
    finish.putalpha(255)
    return colour, finish
