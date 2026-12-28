"""Drawings of the French signs that are always the same: warnings, priority, speed limits, directions to follow.

Lengths are fractions of the side of the sign, unless written otherwise.
"""

import numpy as np

from workshop.signs.atlas import BLACK, BLUE, RED, WHITE, YELLOW

SIDE = 176  # pixels on the sheet
SPEEDS = (30, 50, 70, 80, 90, 110, 130)  # km/h
WARNING_BENDS = {  # name: line of the arrow, its thickness
    "bend_r": (((0.44, 0.80), (0.44, 0.66), (0.47, 0.58), (0.55, 0.54), (0.60, 0.50)), 0.055),
    "bend_l": (((0.56, 0.80), (0.56, 0.66), (0.53, 0.58), (0.45, 0.54), (0.40, 0.50)), 0.055),
    "bends_r": (((0.46, 0.81), (0.46, 0.74), (0.56, 0.67), (0.56, 0.61), (0.46, 0.55), (0.46, 0.47)), 0.05),
    "bends_l": (((0.54, 0.81), (0.54, 0.74), (0.44, 0.67), (0.44, 0.61), (0.54, 0.55), (0.54, 0.47)), 0.05),
}


def _scaled(canvas, *points):
    return [(canvas.width * x, canvas.width * y) for x, y in points]


def _disc(canvas, inset, colour):
    low, high = canvas.width * inset, canvas.width * (1 - inset)
    canvas.draw.ellipse((low, low, high, high), fill=colour)


def _rectangle(canvas, x0, y0, x1, y1, colour):
    s = canvas.width
    canvas.draw.rectangle((s * x0, s * y0, s * x1, s * y1), fill=colour)


def _blue_panel(canvas):
    canvas.panel(0, 22, WHITE)
    canvas.panel(8, 18, BLUE)


# ---------------------------------------------------------------- warnings
def _warning_triangle(canvas, point_down=False):
    s = canvas.width
    for inset, colour in ((0, WHITE), (0.03, RED), (0.15, WHITE)):
        triangle = [
            (s / 2, s * (0.03 + inset)),
            (s * (0.985 - inset * 0.95), s * (0.90 - inset * 0.55)),
            (s * (0.015 + inset * 0.95), s * (0.90 - inset * 0.55)),
        ]
        if point_down:
            triangle = [(x, s * 0.93 - y) for x, y in triangle]
        canvas.draw.polygon(triangle, fill=colour)


def _roundabout(canvas):
    s = canvas.width
    for rank in range(3):
        angles = np.linspace(0, 1.45, 9) + rank * 2 * np.pi / 3 - 0.5
        arc = [(s * (0.5 + 0.135 * np.cos(-a)), s * (0.625 + 0.135 * np.sin(-a))) for a in angles]
        canvas.arrow(arc, s * 0.042, BLACK, 2.5)


def _crossroads(canvas):
    s = canvas.width
    canvas.draw.line(_scaled(canvas, (0.36, 0.66), (0.64, 0.66)), fill=BLACK, width=int(s * 0.03))
    canvas.arrow(_scaled(canvas, (0.5, 0.81), (0.5, 0.47)), s * 0.07, BLACK, 2.0)


def _walker(canvas, down=0.0):
    """Someone who walks, a little smaller than the drawing below."""
    s, scale = canvas.width, 0.95

    def at(*points):
        return [(s * (0.5 + (x - 0.5) * scale), s * (0.62 + down + (y - 0.62) * scale)) for x, y in points]

    radius = s * 0.028 * scale
    ((x, y),) = at((0.52, 0.45))
    canvas.draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=BLACK)
    thickness = int(s * 0.042 * scale)
    body, arms = int(thickness * 1.35), int(thickness * 0.7)
    canvas.draw.line(at((0.515, 0.50), (0.495, 0.62)), fill=BLACK, width=body)
    for leg in (((0.495, 0.61), (0.55, 0.70), (0.565, 0.78)), ((0.495, 0.61), (0.47, 0.70), (0.42, 0.77))):
        canvas.draw.line(at(*leg), fill=BLACK, width=thickness, joint="curve")
    canvas.draw.line(at((0.515, 0.515), (0.57, 0.58)), fill=BLACK, width=arms)
    canvas.draw.line(at((0.51, 0.515), (0.45, 0.585)), fill=BLACK, width=arms)


