"""Images of the sheet of the shop signs: neutral signs, with the colours of the real ones but without any brand."""

import contextlib
from typing import NamedTuple

from PIL import Image, ImageDraw, ImageFont


class Fuel(NamedTuple):
    name: str
    price: str
    colour: str


FUELS = (
    Fuel("GAZOLE", "1.719", "f2c500"),
    Fuel("SP95-E10", "1.799", "4fb04a"),
    Fuel("SP98", "1.879", "2f8f3a"),
    Fuel("E85", "0.789", "3a8fd0"),
)


class Picture:
    """Image being drawn: size in pixels, y downwards."""

    def __init__(self, width, height, font):
        self.image = Image.new("RGB", (width, height))
        self.draw = ImageDraw.Draw(self.image)
        self.size = width, height
        self.font = str(font)

    def text(self, place, text, size, colour, weight=700, anchor="mm", widest=1e9):
        """Text brought down, if need be, to "widest" pixels."""
        for _ in range(40):
            font = ImageFont.truetype(self.font, size)
            with contextlib.suppress(OSError):  # font without variations
                font.set_variation_by_axes([weight])
            if self.draw.textlength(text, font=font) <= widest:
                break
            size = int(size * 0.96)
        self.draw.text(place, text, font=font, fill=colour, anchor=anchor)

    def fill(self, colour):
        self.draw.rectangle((0, 0, *self.size), fill=colour)

    def drop(self, x, y, r, colour):
        """Drop of petrol."""
        self.draw.ellipse((x - r, y - r * 0.6, x + r, y + r * 1.4), fill=colour)
        self.draw.polygon([(x - r * 0.93, y + r * 0.05), (x + r * 0.93, y + r * 0.05), (x, y - r * 1.75)], fill=colour)


def _prices(p):
    w, h = p.size
    p.fill("#4b4c4f")
    p.draw.rectangle((0, 0, w, h * 0.3), fill="#f4f3ef")
    p.drop(w * 0.5, h * 0.125, w * 0.13, "#c8201c")
    p.drop(w * 0.5, h * 0.14, w * 0.07, "#f4f3ef")
    p.text((w / 2, h * 0.25), "STATION", 52, "#3a3b3d", 800)
    for k, fuel in enumerate(FUELS):
        y = h * (0.335 + 0.125 * k)
        p.draw.rectangle((w * 0.07, y, w * 0.93, y + h * 0.108), fill="#141518")
        p.draw.rectangle((w * 0.07, y, w * 0.1, y + h * 0.108), fill="#" + fuel.colour)
        p.text((w * 0.13, y + h * 0.054), fuel.name, 36, "#e8e8e4", 700, "lm", w * 0.32)
        p.text((w * 0.9, y + h * 0.054), fuel.price, 58, "#ffffff", 700, "rm")
    p.text((w / 2, h * 0.885), "24h/24", 58, "#f4f3ef", 800)
    p.text((w / 2, h * 0.95), "CARTES · GONFLAGE", 26, "#c9c8c4", 600)


def _pump(p):
    w, h = p.size
    p.fill("#2c2d30")
    p.draw.rectangle((0, 0, w, h * 0.11), fill="#c8201c")
    p.text((w / 2, h * 0.055), "LIBRE-SERVICE", 40, "#ffffff", 800)
    p.draw.rounded_rectangle((w * 0.08, h * 0.14, w * 0.92, h * 0.40), 12, fill="#0d1a14")
    for y, unit, value in ((0.18, "€", "00.00"), (0.27, "litres", "00.00"), (0.355, "€ / l", "1.799")):
        p.text((w * 0.12, h * y), unit, 26, "#9fc7ae", 600, "lm")
        p.text((w * 0.88, h * y), value, 58, "#c9f5d6", 700, "rm")
    p.draw.rounded_rectangle((w * 0.1, h * 0.44, w * 0.42, h * 0.60), 8, fill="#50525a")
    for i in range(3):
        for j in range(4):
            key = (w * (0.13 + 0.09 * i), h * (0.455 + 0.034 * j), w * (0.195 + 0.09 * i), h * (0.48 + 0.034 * j))
            p.draw.rectangle(key, fill="#c9cbd0")
    p.draw.rectangle((w * 0.48, h * 0.46, w * 0.9, h * 0.49), fill="#101114")
    p.text((w * 0.69, h * 0.545), "CARTE", 34, "#f0c419", 800)
    for k, fuel in enumerate(FUELS):
        x = w * (0.09 + 0.21 * k)
        p.draw.rectangle((x, h * 0.66, x + w * 0.19, h * 0.74), fill="#" + fuel.colour)
        name, ink = fuel.name.replace("SP95-", ""), "#101010" if k == 0 else "#ffffff"
        p.text((x + w * 0.095, h * 0.70), name, 24, ink, 800, widest=w * 0.175)
    p.draw.rectangle((0, h * 0.80, w, h), fill="#b9bbbe")
    p.draw.rectangle((0, h * 0.80, w, h * 0.815), fill="#8b8d90")


