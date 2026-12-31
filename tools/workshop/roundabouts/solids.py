"""Shapes that the sculptures are made of. Places are in metres, in the frame of the map: east, north, altitude."""

from functools import lru_cache

import cv2
import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFont

from workshop.paths import SIGN_FONT
from workshop.village.drawing.outlines import triangulate

PIXELS = 160  # height of a capital letter in the picture from which its outline is taken
BOLD = 800  # weight of the font
CAPITAL = 0.70  # height of a capital letter, as a share of the size of the font


def loft(mesh, material, rings, colour, closed=True):
    """Skin over rings of as many points each, given counterclockwise when seen from the end."""
    rings = np.asarray(rings, float)
    n = rings.shape[1]
    turn = np.arange(n + 1) % n
    around = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings[0][turn], axis=0), axis=1))]
    along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings.mean(1), axis=0), axis=1))]
    for k in range(len(rings) - 1):
        low, high = rings[k][turn], rings[k + 1][turn]
        for i in range(n):
            uv = [
                (around[i], along[k]),
                (around[i + 1], along[k]),
                (around[i + 1], along[k + 1]),
                (around[i], along[k + 1]),
            ]
            mesh.quad(material, [low[i], low[i + 1], high[i + 1], high[i]], uv, colour)
    if closed:
        for ring in (rings[0][::-1], rings[-1]):
            fan = np.stack([np.tile(ring.mean(0), (n, 1)), ring, np.roll(ring, -1, 0)], 1).reshape(-1, 3)
            mesh.triangles(material, fan, np.zeros((3 * n, 2)), colour)


def _frame(direction):
    """Two unit vectors square to a direction, the second one upwards when it can be."""
    side = np.cross(direction, [0, 0, 1.0] if abs(direction[2]) < 0.95 else [0, 1.0, 0])
    side /= np.linalg.norm(side)
    return side, np.cross(side, direction)


def limb(mesh, material, points, radii, colour, sides=10):
    """Bent tube that swells and thins; radii: one per point, or (across, upwards) for a flat one."""
    points = np.asarray(points, float)
    radii = np.array([np.broadcast_to(r, 2) for r in radii], float)
    directions = np.gradient(points, axis=0)
    directions /= np.linalg.norm(directions, axis=1, keepdims=True)
    angle = np.arange(sides) * 2 * np.pi / sides
    rings = []
    for point, direction, (across, upwards) in zip(points, directions, radii, strict=True):
        side, up = _frame(direction)
        rings.append(point + np.outer(np.cos(angle) * across, side) - np.outer(np.sin(angle) * upwards, up))
    loft(mesh, material, rings, colour)


def turned(mesh, material, centre, profile, colour, sides=14, squash=1.0, heading=0.0):
    """Solid of revolution; profile: (radius, altitude) from the bottom; squash: its depth compared with its width."""
    angle = np.arange(sides) * 2 * np.pi / sides
    a = np.radians(heading)
    along, outward = np.array([-np.cos(a), np.sin(a)]), np.array([np.sin(a), np.cos(a)])
    rings = []
    for radius, altitude in profile:
        flat = np.outer(np.cos(angle), -along) + np.outer(np.sin(angle) * squash, outward)
        rings.append(np.c_[centre[:2] + flat * radius, np.full(sides, altitude)])
    loft(mesh, material, rings, colour)


def sheet(mesh, material, corners, colour):
    """Thin plate, seen from both sides."""
    corners = np.asarray(corners, float)
    length, width = np.linalg.norm(corners[1] - corners[0]), np.linalg.norm(corners[3] - corners[0])
    uv = np.array([(0, 0), (length, 0), (length, width), (0, width)])
    mesh.quad(material, corners, uv, colour)
    mesh.quad(material, corners[::-1], uv[::-1], colour)


def ribbon(mesh, material, one_side, other_side, colour):
    """Thin strip between two lines of as many points."""
    for k in range(len(one_side) - 1):
        sheet(mesh, material, [one_side[k], one_side[k + 1], other_side[k + 1], other_side[k]], colour)


def ball_of_flowers(mesh, centre, radii, colours, rng, count=150):
    """Petals and leaves in an irregular ball; radii: (across, upwards); colours: of the petals, then of the leaves."""
    petals, leaf = colours
    for _ in range(count):
        is_leaf = rng.random() < 0.35
        away = rng.normal(size=3)
        away /= np.linalg.norm(away)
        away[2] = max(away[2], -0.35)
        place = centre + away * np.array([radii[0], radii[0], radii[1]]) * rng.uniform(0.75, 1.1)
        x = np.cross(away, rng.normal(size=3))
        x /= np.linalg.norm(x)
        y = np.cross(away, x) + away * rng.uniform(-0.4, 0.4)
        half = rng.uniform(0.09, 0.15) if is_leaf else rng.uniform(0.07, 0.12)
        colour = leaf if is_leaf else petals[rng.integers(len(petals))]
        corners = [place + half * (a * x + b * y) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        sheet(mesh, "v_plaster", corners, colour * rng.uniform(0.7, 1.25))


def boulder(mesh, centre, size, colour, rng):
    """Rough stone, a little buried."""
    sides = 7
    angle = np.arange(sides) * 2 * np.pi / sides + rng.uniform(-0.3, 0.3, sides)
    rough, lean = rng.uniform(0.72, 1.18, sides), rng.uniform(-0.22, 0.22, 2)
    rings = []
    for radius, level in ((1.0, -0.3), (0.98, 0.35), (0.62, 0.85)):
        r = radius * rough * rng.uniform(0.85, 1.15, sides)
        flat = np.c_[np.cos(angle) * r * size[0], np.sin(angle) * r * size[1]] + lean * level * size[0]
        up = (level + rng.uniform(-0.12, 0.12, sides) * (level > 0)) * size[2]
        rings.append(np.c_[centre[:2] + flat, centre[2] + up])
    loft(mesh, "v_stone", rings, colour)


@lru_cache(maxsize=16)
def letters(text, height):
    """Outline of a line of text, from its bottom left corner; height: of a capital letter (m)."""
    font = ImageFont.truetype(str(SIGN_FONT), round(PIXELS / CAPITAL))
    font.set_variation_by_axes([BOLD])
    left, top, right, bottom = font.getbbox(text)
    image = Image.new("L", (right - left + 20, bottom - top + 20))
    ImageDraw.Draw(image).text((10 - left, 10 - top), text, 255, font)
    baseline = 10 - top + font.getbbox("H")[3]
    contours, _ = cv2.findContours((np.asarray(image) > 127).astype("u1"), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    shape = shapely.Polygon()
    for contour in contours:  # the holes come after what they are cut in
        points = cv2.approxPolyDP(contour, 1.1, True)[:, 0].astype(float)
        if len(points) > 2:
            shape = shape.symmetric_difference(shapely.Polygon(points).buffer(0))
    scale = height / PIXELS
    return shapely.transform(shape, lambda p: np.c_[p[:, 0] - 10, baseline - p[:, 1]] * scale)


def write(mesh, material, text, height, place, colour, middle=True):
    """Flat letters; place: function that gives the places of points (to the right, upwards) from the foot of the line,
    or from its middle."""
    outline = letters(text, height)
    points = triangulate(outline.segmentize(0.4))
    if middle:
        points = points - [(outline.bounds[0] + outline.bounds[2]) / 2, 0]
    mesh.triangles(material, place(points), points, colour)
