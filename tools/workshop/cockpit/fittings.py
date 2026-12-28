"""What only one car has: grab bar of the off-roader; radio, pull knobs, glove box and floor levers of the truck."""

from workshop.cockpit.dashboard import BANNER, NOSE
from workshop.cockpit.geometry import Frame, circle, rounded_rectangle, smooth_curve, superellipse

FORWARDS = (0, 0, 1)


def grab_bar(model, spec, dash):
    """In front of the passenger of the off-roader."""
    right, left = (dash.frame_at(x, NOSE) for x in (-0.56, -0.30))
    path = [
        right.at((0, 0, -0.005)),
        right.at((0, 0, 0.030)),
        right.at((0.03, 0, 0.045)),
        left.at((-0.03, 0, 0.045)),
        left.at((0, 0, 0.030)),
        left.at((0, 0, -0.005)),
    ]
    model.sweep("bar", smooth_curve(path, 28), superellipse(0.030, 0.022, 3, 18), "leather", smooth=70)
    for foot in (right, left):
        plate = rounded_rectangle(0.052, 0.040, 0.008, 5)
        model.slab("bar_panel", foot, plate, (-0.006, 0.003), spec.trim.collar, bevel=0.001)


# ---------------------------------------------------------------- dashboard of the truck
def truck_dashboard(model, spec, dash):
    """Radio, pull knobs and glove box, on the painted sheet metal."""
    radio(model, spec, dash.frame_at(-0.02, BANNER))
    for x in (-0.24, -0.30, -0.36):
        pull_knob(model, dash.frame_at(x, BANNER))
    glove_box(model, spec, dash.frame_at(-0.54, BANNER))


def radio(model, spec, frame):
    chrome_ring(model, spec, frame, 0.24, 0.078)
    face = rounded_rectangle(0.224, 0.064, 0.008, 6)
    model.slab("radio_face", frame, face, (-0.004, 0.003), "ivory", bevel=0.0012)
    dial = rounded_rectangle(0.120, 0.026, 0.004, 5)
    model.slab("radio_dial", frame.shifted((0, 0.010, 0.003)), dial, (-0.001, 0.0012), "ivory_black")
    needle = [frame.at((0.02, 0.0, 0.0048)), frame.at((0.02, 0.020, 0.0048))]
    model.sweep("radio_needle", needle, circle(0.0011, 6), "red", up=(1, 0, 0))
    knob = [(0.017, 0), (0.017, 0.004), (0.0145, 0.006), (0.014, 0.018), (0.012, 0.0205), (0.0001, 0.021)]
    materials = ["chrome"] * 2 + ["ivory_black"] * 3
    for x in (-0.088, 0.088):
        model.lathe("radio_knob", frame.shifted((x, 0, 0.003)), knob, materials, count=36, smooth=40)
    for i in range(5):
        button = frame.shifted(((i - 2) * 0.024, -0.018, 0.003))
        model.block("radio_button", button, (0.021, 0.012, 0.010), "ivory_black", 0.002)


def pull_knob(model, frame):
    profile = [
        (0.011, 0),
        (0.011, 0.002),
        (0.0045, 0.003),
        (0.0045, 0.016),
        (0.0125, 0.018),
        (0.0135, 0.024),
        (0.011, 0.029),
        (0.0001, 0.031),
    ]
    materials = ["chrome"] * 3 + ["ivory_black"] * 4
    model.lathe("pull_tab", frame, profile, materials, count=28, smooth=45)


def glove_box(model, spec, frame):
    chrome_ring(model, spec, frame, 0.30, 0.10)
    lid = rounded_rectangle(0.285, 0.086, 0.012, 6)
    model.slab("glove_box", frame, lid, (-0.004, 0.004), "sheet_metal", bevel=0.002)
    lock = [(0.011, 0), (0.011, 0.004), (0.008, 0.006), (0.0001, 0.0062)]
    model.lathe("lock", frame.shifted((0, 0.022, 0.004)), lock, "chrome", count=28)


def chrome_ring(model, spec, frame, width, height):
    outline = rounded_rectangle(width, height, 0.012, 6)
    profile = (1.0, -0.003), (1.0, 0.003), (0.985, 0.0045), (0.96, 0.003), (0.95, -0.004)
    rings = [frame.lay(outline * size, out) for size, out in profile]
    model.sheet("trim_ring", rings, "chrome", closed=True, toward=spec.eye, smooth=60)


# ---------------------------------------------------------------- levers of the truck
def floor_levers(model, spec):
    """Long gear lever that comes out of the floor, and that of the handbrake."""
    y = spec.floor
    lever = smooth_curve([(0.02, y, 0.30), (0.03, y + 0.20, 0.27), (0.05, y + 0.42, 0.20), (0.06, y + 0.56, 0.11)], 24)
    model.sweep("lever", lever, circle(0.0085, 14), "chrome", up=(1, 0, 0), smooth=80)
    ball = [
        (0.009, -0.005),
        (0.018, 0.002),
        (0.0235, 0.014),
        (0.0245, 0.024),
        (0.020, 0.037),
        (0.010, 0.044),
        (0.0001, 0.0455),
    ]
    top = Frame((0.06, y + 0.56, 0.11), (0.02, 0.85, -0.45), FORWARDS)
    model.lathe("ball", top, ball, "ivory_black", count=32, smooth=80)
    gaiter = [(0.055, 0.0), (0.052, 0.02), (0.040, 0.035), (0.036, 0.05), (0.024, 0.062), (0.018, 0.085), (0.011, 0.10)]
    foot = Frame((0.02, y, 0.30), (0.03, 1, -0.1), FORWARDS)
    model.lathe("gaiter", foot, gaiter, "rubber", count=32, smooth=70)
    brake = smooth_curve([(-0.10, y, 0.18), (-0.10, y + 0.22, 0.12), (-0.10, y + 0.36, 0.05)], 14)
    model.sweep("truck_handbrake", brake, superellipse(0.022, 0.010, 3, 12), "plastic", up=FORWARDS)
    grip = [(-0.10, y + 0.34, 0.058), (-0.10, y + 0.46, 0.0)]
    model.sweep("brake_grip", grip, circle(0.014, 14), "rubber", up=(1, 0, 0), smooth=70)
