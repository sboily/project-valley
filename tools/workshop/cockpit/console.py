"""The console: climate panel, tunnel between the seats, gear lever, handbrake, cup holders, armrest."""

import numpy as np

from workshop.cockpit.dashboard import FACE
from workshop.cockpit.geometry import Frame, fillet, rounded_rectangle, smooth_curve, smoothstep, superellipse

UPWARDS = (0, 1, 0)
FORWARDS = (0, 0, 1)


def console(model, spec, dash):
    drawing, trim = spec.console, spec.trim
    climate_panel(model, drawing, trim, dash.frame_at(0, FACE, drawing.climate_place))
    path = tunnel(model, spec)

    def top_at(z):
        return float(np.interp(-z, -path[:, 2], path[:, 1]))

    lever = Frame((0, top_at(drawing.lever), drawing.lever), (0, 1, 0.02), FORWARDS)
    if drawing.push_buttons:
        gear_buttons(model, trim, lever)
    else:
        gear_lever(model, drawing, trim, lever)
    if drawing.handbrake:
        z = drawing.lever - 0.20
        handbrake(model, trim, top_at(z), z)
    if drawing.cup_holders:
        z = drawing.lever - 0.13
        for place in (z, z - 0.09):
            cup_holder(model, trim, Frame((0.038, top_at(z), place), UPWARDS, FORWARDS))
    armrest = Frame((0, drawing.y + 0.065, drawing.rear + 0.13), UPWARDS, FORWARDS)
    size = drawing.half_width * 1.75, 0.30, 0.055
    model.block("armrest", armrest, size, trim.armrest, 0.02, segments=5)


def climate_panel(model, drawing, trim, frame):
    """Three rotary knobs and a row of buttons, of which the red one switches the hazard lights on."""
    face = rounded_rectangle(0.225, 0.062, 0.01, 6)
    model.slab("facade", frame, face, (-0.01, 0.003), drawing.climate_panel, bevel=0.0015)
    knob = (0.0225, 0), (0.0225, 0.003), (0.0195, 0.004), (0.0190, 0.017), (0.0175, 0.019), (0.0001, 0.0195)
    for x in (-0.078, 0, 0.078):
        place = frame.shifted((x, 0.002, 0.003))
        materials = ["plastic", "plastic", trim.collar, trim.collar, "plastic_2"]
        model.lathe("rotary", place, knob, materials, smooth=35)
        mark = place.shifted((0, 0.011, 0.0197))
        model.block("rotary_mark", mark, (0.0016, 0.010, 0.0008), "bright", 0.0002, segments=1)
    row = frame.shifted((0, -0.052, 0))
    for i in range(7):
        x, hazard = (i - 3) * 0.028, i == 3
        size = 0.0255, 0.016, 0.009
        model.block("push_button", row.shifted((x, 0, 0.002)), size, "red" if hazard else "plastic_2", 0.0022)
        light = row.shifted((x, 0.0035, 0.0068))
        size = 0.006, 0.0012, 0.0006
        model.block("indicator", light, size, "white" if hazard else "bright", 0.0002, segments=1)


def tunnel(model, spec):
    """From the dashboard to the rear of the seats. Returns the line of its top."""
    drawing, trim = spec.console, spec.trim
    z = spec.dashboard.z + 0.03
    y_dash, y = spec.dashboard.y - spec.dashboard.height * 0.80, drawing.y
    path = smooth_curve(
        [
            [0, y_dash, z],
            [0, y_dash * 0.55 + y * 0.45, z - 0.13],
            [0, y + 0.012, z - 0.27],
            [0, y, z - 0.42],
            [0, y + 0.005, drawing.rear + 0.12],
            [0, y, drawing.rear],
        ],
        40,
    )
    depth = y - spec.floor
    side = max(2, int(depth / 0.05))

    def section(progress):
        half = drawing.half_width * (1.12 - 0.12 * smoothstep(0, 0.3, progress))
        right = [(half + 0.02, -depth), (half, -0.02), (half - 0.012, 0)]
        left = [(-half + 0.012, 0), (-half, -0.02), (-half - 0.02, -depth)]
        return fillet(right + left, [0, 0.02, 0.014, 0.014, 0.02, 0], 5, divisions=[side, 1, 6, 1, side])

    flank = trim.lower_dashboard
    bands = ["plastic", flank, drawing.top or trim.banner, flank, "plastic", "plastic"]
    materials = [bands[min(segment, 5)] for segment in section(0.5).segments] + ["plastic"]
    model.sweep("tunnel", path, lambda progress: section(progress).points, materials, smooth=45)
    return path


