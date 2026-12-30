"""Sheet of all the shop signs: lines of text, then the images of sign_images.py. One texture for the whole route."""

from typing import NamedTuple

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from workshop.village.drawing.colours import linear
from workshop.village.drawing.sign_images import IMAGES, draw_image

WIDTH = 2048  # pixels, like the numbers below
LINE = 96
LETTERS = 64
GAP = 4  # between the images
BACKGROUND = (42, 38, 36)
DARK_WOOD = "2a2624"
BACKDROPS = {
    "SUPERMARCHÉ": "5a2716",
    "CADEAUX": "1f6b41",
    "POSTE": "e0ad18",
    "PHARMACIE": "2c7a4a",
    "BANQUE": "e9e4d6",
    "AGENCE IMMOBILIÈRE": "1f7a5c",
    "IMMOBILIER": "1f7a5c",
    "PRESSE": "d8b01c",
    "OFFICE DE TOURISME": "2d5f86",
    "SKI": "24457a",
    "LOCATION - SPORTS": "24457a",
    "SPORTS - LOCATION": "24457a",
    "BUREAU DES GUIDES": "a32a24",
    "ÉCOLE DE SKI": "a32a24",
    "SPORTS": "24457a",
    "BOULANGERIE": "7a4a26",
    "ÉGLISE": "2f5f9a",
    "STATION-SERVICE": "1c4fa3",
    "STATION": "1c4fa3",
}  # colour of the shop signs; dark wood for the others


class Patch(NamedTuple):
    """Rectangle of the sheet, in shares of its width and height, v upwards."""

    u: float
    v: float
    width: float
    height: float

    def corners(self):
        u, v, width, height = self
        return [(u, v), (u + width, v), (u + width, v + height), (u, v + height)]


class SignSheet:
    def __init__(self, texts, font, output):
        """Draws the sheet in the file "output", if there is one."""
        self.texts, self.images = {}, {}
        lines, top = self._arrange_texts(sorted(texts), ImageFont.truetype(str(font), LETTERS))
        images, bottom = self._arrange_images(top)
        height = 2 ** int(np.ceil(np.log2(bottom)))
        self.proportions = WIDTH / height
        sheet = Image.new("RGB", (WIDTH, height), BACKGROUND)
        for name, box in images.items():
            sheet.paste(draw_image(name, font), box[:2])
            self.images[name] = self._area(box, height)
        draw = ImageDraw.Draw(sheet)
        for text, box in lines.items():
            self._write(draw, text, box, ImageFont.truetype(str(font), LETTERS))
            self.texts[text] = self._area(box, height)
        if output:
            sheet.save(output)

    @staticmethod
    def _area(box, height):
        x, y, w, h = box
        return Patch(x / WIDTH, 1 - (y + h) / height, w / WIDTH, h / height)

    @staticmethod
    def _arrange_texts(texts, font):
        """Boxes (x, y, width, height) of the texts, and the bottom of the last line."""
        boxes, x, y = {}, 0, 0
        for text in texts:
            width = int(font.getlength(text)) + 40
            if x + width > WIDTH:
                x, y = 0, y + LINE
            boxes[text] = (x, y, width, LINE)
            x += width
        return boxes, y + LINE

    @staticmethod
    def _arrange_images(top):
        """Boxes of the images, the tallest first, and the bottom of the last row."""
        boxes, x, y, tallest = {}, 0, top, 0
        for name, (width, height, _) in sorted(IMAGES.items(), key=lambda item: (-item[1][1], item[0])):
            if x + width + GAP > WIDTH:
                x, y, tallest = 0, y + tallest + GAP, 0
            boxes[name] = (x, y, width, height)
            x += width + GAP
            tallest = max(tallest, height)
        return boxes, y + tallest

    @staticmethod
    def _write(draw, text, box, font):
        x, y, width, height = box
        backdrop = BACKDROPS.get(text, DARK_WOOD)
        dark = int(backdrop[:2], 16) + int(backdrop[2:4], 16) < 330
        draw.rectangle((x, y, x + width - 1, y + height - 1), fill="#" + backdrop)
        ink = (238, 232, 218) if dark else (30, 40, 70)
        draw.text((x + width / 2, y + height / 2), text, font=font, fill=ink, anchor="mm")


def stick_image(panel, name, u, v, width, height, d):
    """Sticks an image of sign_images.py on a panel, at the distance d."""
    corners = [(u, v, d), (u + width, v, d), (u + width, v + height, d), (u, v + height, d)]
    panel.quad("shop_signs", corners, np.ones(3), panel.mesh.signs.images[name].corners())


def shop_sign(panel, u, v, width, height, text):
    """Board with its text; without text, a plain light panel."""
    text = text.strip()
    thickness = 0.1 + (0.07 if text else 0)
    material = "v_plaster" if text in BACKDROPS else "v_wood"
    backdrop = linear(BACKDROPS.get(text, DARK_WOOD))
    panel.box(material, (u, u + width), (v, v + height), (0.02, thickness), backdrop)
    if not text:
        inside = (u + 0.06, u + width - 0.06), (v + 0.06, v + height - 0.06)
        panel.face("v_plaster", *inside, 0.108, linear("b8894a"))
        return
    area, d = panel.mesh.signs.texts[text], 0.108 + 0.07
    proportions = area.width / area.height * panel.mesh.signs.proportions
    w = min(width * 0.94, height * 0.9 * proportions)
    h = min(height * 0.9, w / proportions * 1.7)
    x, y = u + (width - w) / 2, v + (height - h) / 2
    panel.quad("shop_signs", [(x, y, d), (x + w, y, d), (x + w, y + h, d), (x, y + h, d)], np.ones(3), area.corners())
