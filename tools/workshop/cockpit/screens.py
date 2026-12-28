"""The screens: that of the dials, under its hood, and that of the middle of the dashboard.

The game draws what they show; their image goes from 0 to 1, x to the right of the viewer, y downwards.
"""

import numpy as np
from mathutils import Matrix, Vector

from workshop.cockpit.geometry import Frame, circle, grid_faces, rounded_rectangle, superellipse, unit


def flat_screen(model, name, frame, outline, size, height):
    """The material has the same name as the part."""
    count = len(outline)
    vertices = np.vstack([frame.lay(outline, height), [frame.at((0, 0, height))]])
    faces = [(i, (i + 1) % count, count) for i in range(count)]
    mesh = model.add(name, vertices, faces, name, toward=frame.at((0, 0, 1))).object.data
    image = mesh.uv_layers.new(name="image")
    axes, center = Matrix([list(axis) for axis in frame.axes]), Vector(frame.center)
    for loop in mesh.loops:
        point = axes @ (Vector(mesh.vertices[loop.vertex_index].co) - center)
        image.data[loop.index].uv = (point.x / size[0] + 0.5, 0.5 - point.y / size[1])


def cluster(model, spec):
    """Hood and screen of the dials."""
    drawing, trim = spec.cluster, spec.trim
    center = np.array(drawing.center)
    frame = Frame(center, unit(np.array(spec.eye) - center))
    width, height = drawing.size
    count = 64
    angles = np.linspace(0, 2 * np.pi, count, endpoint=False)
    half_width, half_height, edge = width / 2 + 0.016, height / 2 + 0.012, drawing.thickness
    depth = drawing.visor * (0.45 + 0.55 * np.clip(np.sin(angles), -0.2, 1))  # longer at the top

    def outline(x, y):
        return superellipse(2 * x, 2 * y, drawing.corner, count)

    rings = []
    # wider by, higher by, how far out: as a share of the depth in front of the screen, in metres behind it
    for wider, higher, out in (
        (0.04, 0.02, -0.09),
        (0.03, 0.014, -0.02),
        (0.02, 0.010, 0.4),
        (edge, edge * 0.9, 0.86),
        (edge * 0.85, edge * 0.8, 0.96),
        (edge * 0.45, edge * 0.42, 1.0),
        (0.002, 0.002, 0.97),
        (0, 0, 0.85),
        (-0.004, -0.004, 0.4),
        (-0.010, -0.008, 0),
    ):
        ring = outline(half_width + wider, half_height + higher)
        rings.append(frame.lay(ring, depth * out if out > 0 else out))
    materials = [trim.dashboard if i < 5 else "plastic" for i in range(len(rings) - 1) for _ in range(count)]
    model.add("binnacle_hood", np.vstack(rings), grid_faces(len(rings), count), materials, smooth=70)
    glass = outline(width / 2 + 0.006, height / 2 + 0.005) if drawing.oval else rounded_rectangle(width, height, 0.012)
    flat_screen(model, "cluster_screen", frame, glass, drawing.size, 0.0015)
    if trim.seam:
        top = slice(2, 31)
        line = outline(half_width + edge + 0.0003, half_height + edge * 0.9 + 0.0003)
        model.stitches(frame.lay(line, depth * 0.84)[top], frame.lay(outline(1, 1))[top] - center, trim.seam)
    for x, y, radius in drawing.dials:
        bezel = (0.0035, 0.001), (0.003, 0.006), (0.001, 0.0085), (-0.002, 0.007), (-0.0035, 0.002)
        profile = [(radius + wider, out) for wider, out in bezel]
        model.lathe("bezel", frame.shifted((x, y, 0)), profile, trim.collar, count=64, smooth=60)


def center_screen(model, spec):
    screen = spec.screen
    center = np.array(screen.center)
    between = np.array([spec.eye[0] * 0.45, spec.eye[1] - 0.02, spec.eye[2]])  # turned a little towards the driver
    frame = Frame(center, unit(between - center))
    width, height = screen.size
    tablet = rounded_rectangle(width + 0.022, height + 0.022, 0.014, 7)
    model.slab("tablet", frame, tablet, (-0.012, 0), "gloss_black", bevel=0.0025)
    flat_screen(model, "center_screen", frame, rounded_rectangle(width, height, 0.006), screen.size, 0.0006)
    edge = frame.lay(rounded_rectangle(width + 0.023, height + 0.023, 0.0145, 7), -0.006)
    end = frame.at([[width / 2 + 0.0115, height / 2 - 0.003, -0.006]])
    model.sweep("screen_bezel", np.vstack([edge, end]), circle(0.0016, 6), spec.trim.piping, capped=False, smooth=80)
    if screen.stand:
        path = [
            frame.at((0, -height * 0.1, -0.012)),
            frame.at((0, -height * 0.3, -0.05)),
            frame.at((0, -height * 0.5, -0.10)),
        ]
        model.sweep("screen_stand", path, superellipse(width * 0.5, 0.02, 4, 16), "plastic", up=(0, 1, -0.3))
