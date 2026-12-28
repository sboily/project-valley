"""Pieces of images drawn for the cars of the players, in place of photos of uncertain origin.

Each function takes a width and a height in pixels. Everything is drawn a few times larger, then reduced.
"""

import numpy as np
from PIL import Image, ImageDraw

DEEP_BLACK = (6, 6, 6)
CLEAR, AMBER, PALE_AMBER = (170, 172, 176), (150, 70, 12), (160, 80, 12)  # glasses of the lamps


def plain(width, height, colour):
    return Image.new("RGB", (width, height), colour)


def _disc(draw, x, y, radius, **style):
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), **style)


def _towards(x, y, angle, start, end):
    """Segment that leaves the point (x, y) in this direction, between two distances."""
    c, s = np.cos(angle), np.sin(angle)
    return x + c * start, y + s * start, x + c * end, y + s * end


def dials(width, height):
    """Instrument cluster: rev counter and speedometer."""
    scale = 4
    image = Image.new("RGB", (width * scale, height * scale), (10, 10, 11))
    draw = ImageDraw.Draw(image)
    radius = min(width * 0.23, height * 0.42) * scale
    y = height * 0.52 * scale
    for x, numbers, red_from in ((width * 0.27 * scale, 8, 6), (width * 0.73 * scale, 12, 99)):
        _disc(draw, x, y, radius, fill=(18, 18, 20), outline=(150, 150, 152), width=int(radius * 0.05))
        for k in range(numbers * 2 + 1):
            angle = -np.radians(225 - 270 * k / (2 * numbers))
            inner = 0.74 if k % 2 == 0 else 0.82
            draw.line(
                _towards(x, y, angle, radius * inner, radius * 0.9),
                fill=(230, 60, 40) if k / 2 >= red_from else (235, 235, 230),
                width=max(1, int(radius * 0.035)),
            )
        needle = _towards(x, y, -np.radians(222), 0, radius * 0.7)
        draw.line(needle, fill=(255, 90, 30), width=int(radius * 0.05))
        _disc(draw, x, y, radius * 0.12, fill=(40, 40, 42))
    screen = (width * 0.475 * scale, height * 0.64 * scale, width * 0.525 * scale, height * 0.76 * scale)
    draw.rectangle(screen, fill=(70, 44, 14))
    return image.resize((width, height), Image.LANCZOS)


def rear_light(width, height, glasses):
    """Ribbed red lens and rows of diodes. glasses: start and end of the others, as shares of the width, and colour."""
    scale = 3
    image = Image.new("RGB", (width * scale, height * scale), (118, 6, 8))
    draw = ImageDraw.Draw(image)
    for start, end, colour in glasses:
        draw.rectangle((start * width * scale, 0, end * width * scale, height * scale), fill=colour)
    pitch = max(5, height // 9) * scale  # between two diodes
    for y in range(pitch // 2, height * scale, pitch):
        draw.line((0, y + pitch // 2, width * scale, y + pitch // 2), fill=(60, 4, 6), width=scale)
        for x in range(pitch // 2 + (y // pitch % 2) * pitch // 2, width * scale, pitch):
            glass = image.getpixel((min(x, width * scale - 1), min(y, height * scale - 1)))
            _disc(draw, x, y, pitch * 0.32, fill=tuple(min(255, int(v * 1.55 + 14)) for v in glass))
    return image.resize((width, height), Image.LANCZOS)


def underbody(width, height):
    """Dark ribbed sheet metal and the exhaust line."""
    random = np.random.default_rng(4)
    metal = np.full((height, width, 3), 24.0) + random.normal(0, 2, (height, width, 1))
    metal[:: max(6, height // 14)] += 7
    image = Image.fromarray(metal.clip(0, 255).astype("u1"))
    draw = ImageDraw.Draw(image)
    exhaust = ((0.15, 0.46), (0.45, 0.46), (0.55, 0.56), (0.95, 0.56))
    draw.line([(width * x, height * y) for x, y in exhaust], fill=(66, 62, 58), width=max(2, height // 26))
    draw.rounded_rectangle((width * 0.62, height * 0.48, width * 0.80, height * 0.64), 5, fill=(72, 68, 64))
    return image


def tyre_with_disc(width, height):
    """Side of a tyre; in the middle, the drilled brake disc."""
    scale = 3
    image, draw, centre = _sidewall(width, height, scale)
    _disc(draw, centre, centre, 0.60 * centre, fill=(176, 174, 170))
    for radius in np.arange(0.36, 0.6, 0.03):
        _disc(draw, centre, centre, radius * centre, outline=(160, 158, 154), width=scale)
    _disc(draw, centre, centre, 0.33 * centre, fill=(120, 119, 116))
    _disc(draw, centre, centre, 0.12 * centre, fill=(60, 60, 60))
    for k in range(36):
        angle, radius = k * np.pi / 18, (0.40, 0.46, 0.52)[k % 3]
        x, y = centre + np.cos(angle) * radius * centre, centre + np.sin(angle) * radius * centre
        _disc(draw, x, y, 3 * scale, fill=(50, 50, 50))
    return image.resize((width, height), Image.LANCZOS)


def tyre_with_tread(width, height):
    """Side of a tyre; in the middle, a piece of tread."""
    image = _sidewall(width, height, scale=3)[0].resize((width, height), Image.LANCZOS)
    image.paste(tread(int(width * 0.43), int(height * 0.56)), (int(width * 0.295), int(height * 0.17)))
    return image


def _sidewall(width, height, scale):
    image = Image.new("RGB", (width * scale, height * scale), DEEP_BLACK)
    draw = ImageDraw.Draw(image)
    centre = width * scale / 2
    _disc(draw, centre, centre, 0.985 * centre, fill=(30, 30, 31))
    for radius in (0.965, 0.93, 0.88, 0.82, 0.795):
        _disc(draw, centre, centre, radius * centre, outline=(42, 42, 43), width=scale * 2)
    for angle in np.arange(0, 2 * np.pi, 0.045):
        c, s = np.cos(angle) * centre, np.sin(angle) * centre
        rib = centre + c * 0.945, centre + s * 0.945, centre + c * 0.98, centre + s * 0.98
        draw.line(rib, fill=(12, 12, 12), width=scale * 2)
    _disc(draw, centre, centre, 0.775 * centre, fill=DEEP_BLACK)
    return image, draw, centre


def tread(width, height):
    """Three grooves and slanted sipes, rolling downwards."""
    scale = 3
    image = Image.new("RGB", (width * scale, height * scale), (34, 34, 35))
    draw = ImageDraw.Draw(image)
    pitch = max(7, width // 9) * scale
    for y in range(-height * scale, height * scale * 2, pitch):
        for start, end in ((0.0, 0.22), (0.30, 0.48), (0.52, 0.70), (0.78, 1.0)):
            slope = pitch * (0.8 if start < 0.5 else -0.8)
            sipe = start * width * scale, y, end * width * scale, y + slope
            draw.line(sipe, fill=(12, 12, 12), width=scale * 2)
    for x in (0.25, 0.5, 0.75):
        groove = x * width * scale, 0, x * width * scale, height * scale
        draw.line(groove, fill=(7, 7, 7), width=int(width * scale * 0.045))
    return image.resize((width, height), Image.LANCZOS)


def lying_tread(width, height):
    return tread(height, width).transpose(Image.ROTATE_90)
