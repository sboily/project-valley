"""The dashboard: a profile that varies across the car, its trimmings and its vents."""

import math

import numpy as np

from workshop.cockpit.geometry import Frame, circle, fillet, rounded_rectangle, smoothstep, unit

# bands of the profile, from the windscreen to the feet
NOSE, BANNER, FACE = 2, 4, 7
RADII = (0, 0.05, 0.024, 0.022, 0.008, 0.008, 0.02, 0.06, 0.08, 0)  # of the corners of the profile (m)


class Dashboard:
    """Surface of the dashboard, on which the other parts are laid."""

    def __init__(self, spec, body):
        self.eye = np.array(spec.eye)
        self.x = np.linspace(-1, 1, 97) * spec.dashboard.half_width
        rows, divisions = [], None
        for x in self.x:
            line, segments, divisions = fillet(self._profile(spec.dashboard, body, x), RADII, divisions=divisions)
            rows.append(np.c_[np.full(len(line), x), line[:, 1], line[:, 0]])
        self.grid = np.array(rows)  # (across, along the profile, 3)
        self.segments = segments
        self._bands = {band: np.nonzero(np.array(segments) == band)[0] for band in (NOSE, BANNER, FACE)}

    @staticmethod
    def _profile(dash, body, x):
        """Points (z, y) from the windscreen to the feet."""
        share = abs(x) / dash.half_width
        y_glass, z_glass = body.windscreen_foot(x)
        z_glass = z_glass + 0.04
        z = dash.z - dash.bulge * (1 - share * share) + dash.roll * smoothstep(0.72, 1.0, share)
        y = dash.y - dash.drop * share**2.5
        return [
            (z_glass, y_glass - 0.045),
            (max(z_glass - 0.10, z + 0.06), (y_glass + y) / 2 + 0.004),
            (z + 0.012, y),
            (z, y - dash.nose),
            (z + 0.030, y - dash.nose - 0.012),
            (z + 0.026, y - dash.nose - 0.012 - dash.banner),
            (z + 0.006, y - dash.nose - 0.02 - dash.banner),
            (z + 0.004, y - dash.height * 0.66),
            (z + 0.07, y - dash.height),
            (z + 0.30, y - dash.height - 0.12),
        ]

    def first(self, band):
        """Rank along the profile of the first point of a band."""
        return self._bands[band][0]

    def last(self, band):
        return self._bands[band][-1]

    def _point(self, x, rank):
        """Point of the surface; the rank along the profile is not always whole."""
        before, share = int(rank), rank % 1
        after = min(before + 1, self.grid.shape[1] - 1)
        line = self.grid[:, before] * (1 - share) + self.grid[:, after] * share
        return np.array([np.interp(x, self.x, line[:, k]) for k in range(3)])

    def frame_at(self, x, band, share=0.5):
        """Frame laid on a band, turned towards the driver. share: from its top to its bottom."""
        rank = self.first(band) + share * (self.last(band) + 1 - self.first(band))
        place = self._point(x, rank)
        across = self._point(x + 0.01, rank) - self._point(x - 0.01, rank)
        down = self._point(x, rank + 0.5) - self._point(x, rank - 0.5)
        normal = unit(np.cross(across, down))
        return Frame(place, normal if normal @ (self.eye - place) > 0 else -normal)

    def on_top(self, x, z):
        """Point of the top closest to a distance z."""
        reference = self.grid[len(self.x) // 4, :, 2]
        below = np.arange(len(reference)) > self.first(NOSE)
        rank = int(np.argmin(abs(reference - z) + below * 9))
        return np.array([x, *(float(np.interp(x, self.x, self.grid[:, rank, k])) for k in (1, 2))])


def draw_dashboard(model, spec, dash):
    trim = spec.trim
    bands = (
        [trim.dashboard] * 3 + ["joint_black", trim.banner, "joint_black"] + [trim.lower_dashboard] * 3 + ["plastic"]
    )
    materials = [bands[min(segment, 9)] for segment in dash.segments]
    model.sheet("dash", dash.grid, materials, toward=(0, spec.eye[1], spec.eye[2]), smooth=50)
    # metal piping under the banner
    line = dash.grid[2:-2, dash.last(BANNER) + 1]
    normals = np.array([dash.frame_at(x, BANNER, 0.9).front for x in dash.x[2:-2]])
    model.sweep("piping", line + normals * 0.002, circle(0.0022, 8), trim.piping, smooth=80)
    if trim.seam:
        nose_seam(model, trim.seam, dash)
    if spec.dashboard.cushion:
        airbag_outline(model, spec.dashboard, dash)


def nose_seam(model, material, dash):
    """Double seam along the nose, on each side of a fold."""
    rank = dash.first(NOSE)
    line = dash.grid[2:-2, rank]
    down, across = np.gradient(dash.grid, axis=1)[2:-2, rank], np.gradient(dash.grid, axis=0)[2:-2, rank]
    normals = np.array([unit(n if n[1] > 0 else -n) for n in np.cross(across, down)])
    for offset in (-0.004, 0.004):
        model.stitches(line + normals * 0.0004, normals, material, offset=offset)
    model.sweep("fold", line - normals * 0.0002, circle(0.0012, 6), "joint_black", capped=False)


def airbag_outline(model, spec, dash):
    """In front of the passenger."""
    outer, inner = -spec.half_width * 0.82, -spec.half_width * 0.30
    near, far = spec.z + 0.075, spec.z + 0.185
    corners = [(outer, near), (inner, near), (inner, far), (outer, far)]
    sides = [np.linspace(corners[i], corners[(i + 1) % 4], 14, endpoint=False) for i in range(4)]
    line = np.array([dash.on_top(*point) for point in np.vstack([*sides, corners[:1]])])
    model.sweep("cushion_line", line + np.array([0, 0.0004, 0]), circle(0.0014, 6), "joint_black", capped=False)


# ---------------------------------------------------------------- vents
def vents(model, spec, dash):
    for vent in spec.vents:
        frame = dash.frame_at(vent.x, BANNER).shifted((0, 0, 0.001))
        if vent.round:
            round_vent(model, spec, frame, vent.height / 2)
        else:
            straight_vent(model, spec, frame, vent)


def round_vent(model, spec, frame, radius):
    """Turbine of twelve blades."""
    collar = spec.trim.collar
    ring = [
        (radius + 0.004, -0.004),
        (radius + 0.006, 0.004),
        (radius + 0.002, 0.0085),
        (radius - 0.004, 0.006),
        (radius - 0.006, -0.012),
    ]
    model.lathe("collar", frame, ring, collar, smooth=60)
    model.lathe("back_panel", frame, [(radius - 0.005, -0.012), (0.0001, -0.014)], "joint_black")
    hub = [(radius * 0.26, -0.01), (radius * 0.26, 0.002), (radius * 0.2, 0.005), (0.0001, 0.0058)]
    model.lathe("hub", frame, hub, collar, smooth=50)
    for k in range(12):
        angle = k * np.pi / 6
        out = np.array([math.cos(angle), math.sin(angle), 0])
        side = np.array([-out[1], out[0], 0])
        blade = [
            frame.at(out * distance + side * offset + np.array([0, 0, height]))
            for distance, offset, height in (
                (radius * 0.24, -0.001, -0.008),
                (radius - 0.005, -0.001, -0.008),
                (radius - 0.005, 0.004, 0.002),
                (radius * 0.24, 0.003, 0.002),
            )
        ]
        model.add("vane", blade, [(0, 1, 2, 3)], "plastic_2", thickness=0.0012, toward=spec.eye)


def straight_vent(model, spec, frame, vent):
    """Flat slats in a frame."""
    width, height = vent.width, vent.height
    outline = rounded_rectangle(width, height, min(height * 0.32, 0.012), 6)
    profile = (1.0, -0.002), (1.0, 0.004), (0.975, 0.0055), (0.94, 0.003), (0.92, -0.022)  # size, height
    rings = [frame.lay(outline * size, out) for size, out in profile]
    model.sheet("vent_frame", rings, spec.trim.collar, closed=True, toward=spec.eye, smooth=50)
    back = frame.lay(outline * 0.93, -0.020)
    model.add("vent_back", back, [tuple(range(len(outline)))], "joint_black", toward=spec.eye)
    count = max(3, int(height / 0.0125))
    for k in range(count):
        y = (k + 0.5) / count * height * 0.92 - height * 0.46
        slat = Frame(frame.at((0, y, -0.006)), frame.front + frame.up * 0.35, frame.up)
        model.block("slat", slat, (width * 0.93, 0.0022, 0.014), "plastic_2", 0.0007, segments=1)
    tab = frame.shifted((width * 0.12, 0, 0.001))
    model.block("pull_tab", tab, (0.012, height * 0.30, 0.008), spec.trim.collar, 0.002)
