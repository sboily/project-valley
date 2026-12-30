"""Drawings of the signs that carry names, numbers or distances. Each function returns its name in the atlas."""

import math
from typing import NamedTuple

import numpy as np

from workshop.signs.atlas import BLACK, GREEN, RED, WHITE, YELLOW

LETTERING = (236, 234, 226)  # on the stone of the old portals


class Exit(NamedTuple):
    """A branch of a roundabout, on its advance direction sign."""

    angle: float  # degrees, 0 = straight on, positive to the right
    destinations: list
    number: str
    main: bool  # the route itself


def _road_colours(number):
    """Colours of the number of a road: national or departmental."""
    return (RED, WHITE) if number[0] == "N" else (YELLOW, BLACK)


def built_up_area(atlas, name, leaving):
    """Sign at the entrance of a town or a village, or crossed out at its exit."""
    key = f"{'EB20' if leaving else 'EB10'}|{name}"
    if key in atlas.cells:
        return key
    real_width = min(2.4, max(1.3, 0.115 * len(name) + 0.35))
    width, height = int(real_width * 130), 62
    canvas = atlas.canvas(width, height)
    canvas.panel(0, 12, WHITE)
    canvas.panel(3, 10, RED)
    canvas.panel(13, 6, WHITE)
    canvas.text((width, height + 3), name, 62, BLACK, 700, width=2 * width - 50)
    if leaving:
        canvas.draw.line((8, 2 * height - 8, 2 * width - 8, 8), fill=RED, width=11)
    atlas.add(key, canvas, real_width, real_width * height / width)
    return key


def milestone(atlas, road, kilometre):
    key = f"PR|{road}|{kilometre}"
    canvas = atlas.canvas(28, 46)
    colour, ink = _road_colours(road)
    canvas.draw.pieslice((0, 0, 56, 56), 180, 360, fill=colour)
    canvas.draw.rectangle((0, 27, 56, 36), fill=colour)
    canvas.draw.rectangle((0, 36, 56, 92), fill=WHITE)
    canvas.text((28, 24), road, 17, ink, 800, width=50)
    canvas.text((28, 64), str(kilometre), 34, BLACK, 800)
    atlas.add(key, canvas, 0.42, 0.69)
    return key


def direction(atlas, key, destinations, number, left):
    """Advance direction sign: arrow, road number, destinations (the most important ones in capitals)."""
    width = 300
    height = max(34 * len(destinations) + (30 if number else 0) + 22, 84)
    canvas = atlas.canvas(width, height)
    canvas.panel(0, 14, BLACK)
    canvas.panel(5, 11, WHITE)
    side = -1 if left else 1
    x, y = 62 if left else 2 * width - 62, height
    canvas.arrow([(x - side * 26, y + 30), (x - side * 26, y - 4), (x + side * 8, y - 4)], 17, BLACK, 2.4)
    x, y = 118 if left else 22, 14
    if number:
        colour, ink = _road_colours(number)
        length = 24 + 21 * len(number)
        canvas.draw.rounded_rectangle((x, y + 4, x + length, y + 50), 6, fill=colour)
        middle = x + length / 2, y + 29
        canvas.text(middle, f"{number[0]} {number[1:]}", 34, ink, 800, width=length - 10)
        y += 60
    for text in destinations:
        canvas.text((x, y + 35), text, 50 if text.isupper() else 42, BLACK, 700, "lm", 2 * width - 150)
        y += 68
    atlas.add(key, canvas, 2.5, 2.5 * height / width)
    return key


def mountain_pass(atlas, name, altitude):
    """At the top of a road: name of the pass and its altitude (m)."""
    key = f"col|{name}"
    width, height = 260, 96
    canvas = atlas.canvas(width, height)
    canvas.panel(0, 12, BLACK)
    canvas.panel(4, 9, WHITE)
    canvas.text((width, 66), name, 58, BLACK, 800, width=2 * width - 40)
    canvas.text((width, 136), f"altitude {altitude} m", 44, BLACK, 700)
    atlas.add(key, canvas, 2.6, 2.6 * height / width)
    return key


