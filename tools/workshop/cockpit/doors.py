"""The doors: trimmed panel, handle, window switches, speaker."""

import numpy as np

from workshop.cockpit.geometry import (
    Frame,
    circle,
    fillet,
    rounded_rectangle,
    smooth_curve,
    smoothstep,
    superellipse,
)

FORWARDS = (0, 0, 1)
RADII = (0, 0.012, 0.022, 0.02, 0.008, 0.03, 0.02, 0.022, 0.03, 0.05, 0)  # of the corners of the profile (m)
SEAM_BAND, PANEL_BAND, ARMREST_BAND = 3, 4, 6  # of the profile, from the window to the floor


class DoorPanel:
    """Profile of the door, from the window to the floor, all along the car."""

    def __init__(self, spec, body):
        self.spec, self.body = spec, body
        front = max(spec.doors.front, spec.dashboard.z + spec.firewall + 0.03)
        self.z = np.linspace(front, spec.doors.rear, 84)
        rows, divisions = [], None
        for z in self.z:
            line, segments, divisions = fillet(self._profile(z), RADII, divisions=divisions)
            rows.append(np.c_[line, np.full(len(line), z)])
        self.grid = np.array(rows)  # (along the car, down the door, 3)
        self.segments = segments

    def _profile(self, z):
        """Points (x, y); the armrest swells between its two ends."""
        front, rear = self.spec.doors.armrest
        x, y = self.body.belt_at(z)
        height = y - self.spec.floor
        swell = smoothstep(front + 0.04, front - 0.06, z) * smoothstep(rear - 0.02, rear + 0.10, z)
        return [
            (x + 0.02, y - 0.05),
            (x + 0.004, y + 0.004),
            (x - 0.050, y),
            (x - 0.062, y - 0.055),
            (x - 0.040 - 0.008 * swell, y - 0.075),
            (x - 0.038, y - height * 0.30),
            (x - 0.040 - 0.060 * swell, y - height * 0.335),
            (x - 0.042 - 0.062 * swell, y - height * 0.42),
            (x - 0.036, y - height * 0.49),
            (x - 0.042 - 0.02 * swell, y - height * 0.76),
            (x - 0.030, self.spec.floor),
        ]

    def first(self, band):
        """Rank, down the door, of the first point of a band."""
        return self.segments.index(band)


def doors(model, spec, body):
    trim, panel = spec.trim, DoorPanel(spec, body)
    bands = [trim.door_top] * 3 + ["joint_black", trim.door] + [trim.armrest] * 2
    bands += [trim.lower_dashboard] + [trim.door_bottom] * 2 + ["plastic"]
    materials = [bands[min(segment, 10)] for segment in panel.segments]
    model.sheet("door", panel.grid, materials, toward=spec.eye, mirror=True, smooth=55)
    if trim.seam:
        line = panel.grid[4:-4, panel.first(SEAM_BAND) - 2] + np.array([-0.001, 0, 0])
        for side in (1, -1):
            model.stitches(line * np.array([side, 1, 1]), (-side * 0.95, 0.3, 0), trim.seam)
    line = panel.grid[2:-2, panel.first(PANEL_BAND)] + np.array([-0.0015, 0, 0])
    model.sweep("door_trim_line", line, circle(0.0022, 8), trim.piping, mirror=True, smooth=80)
    door_handle(model, spec, body)
    window_switches(model, spec, panel)
    speaker(model, spec, body)


def door_handle(model, spec, body):
    z = spec.doors.armrest[0] - 0.13
    x, y = body.belt_at(z)
    frame = Frame((x - 0.043, y - (y - spec.floor) * 0.20, z), (-1, 0.12, -0.1))
    cup = rounded_rectangle(0.125, 0.042, 0.016, 6)
    model.slab("handle_cup", frame, cup, (-0.004, 0.0015), "plastic_2", mirror=True, bevel=0.001)
    path = smooth_curve(
        [frame.at(p) for p in ((-0.048, 0, 0), (-0.030, 0, 0.012), (0.02, 0, 0.014), (0.050, 0, 0.004))], 14
    )
    section = superellipse(0.019, 0.006, 3, 12)
    model.sweep("door_handle", path, section, spec.trim.collar, up=frame.front, mirror=True, smooth=60)


def window_switches(model, spec, panel):
    """On the armrest of the driver."""
    nearest = int(np.argmin(abs(panel.z - (spec.doors.armrest[0] - 0.06))))
    place = panel.grid[nearest, panel.first(ARMREST_BAND)] + np.array([0.018, 0.004, 0])
    frame = Frame(place, (-0.12, 1, 0), FORWARDS)
    plate = rounded_rectangle(0.052, 0.125, 0.012, 6)
    model.slab("switch_panel", frame, plate, (-0.006, 0.002), "gloss_black", bevel=0.001)
    for i in range(4):
        x, y = (i % 2 - 0.5) * 0.024, (i // 2 - 0.5) * 0.042 + 0.012
        switch = Frame(frame.at((x, y, 0.003)), (-0.12, 1, 0.25), FORWARDS)
        model.block("window_switch", switch, (0.018, 0.026, 0.009), "plastic_2", 0.003)


def speaker(model, spec, body):
    z = spec.doors.armrest[0] + 0.02
    x, y = body.belt_at(z)
    frame = Frame((x - 0.040, y - (y - spec.floor) * 0.72, z), (-1, 0.1, -0.05))
    ring = [(0.082, -0.004), (0.082, 0.004), (0.076, 0.006), (0.073, 0.003)]
    model.lathe("speaker", frame, ring, spec.trim.collar, mirror=True, smooth=50)
    grille = [(0.0735, 0.002), (0.05, 0.0045), (0.0001, 0.0055)]
    model.lathe("grille", frame, grille, "grille", mirror=True, smooth=70)
