"""The floor, the firewall and the pedals; the wheel arches that come in under the dashboard."""

import math

import numpy as np

from workshop.cockpit.geometry import Frame, smoothstep

# offset from the driver, width, height
PEDALS = (-0.145, 0.055, 0.16), (-0.02, 0.075, 0.065), (0.095, 0.07, 0.065)
PEDALS_WITHOUT_CLUTCH = (-0.13, 0.055, 0.17), (0.02, 0.12, 0.065)


def floor(model, spec, body):
    half_width = body.belt_at(spec.eye[2])[0]
    front = spec.dashboard.z + spec.firewall
    rear = spec.rear_window.parcel_shelf - 0.05
    across = np.linspace(-half_width, half_width, 25)
    pan = [
        [[x, spec.floor + 0.20 * smoothstep(front - 0.30, front + 0.05, z), z] for x in across]
        for z in np.linspace(front, rear, 30)
    ]
    model.sheet("floor_pan", pan, "carpet", toward=(0, 9, 0), smooth=70)
    heights = np.linspace(spec.floor, spec.dashboard.y - 0.1, 8)
    firewall = [[[x, y, front + 0.02] for x in across] for y in heights]
    model.sheet("firewall", firewall, "carpet", toward=spec.eye)
    for rank, (offset, width, height) in enumerate(PEDALS if spec.clutch_pedal else PEDALS_WITHOUT_CLUTCH):
        y = spec.floor + 0.16 - (0.03 if rank == 0 else 0)  # the accelerator is lower
        frame = Frame((spec.eye[0] + offset, y, front - 0.16), (0, 0.55, -1))
        pedal(model, frame, width, height, spec.trim.pedals)


def pedal(model, frame, width, height, material):
    model.block("pedal", frame, (width, height, 0.012), material, 0.004)
    arm = [frame.at((0, 0, -0.006)), frame.at((0, 0.22, 0.02 - 0.10))]
    model.tube("pedal_arm", arm, 0.006, "plastic")
    for k in range(3):
        rib = frame.shifted((0, (k - 1) * height * 0.28, 0.007))
        model.block("wedge", rib, (width * 0.8, 0.006, 0.004), "rubber", 0.001, segments=1)


def wheel_arches(model, spec, body):
    """Where the front wheels come in as far as under the dashboard."""
    inner, rear = spec.wheel_arches
    front = spec.dashboard.z + spec.firewall + 0.02
    top = spec.dashboard.y - spec.dashboard.height + 0.04
    radius = 0.07
    corner = [
        (inner + radius - radius * math.sin(angle), rear + radius - radius * math.cos(angle))
        for angle in np.linspace(0, np.pi / 2, 7)
    ]
    line = [(body.belt_at(rear)[0], rear), *corner, (inner, front)]
    for side in (1, -1):
        arch = [[[side * x, y, z] for x, z in line] for y in np.linspace(spec.floor, top, 6)]
        model.sheet("wheel_arch", arch, "carpet", toward=spec.eye, smooth=50)