def roundabout_diagram(atlas, key, exits):
    """Advance direction sign of a roundabout: ring and branches, with the destinations. White on green."""
    width, height = 450, 300
    canvas = atlas.canvas(width, height)
    draw = canvas.draw
    canvas.panel(0, 18, WHITE)
    canvas.panel(6, 14, GREEN)
    centre, radius = np.array([width, 350]), 74
    x, y = width, 350
    draw.line((x, y + radius, x, 2 * height - 22), fill=WHITE, width=30)
    for size, colour in ((radius + 14, WHITE), (radius - 14, GREEN)):
        draw.ellipse((x - size, y - size, x + size, y + size), fill=colour)
    for branch in exits:
        angle = math.radians(np.clip(branch.angle, -125, 125))
        away = np.array([math.sin(angle), -math.cos(angle)])
        tip = centre + away * (radius + (72 if branch.main else 58))
        canvas.arrow([centre + away * radius, tip], 28 if branch.main else 16, WHITE, 1.9 if branch.main else 2.3)
        _write_branch(canvas, branch, tip, away[0], width - radius - 50)
    atlas.add(key, canvas, 3.4, 3.4 * height / width)
    return key


def _write_branch(canvas, branch, tip, sideways, longest):
    """Number and destinations of a branch: against the edge of the sign, or above the arrow that goes straight on."""
    lines, number = branch.destinations, branch.number
    if sideways > 0.35:
        x, y, anchor = canvas.width - 24, tip[1] - 74, "rm"
    elif sideways < -0.35:
        x, y, anchor = 24, tip[1] - 74, "lm"
    else:
        x, y, anchor = canvas.width // 2, tip[1] - (26 + 50 * len(lines) + (40 if number else 0)), "mm"
        longest = canvas.width / 2 * 1.9
    if number:
        colour, ink = _road_colours(number)
        length = 20 + 17 * len(number)
        left = {"rm": x - length, "lm": x, "mm": x - length / 2}[anchor]
        canvas.draw.rounded_rectangle((left, y - 18, left + length, y + 18), 5, fill=colour)
        canvas.text((left + length / 2, y + 2), number, 28, ink, 800, width=length - 6)
        y += 42
    for text in lines[:2]:
        canvas.text((x, y), text, 40 if text.isupper() else 34, WHITE, 700, anchor, longest)
        y += 44


# ---------------------------------------------------------------- tunnels
def emergency_call(atlas):
    canvas = atlas.canvas(90, 90)
    canvas.draw.rounded_rectangle((0, 0, 180, 180), 14, fill=WHITE)
    canvas.draw.rounded_rectangle((7, 7, 173, 173), 10, fill=(226, 92, 10))
    canvas.text((90, 94), "SOS", 82, WHITE, 900)
    atlas.add("sos", canvas, 0.55, 0.55)
    return "sos"


def evacuation(atlas, to_the_left, to_the_right):
    """Distance to both exits of a tunnel (m)."""
    key = f"evac|{to_the_left}|{to_the_right}"
    if key in atlas.cells:
        return key
    canvas = atlas.canvas(170, 44)
    canvas.panel(0, 8, (0, 132, 78))
    canvas.draw.line((170, 12, 170, 76), fill=WHITE, width=3)
    for x, side, distance in ((0, -1, to_the_left), (170, 1, to_the_right)):
        canvas.arrow([(x + 85 + side * 34, 44), (x + 85 + side * 62, 44)], 9, WHITE, 2.6)
        canvas.text((x + 85 - side * 22, 46), f"{distance} m", 36, WHITE, 800, width=96)
    atlas.add(key, canvas, 1.3, 1.3 * 44 / 170)
    return key


def portal_name(atlas, name, stone):
    """Name of a tunnel above its entrance: on a dark plate if the portal is of stone, or painted on the concrete."""
    key = f"portal_sign|{name}"
    if key in atlas.cells:
        return key
    text = name.upper()
    real_width = min(9.4, 0.40 * len(text) + 0.5)
    width = int(real_width * 88)
    canvas = atlas.canvas(width, 62)
    if stone:
        canvas.panel(0, 8, (38, 42, 46))
        canvas.draw.rounded_rectangle((7, 7, 2 * width - 7, 117), 5, outline=LETTERING, width=3)
    size, colour = (82, LETTERING) if stone else (100, (24, 26, 29))
    canvas.text((width, 65), text, size, colour, 760, width=2 * width - 44)
    atlas.add(key, canvas, real_width, real_width * 62 / width)
    return key