def _lightning(p, corners):
    w, h = p.size
    p.draw.polygon([(w * x, h * y) for x, y in corners], fill="#2f9a56")


def _charger(p):
    w, h = p.size
    p.fill("#f1f1ee")
    p.draw.rounded_rectangle((w * 0.2, h * 0.16, w * 0.8, h * 0.34), 10, fill="#15181c")
    p.text((w / 2, h * 0.25), "300 kW", 54, "#7fe0a0", 700)
    p.text((w / 2, h * 0.09), "RECHARGE", 44, "#26282b", 800)
    for y, text in ((0.44, "CHARGE"), (0.49, "ULTRA"), (0.54, "RAPIDE")):
        p.text((w / 2, h * y), text, 34, "#55585c", 600)
    _lightning(p, [(0.54, 0.60), (0.36, 0.73), (0.49, 0.73), (0.45, 0.84), (0.65, 0.69), (0.52, 0.69)])


def _charger_totem(p):
    w, h = p.size
    p.fill("#f3f3f0")
    p.text((w / 2, h * 0.07), "RECHARGE", 46, "#2a2c2f", 800)
    _lightning(p, [(0.55, 0.10), (0.38, 0.16), (0.49, 0.16), (0.45, 0.215), (0.64, 0.145), (0.53, 0.145)])
    for y, backdrop, ink, name, price in (
        (0.30, "#f0c419", "#17181a", "RAPIDE", "0.39"),
        (0.37, "#1d56b0", "#ffffff", "ULTRA", "0.49"),
    ):
        p.draw.rectangle((w * 0.06, h * y, w * 0.94, h * (y + 0.062)), fill=backdrop)
        p.text((w * 0.1, h * (y + 0.031)), name, 30, ink, 700, "lm")
        p.text((w * 0.9, h * (y + 0.031)), price, 42, ink, 800, "rm")
    for a, b in (  # outline of the mountains
        ((0, 0.93), (0.22, 0.82)),
        ((0.22, 0.82), (0.4, 0.89)),
        ((0.4, 0.89), (0.66, 0.76)),
        ((0.66, 0.76), (1, 0.9)),
        ((0.1, 0.97), (0.5, 0.87)),
        ((0.5, 0.87), (0.9, 0.97)),
    ):
        p.draw.line((a[0] * w, a[1] * h, b[0] * w, b[1] * h), fill="#9aa0a5", width=5)


def _chevrons(p):
    w, h = p.size
    p.fill("#111214")
    step = h / 3
    for k in range(-2, 5):
        for shift, thickness in ((0, 26), (0.17, 26), (0.34, 12)):
            y = k * step * 0.5 + shift * step
            line = [(-20, y + step * 0.28), (w / 2, y), (w + 20, y + step * 0.28)]
            p.draw.line(line, fill="#f2f2ee", width=thickness, joint="curve")


def _advert(p):
    w, h = p.size
    for x in range(w):
        t = x / w
        p.draw.line((x, 0, x, h), fill=(int(40 + 190 * t), int(90 + 20 * t), int(190 - 20 * t)))
    p.text((w * 0.05, h * 0.28), "ENTRETIEN · PNEUS · RÉPARATION", 46, "#ffffff", 800, "lm")
    p.text((w * 0.05, h * 0.55), "toutes marques, sans rendez-vous", 34, "#ffffff", 500, "lm")
    for x in (0.74, 0.88):  # two wheels
        p.draw.ellipse((w * x - 58, h * 0.62 - 58, w * x + 58, h * 0.62 + 58), fill="#1b1c1f")
        p.draw.ellipse((w * x - 30, h * 0.62 - 30, w * x + 30, h * 0.62 + 30), fill="#b9bcc0")


def _medallion(p):
    w, h = p.size
    p.fill("#1b1b1d")
    p.draw.ellipse((8, 8, w - 8, h - 8), fill="#efece3")
    p.draw.ellipse((34, 34, w - 34, h - 34), fill="#1b1b1d")
    p.draw.polygon([(w * 0.5, h * 0.2), (w * 0.22, h * 0.68), (w * 0.78, h * 0.68)], fill="#efece3")
    p.draw.polygon([(w * 0.5, h * 0.33), (w * 0.34, h * 0.61), (w * 0.66, h * 0.61)], fill="#1b1b1d")
    p.text((w / 2, h * 0.79), "BIÈRE", 40, "#efece3", 800)