# ---------------------------------------------------------------- gearbox
def gear_lever(model, drawing, trim, frame):
    """Manual gearbox: gaiter and knob."""
    base = [(0.050, -0.002), (0.050, 0.004), (0.044, 0.006), (0.040, 0.003)]
    model.lathe("base_block", frame, base, trim.collar, smooth=50)
    folds = (1 + 0.05 * np.cos(np.arange(28) * np.pi))[:, None]
    profile = (
        (0.040, 0.003),
        (0.036, 0.014),
        (0.031, 0.022),
        (0.0315, 0.029),
        (0.024, 0.040),
        (0.0245, 0.047),
        (0.015, 0.060),
        (0.009, 0.070),
        (0.0075, 0.078),
    )
    rings = [frame.lay(superellipse(2 * r, 2 * r, 3, 28) * folds, height) for r, height in profile]
    model.sheet("gaiter", rings, trim.gaiter, closed=True, toward=frame.at((0, 0, 1)), smooth=75)
    top = drawing.lever_height
    model.lathe("rod", frame, [(0.006, 0.07), (0.0055, top)], "chrome")
    knob = [
        (0.009, top - 0.012),
        (0.014, top - 0.008),
        (0.0205, top + 0.006),
        (0.0225, top + 0.020),
        (0.0205, top + 0.033),
        (0.0135, top + 0.041),
        (0.0125, top + 0.0415),
        (0.0001, top + 0.0425),
    ]
    model.lathe("knob", frame, knob, [trim.knob] * 6 + [trim.collar], smooth=60)


def gear_buttons(model, trim, frame):
    """Automatic gearbox: three round buttons, the first one red."""
    base = rounded_rectangle(0.10, 0.22, 0.02, 6)
    model.slab("base_block", frame, base, (-0.002, 0.003), "carbon", bevel=0.0012)
    profile = [(0.021, 0), (0.021, 0.004), (0.018, 0.006), (0.0175, 0.0045), (0.0001, 0.0052)]
    for y, cap in ((0.07, "red"), (0.025, "plastic_2"), (-0.02, "plastic_2")):
        model.lathe("button", frame.shifted((0, y, 0.003)), profile, [trim.collar] * 3 + [cap], smooth=40)


# ---------------------------------------------------------------- behind the lever
def handbrake(model, trim, y, z):
    x = -0.045
    path = [[x, y - 0.01, z - 0.10], [x, y + 0.03, z - 0.03], [x, y + 0.055, z + 0.06], [x, y + 0.062, z + 0.11]]

    def section(progress):
        width = 0.026 + 0.006 * smoothstep(0.3, 0.7, progress)
        return superellipse(width, 0.022 + 0.010 * smoothstep(0.3, 0.6, progress), 2.6, 18)

    model.sweep("handbrake", smooth_curve(path, 16), section, trim.gaiter, smooth=70)
    button = Frame((x, y + 0.0625, z + 0.11), (0, 0.08, 1))
    model.lathe("push_knob", button, [(0.007, 0), (0.007, 0.012), (0.0001, 0.0135)], "chrome", count=20)


def cup_holder(model, trim, frame):
    ring = [(0.036, 0.001), (0.036, 0.003), (0.033, 0.003), (0.031, -0.002)]
    model.lathe("cup_holder", frame, ring, trim.collar, smooth=50)
    model.lathe("recess", frame, [(0.033, 0.0015), (0.0001, 0.0012)], "joint_black")
