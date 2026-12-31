"""Meshes of the buses of bus_models.py, and where each face finds its image on the sheet of its bus.

The body is laid over cross-sections: the sides stop above the wheels, which the game adds.
"""

from dataclasses import dataclass

import numpy as np

from workshop.cars.glb import Primitive
from workshop.cars.sheet import SWATCH, SWATCHES

SHEET = 2048  # side of a sheet (pixels)
ARCH_GAP = 0.06  # between a wheel and its arch (m)
WHEEL_BAY = 0.36  # how deep the arches are (m)
ROUND_FRONT = (0.16, 0.45)  # how much narrower each side is at the front, and over what length (m)
ROUND_REAR = (0.07, 0.25)
CREASE = np.cos(np.radians(34))  # two faces at a sharper angle do not share their light
CORNERS = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
BLOCK_FACES = np.array([(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])


@dataclass(frozen=True)
class View:
    """Framing of a view on the sheet, in pixels, y downwards. mirrored: the front of the bus is on the right."""

    x: float
    y: float
    scale: float  # pixels per metre
    span: float  # length or width of the bus (m)
    height: float  # m
    mirrored: bool = False

    def at(self, across, z):
        across = self.span - across if self.mirrored else across
        return self.x + across * self.scale, self.y + (self.height - z) * self.scale


@dataclass(frozen=True)
class Views:
    right: View
    left: View
    top: View  # across: s, z: offset from the axis
    front: View  # across: offset from the right side of the bus, on the left of who looks at it
    rear: View


def views(bus):
    height, width = max(z for _, z in bus.outline) + 0.04, 2 * bus.half_width
    scale = min((SHEET - 16) / bus.length, 160.0)
    row = height * scale + 8
    return Views(
        right=View(8, 6, scale, bus.length, height, mirrored=True),
        left=View(8, 6 + row, scale, bus.length, height),
        top=View(8, 6 + 2 * row, 90.0, bus.length, bus.half_width),
        front=View(8, 16 + 2 * row + width * 90, 150.0, width, height),
        rear=View(8 + width * 150 + 24, 16 + 2 * row + width * 90, 150.0, width, height),
    )


def swatch(name):
    """The middle of a plain square of the sheet (pixels)."""
    return np.array([SHEET - SWATCH * (SWATCHES.index(name) + 0.5), SHEET - SWATCH / 2])


# ---------------------------------------------------------------- body
def _chains(bus):
    """The outline cut into its underside and its top, each from the front to the rear."""
    outline = np.array(bus.outline)
    half = int(outline[:, 0].argmax())
    top = outline[1 : half + 1]
    bottom = np.vstack([outline[1], outline[0], outline[: half - len(outline) : -1]])
    return bottom[np.argsort(bottom[:, 0], kind="stable")], top


def _stations(bus):
    arches = [axle + (bus.wheel_radius + ARCH_GAP) * np.cos(np.linspace(0, np.pi, 15)) for axle in bus.axles]
    outline = np.array(bus.outline)[:, 0]
    front, rear = np.array([0.02, 0.06, 0.12, 0.2, 0.3, 0.45]), bus.length - np.array([0.25, 0.12, 0.04])
    return np.unique(np.round(np.r_[outline, front, rear, np.arange(1.2, bus.length - 0.6, 1.2), *arches], 3))


def _section(bus, s, bottom, top):
    """Half section at the point s, from the middle of the underside to the middle of the roof: y, z."""
    low, high = np.interp(s, *bottom.T), np.interp(s, *top.T)
    arch, radius = low, bus.wheel_radius + ARCH_GAP
    for axle in bus.axles:
        if abs(s - axle) < radius:
            arch = max(arch, bus.wheel_radius + np.sqrt(radius**2 - (s - axle) ** 2))
    width = bus.half_width
    for (narrower, length), to_end in ((ROUND_FRONT, s), (ROUND_REAR, bus.length - s)):
        width -= narrower * max(0.0, 1 - to_end / length) ** 2
    belt = bus.window_line[0]
    side = [(0.0, arch), (0.0, 1.06), (0.0, belt), (0.035, high - 0.3), (0.05, high - 0.13), (0.11, high - 0.035)]
    points = [(0, low), (width - WHEEL_BAY, low), (width - WHEEL_BAY, arch)]
    heights = np.maximum.accumulate([max(arch, min(z, high)) for _, z in side])
    points += [(width - inwards, z) for (inwards, _), z in zip(side, heights, strict=True)]
    return np.array([*points, (width - 0.24, high), (0, high + 0.015)])


def _body(bus):
    """Vertices, triangles, and which triangles belong to the wheel bays and to the underside."""
    places, (bottom, top) = _stations(bus), _chains(bus)
    sections = np.array([_section(bus, s, bottom, top) for s in places])
    count, across = sections.shape[:2]
    vertices = np.vstack(
        [
            np.c_[np.repeat(places, across), sections[..., 0].ravel() * side, sections[..., 1].ravel()]
            for side in (1, -1)
        ]
    )
    triangles, hidden = [], []

    def quad(a, b, c, d, dark):
        triangles.extend([(a, b, c), (a, c, d)])
        hidden.extend([dark, dark])

    half = across * count
    for a in range(count - 1):
        for b in range(across - 1):
            i, j = a * across + b, (a + 1) * across + b
            quad(i, i + 1, j + 1, j, b < 3)
            quad(i + half, j + half, j + half + 1, i + half + 1, b < 3)
    end = (count - 1) * across
    for b in range(across - 1):
        quad(b, b + half, b + half + 1, b + 1, False)
        quad(end + b, end + b + 1, end + b + half + 1, end + b + half, False)
    return vertices, np.array(triangles), np.array(hidden)


def _face_normals(vertices, triangles):
    a, b, c = np.moveaxis(vertices[triangles], 1, 0)
    normals = np.cross(b - a, c - a)
    areas = np.linalg.norm(normals, axis=1)
    return normals / np.maximum(areas, 1e-12)[:, None], areas


def _smooth(vertices, triangles):
    """Normals of the corners: each vertex takes the mean of the faces around it that are nearly in line with it."""
    faces, areas = _face_normals(vertices, triangles)
    around = {}
    keys = [tuple(key) for key in np.round(vertices, 4).tolist()]
    for rank, triangle in enumerate(triangles):
        for vertex in triangle:
            around.setdefault(keys[vertex], []).append(rank)
    normals = np.empty((len(triangles), 3, 3))
    for rank, triangle in enumerate(triangles):
        for corner, vertex in enumerate(triangle):
            near = np.array(around[keys[vertex]])
            near = near[faces[near] @ faces[rank] > CREASE]
            total = (faces[near] * areas[near, None]).sum(0) if len(near) else faces[rank]
            normals[rank, corner] = total / max(np.linalg.norm(total), 1e-12)
    return normals


def _pixels(bus, vertices, triangles, hidden):
    """Where the corners of the faces of the body are on the sheet: on the view that looks at them best."""
    seen, normals = views(bus), _face_normals(vertices, triangles)[0]
    corners = vertices[triangles]
    s, y, z = np.moveaxis(corners, 2, 0)
    side = np.abs(normals[:, 1]) > 0.62
    top = ~side & (normals[:, 2] > 0.75)
    front, rear = ~side & ~top & (normals[:, 0] < 0), ~side & ~top & (normals[:, 0] >= 0)
    pixels = np.empty((*corners.shape[:2], 2))
    for chosen, (u, v) in (
        (side & (normals[:, 1] > 0), seen.left.at(s, z)),
        (side & (normals[:, 1] < 0), seen.right.at(s, z)),
        (top, seen.top.at(s, y)),
        (front, seen.front.at(y + bus.half_width, z)),
        (rear, seen.rear.at(bus.half_width - y, z)),
    ):
        pixels[chosen] = np.stack([u, v], -1)[chosen]
    pixels[hidden | (normals[:, 2] < -0.6)] = swatch("dark")
    return pixels


# ---------------------------------------------------------------- what is added to the body
def _block(centre, half_size, colour, top=1.0):
    """Box in one colour; top: size of its upper face, compared with the lower one."""
    scale = np.where(CORNERS[:, 2:] > 0, top, 1.0)
    vertices = CORNERS * half_size * np.c_[scale, scale, np.ones(8)] + centre
    triangles = np.concatenate([BLOCK_FACES[:, [0, 1, 2]], BLOCK_FACES[:, [0, 2, 3]]])
    outwards = (_face_normals(vertices, triangles)[0] * (vertices[triangles].mean(1) - centre)).sum(1) > 0
    triangles = np.where(outwards[:, None], triangles, triangles[:, ::-1])
    return vertices, triangles, np.broadcast_to(swatch(colour), (len(triangles), 3, 2))


def _additions(bus):
    roof = max(z for _, z in bus.outline)
    for start, end, half_width, height in bus.roof_units:
        yield _block(
            ((start + end) / 2, 0, roof + height / 2), ((end - start) / 2, half_width, height / 2), "paint", 0.9
        )
    high = bus.windscreen[1]
    for side in (1, -1):  # mirrors: an arm forwards, then the glass that hangs from it
        yield _block((0.12, side * (bus.half_width + 0.02), high + 0.1), (0.3, 0.025, 0.025), "black")
        yield _block((-0.14, side * (bus.half_width + 0.07), high - 0.18), (0.06, 0.12, 0.26), "black", 0.92)
        yield _block((-0.078, side * (bus.half_width + 0.07), high - 0.18), (0.004, 0.1, 0.22), "glass")


def body(bus):
    """The bus without its wheels, as the game wants it: front towards +z, left towards +x, ground at y = 0."""
    vertices, triangles, hidden = _body(bus)
    parts = [(vertices, triangles, _pixels(bus, vertices, triangles, hidden)), *_additions(bus)]
    primitives = [_primitive(bus, *part) for part in parts]
    first = np.cumsum([0, *(len(p.positions) for p in primitives[:-1])])
    return Primitive(
        material="bus",
        positions=np.concatenate([p.positions for p in primitives]),
        normals=np.concatenate([p.normals for p in primitives]),
        uv=np.concatenate([p.uv for p in primitives]),
        triangles=np.concatenate([p.triangles + shift for p, shift in zip(primitives, first, strict=True)]),
    )


def _in_game(bus, points, origin=True):
    s, y, z = np.moveaxis(points, -1, 0)
    return np.stack([y, z, (bus.length / 2 if origin else 0) - s], -1)


def _primitive(bus, vertices, triangles, pixels):
    kept = _face_normals(vertices, triangles)[1] > 1e-9
    triangles, pixels = triangles[kept], pixels[kept]
    normals = _smooth(vertices, triangles)
    corners = np.concatenate(
        [_in_game(bus, vertices[triangles]), _in_game(bus, normals, origin=False), pixels / SHEET], -1
    ).reshape(-1, 8)
    distinct, ranks = np.unique(np.round(corners, 5), axis=0, return_inverse=True)
    # the frame of the game is the mirror image of ours: the corners go round the other way
    return Primitive("bus", distinct[:, :3], distinct[:, 3:6], distinct[:, 6:], ranks.reshape(-1, 3)[:, ::-1])