def _town(p):
    w, h = p.size
    p.draw.rounded_rectangle((0, 0, w, h), 20, fill="#ffffff")
    p.draw.rounded_rectangle((10, 10, w - 10, h - 10), 14, fill="#1b4f9c")
    p.text((w / 2, h * 0.2), "LE BOURG-D'OISANS", 62, "#ffffff", 800)
    for k, (text, size) in enumerate((("i", 74), ("P", 74), ("H", 74), ("€", 74), ("Bar", 44))):
        x = w * (0.12 + 0.19 * k)
        p.draw.rectangle((x - 48, h * 0.42, x + 48, h * 0.84), fill="#ffffff")
        p.text((x, h * 0.63), text, size, "#1b4f9c", 800)


def _banner(text, backdrop, ink, size=120, weight=800):
    def draw(p):
        w, h = p.size
        p.fill(backdrop)
        p.text((w / 2, h * 0.52), text, size, ink, weight, widest=w * 0.93)

    return draw


def _vertical(text, backdrop, ink):
    """One letter above the other."""

    def draw(p):
        w, h = p.size
        p.fill(backdrop)
        for k, letter in enumerate(text):
            place = (w / 2, h * (0.12 + 0.8 * (k + 0.5) / len(text)))
            p.text(place, letter, int(min(w * 0.8, 0.8 * h / len(text))), ink, 800)

    return draw


# name: (width, height in pixels, drawing)
IMAGES = {
    "price": (384, 1024, _prices),
    "pump": (384, 768, _pump),
    "charger": (384, 768, _charger),
    "charger_totem": (256, 1280, _charger_totem),
    "chevrons": (320, 1280, _chevrons),
    "advert": (1024, 384, _advert),
    "medallion": (384, 384, _medallion),
    "town": (1024, 384, _town),
    "fuels": (960, 160, _banner("CARBURANTS", "#5f534c", "#e02a24", 150)),
    "place": (720, 112, _banner("BOURG-D'OISANS", "#5f534c", "#f4f3ef", 84)),
    "cards": (128, 512, _vertical("CARTES", "#c8201c", "#ffffff")),
    "car_wash": (160, 768, _vertical("LAVAGE", "#c8201c", "#ffffff")),
    "tyres": (160, 768, _vertical("PNEUS", "#f0c419", "#17181a")),
    "offer": (160, 768, _vertical("OUVERT", "#1d56b0", "#ffffff")),
    "garage": (1200, 128, _banner("GARAGE DE L'OISANS", "#17181a", "#f4f3ef", 100)),
    "service": (640, 128, _banner("AUTOMOBILES", "#17181a", "#f4f3ef", 84, 500)),
    "brewery": (880, 150, _banner("BRASSERIE & BOUTIQUE", "#1b1b1d", "#efece3", 80)),
    "brewed": (880, 90, _banner("bières brassées sur place", "#1b1b1d", "#cfcabd", 56, 500)),
    "bakery": (640, 130, _banner("BOULANGERIE", "#1b1b1d", "#f0efe9", 88)),
    "pastry": (560, 130, _banner("PÂTISSERIE", "#1b1b1d", "#f0efe9", 88)),
    "sell": (512, 256, _banner("À VENDRE", "#f4f3ee", "#17181a", 104)),
    "control": (768, 256, _banner("CONTRÔLE TECHNIQUE", "#eef4f8", "#1f6fa8", 70)),
    "furniture": (768, 256, _banner("← LA MENUISERIE", "#c02a26", "#ffffff", 84)),
    "materials": (1024, 256, _banner("MATÉRIAUX", "#f4f1e6", "#e39b1c", 168)),
    "trade": (1536, 192, _banner("MATÉRIAUX DE CONSTRUCTION", "#f4f3ee", "#c0242a", 110)),
    "garden": (768, 256, _banner("JARDINERIE", "#1f7a63", "#ffffff", 120)),
    "decor": (768, 128, _banner("DÉCORATION", "#33251c", "#e9dcc0", 92)),
    "hotel": (512, 512, _banner("ÉPICERIE", "#1f7a45", "#ffffff", 100)),
    "station": (960, 160, _banner("STATION-SERVICE", "#1c4fa3", "#ffffff", 104)),
    "fuel": (960, 160, _banner("CARBURANTS", "#ecebe7", "#1c4fa3", 140)),
    "concrete": (512, 1024, _banner("BÉTON", "#f3f3f0", "#1f6fa8", 150)),
    # lower than all the others: they come last on the sheet, and the others keep their place
    "fuel_red": (560, 88, _banner("CARBURANTS", "#ecebe7", "#c8201c", 80)),
    "relay": (520, 88, _banner("ÉPICERIE - PRESSE", "#17181a", "#f0efe9", 50)),
    "groceries": (520, 88, _banner("ALIMENTATION", "#7a2348", "#f4f3ef", 64)),
}


def draw_image(name, font):
    width, height, drawing = IMAGES[name]
    picture = Picture(width, height, font)
    drawing(picture)
    return picture.image