def _pedestrian(canvas):
    _walker(canvas)
    for x in (0.30, 0.39, 0.48, 0.57, 0.66):
        _rectangle(canvas, x, 0.80, x + 0.045, 0.825, BLACK)


def _falling_rocks(canvas):
    cliff = (0.27, 0.80), (0.27, 0.45), (0.36, 0.50), (0.40, 0.62), (0.47, 0.66), (0.50, 0.80)
    canvas.draw.polygon(_scaled(canvas, *cliff), fill=BLACK)
    s = canvas.width
    for x, y in ((0.45, 0.55), (0.55, 0.64), (0.60, 0.76), (0.52, 0.73)):
        canvas.draw.ellipse((s * (x - 0.024), s * (y - 0.024), s * (x + 0.024), s * (y + 0.024)), fill=BLACK)


def _draw_warnings(atlas):
    for name, (line, thickness) in WARNING_BENDS.items():
        canvas = atlas.canvas(SIDE, SIDE)
        _warning_triangle(canvas)
        canvas.arrow(_scaled(canvas, *line), canvas.width * thickness, BLACK)
        atlas.add(name, canvas, 1.0, 1.0)
    for name, draw in (
        ("roundabout", _roundabout),
        ("crossroads", _crossroads),
        ("pedestrian", _pedestrian),
        ("yield", None),
        ("falling_rocks", _falling_rocks),
    ):
        canvas = atlas.canvas(SIDE, SIDE)
        _warning_triangle(canvas, point_down=name == "yield")
        if draw:
            draw(canvas)
        atlas.add(name, canvas, 1.0, 1.0)


# ---------------------------------------------------------------- priority and speed
def _stop(canvas):
    s = canvas.width
    corners = [
        (s / 2 + s * 0.49 * np.cos(a), s / 2 + s * 0.49 * np.sin(a)) for a in np.arange(8) * np.pi / 4 + np.pi / 8
    ]
    canvas.draw.polygon(corners, fill=WHITE)
    canvas.draw.polygon([(s / 2 + (x - s / 2) * 0.93, s / 2 + (y - s / 2) * 0.93) for x, y in corners], fill=RED)
    canvas.text((s / 2, s * 0.52), "STOP", int(s * 0.33), WHITE, 900)


def _priority_road(canvas):
    s = canvas.width
    for inset, colour in ((0.01, BLACK), (0.03, WHITE), (0.17, YELLOW)):
        diamond = [(s / 2, s * inset), (s * (1 - inset), s / 2), (s / 2, s * (1 - inset)), (s * inset, s / 2)]
        canvas.draw.polygon(diamond, fill=colour)


def _end_of_priority(canvas):
    s = canvas.width
    _priority_road(canvas)
    canvas.draw.line((s * 0.26, s * 0.74, s * 0.74, s * 0.26), fill=BLACK, width=int(s * 0.10))


def _speed_limit(canvas, speed):
    s = canvas.width
    for inset, colour in ((0.005, WHITE), (0.02, RED), (0.15, WHITE)):
        _disc(canvas, inset, colour)
    canvas.text((s * 0.5, s * 0.525), str(speed), int(s * (0.52 if speed < 100 else 0.40)), BLACK, 800)


# ---------------------------------------------------------------- the others
def _no_entry(canvas):
    s = canvas.width
    _disc(canvas, 0.005, WHITE)
    _disc(canvas, 0.02, RED)
    canvas.draw.rounded_rectangle((s * 0.16, s * 0.41, s * 0.84, s * 0.59), s * 0.02, fill=WHITE)


def _turn(canvas):
    s = canvas.width
    _disc(canvas, 0.005, WHITE)
    _disc(canvas, 0.025, BLUE)
    canvas.arrow([(s * 0.22, s * 0.5), (s * 0.66, s * 0.5)], s * 0.12, WHITE, 2.3)


def _island(canvas):
    s = canvas.width
    canvas.panel(0, 12, WHITE)
    canvas.panel(5, 9, BLUE)
    canvas.arrow([(s * 0.27, s * 0.24), (s * 0.62, s * 0.62)], s * 0.12, WHITE, 2.4)


def _zebra_crossing(canvas):
    _blue_panel(canvas)
    canvas.draw.polygon(_scaled(canvas, (0.5, 0.10), (0.93, 0.86), (0.07, 0.86)), fill=WHITE)
    _walker(canvas, 0.035)
    for x in (0.18, 0.29, 0.40, 0.51, 0.62, 0.73):
        _rectangle(canvas, x, 0.795, x + 0.05, 0.835, BLACK)


def _tunnel(canvas):
    s = canvas.width
    _blue_panel(canvas)
    canvas.draw.pieslice((s * 0.14, s * 0.16, s * 0.86, s * 1.04), 180, 360, fill=WHITE)
    _rectangle(canvas, 0.14, 0.59, 0.86, 0.88, WHITE)
    canvas.draw.pieslice((s * 0.27, s * 0.30, s * 0.73, s * 0.96), 180, 360, fill=BLACK)
    _rectangle(canvas, 0.27, 0.62, 0.73, 0.88, BLACK)
    road = (0.47, 0.5), (0.53, 0.5), (0.60, 0.88), (0.40, 0.88)
    canvas.draw.polygon(_scaled(canvas, *road), fill=(120, 120, 120))


def _parking(canvas):
    s = canvas.width
    _blue_panel(canvas)
    canvas.text((s * 0.5, s * 0.54), "P", int(s * 0.82), WHITE, 800)


def _chevron(canvas, side):
    s = canvas.width
    canvas.panel(0, 8, BLUE)
    shape = (-0.32, 0.08), (0.02, 0.08), (0.36, 0.5), (0.02, 0.92), (-0.32, 0.92), (0.02, 0.5)
    canvas.draw.polygon([(s * (0.5 + side * x), s * y) for x, y in shape], fill=WHITE)


def _no_priority(canvas):
    """Plate under the give-way sign of the roundabouts."""
    middle, longest = canvas.width / 2, canvas.width - 30
    canvas.panel(0, 10, BLACK)
    canvas.panel(4, 8, WHITE)
    canvas.text((middle, 36), "VOUS N'AVEZ PAS", 36, BLACK, 700, width=longest)
    canvas.text((middle, 84), "LA PRIORITÉ", 36, BLACK, 700)


def _marker_board(canvas):
    canvas.draw.rectangle((0, 0, 48, 192), fill=WHITE)
    canvas.draw.rectangle((0, 46, 48, 92), fill=RED)


def draw_standard_signs(atlas):
    """Draws them all; the names are those of the cells of the atlas."""

    def add(name, draw, size, real_size, *options):
        canvas = atlas.canvas(*size)
        draw(canvas, *options)
        atlas.add(name, canvas, *real_size)

    whole, half = (SIDE, SIDE), (SIDE // 2, SIDE // 2)
    _draw_warnings(atlas)
    add("stop", _stop, whole, (0.85, 0.85))
    add("priority_road", _priority_road, whole, (0.8, 0.8))
    add("end_priority", _end_of_priority, whole, (0.8, 0.8))
    for speed in SPEEDS:
        add(f"v{speed}", _speed_limit, whole, (0.85, 0.85), speed)
    add("no_entry", _no_entry, whole, (0.85, 0.85))
    add("turn", _turn, whole, (0.85, 0.85))
    add("island", _island, half, (0.6, 0.6))
    add("zebra_crossing", _zebra_crossing, whole, (0.7, 0.7))
    add("tunnel", _tunnel, whole, (0.9, 0.9))
    add("parking", _parking, whole, (0.7, 0.7))
    add("chevron_r", _chevron, half, (0.7, 0.7), 1)
    add("chevron_l", _chevron, half, (0.7, 0.7), -1)
    add("priority", _no_priority, (SIDE, 60), (0.9, 0.31))
    add("marker_board", _marker_board, (24, 96), (0.14, 0.56))
