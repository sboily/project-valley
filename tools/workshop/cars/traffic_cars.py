"""The fifteen unbranded models of the parked cars and of the traffic, in the order of the .objects files.

Frame of a model: s = distance to the front bumper, y = offset from the axis, z = height (m). Their shape is worked
out by traffic_shape.py, their images are drawn by traffic_drawing.py.

Blender imports this module too: NumPy only.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class Box:
    """What stands behind the cab of a lorry or of a motorhome."""

    outline: tuple  # seen from the side: (s, z)
    half_width: float


@dataclass(frozen=True)
class TrafficCar:
    """Pairs of numbers: start and end along the car, unless written otherwise."""

    plate: str
    length: float
    half_width: float
    underside: float  # height
    axles: tuple
    wheel_radius: float
    roof_line: tuple  # outline seen from the side: (s, z)
    belt_line: tuple  # bottom of the windows: (s, z)
    windscreen: tuple
    rear_window: tuple | None
    side_windows: tuple
    pillars: tuple  # between the side windows
    doors: tuple  # joints
    front: str = "grille"  # "grille", "slim", "round" or "lorry"
    rear: str = "corner"  # rear lights: "corner", "bar", "tall" or "small"
    wheel: int = 0  # design: 0 five spokes, 1 many spokes, 2 steel
    lean: float = 0.3  # of the sides above the belt line: metres inwards per metre of height
    flare: float = 0.022  # of the wings around the wheels (m)
    nose: tuple = (0.20, 0.75)  # how much narrower the front end is, and over what length (m)
    tail: tuple = (0.12, 0.55)
    over_glass: float = 0.085  # from the top of the side windows to the roof (m)
    roof_bars: str | None = None  # "black" or "chrome"
    raised: bool = False  # taller plastic protections around the wheels and along the sills
    rear_doors: bool = False  # like a van: two doors at the back
    camper: bool = False  # converted van: windows, stripes and flaps on the sides and on the roof
    cover: tuple | None = None  # bed of a pick-up, under a cover
    spare_wheel: bool = False  # on the back
    box: Box | None = None

    @property
    def body_end(self):
        """Where the cab stops if it carries a box, or the whole car."""
        return self.roof_line[-1][0]

    @property
    def widest(self):
        return max(self.half_width, self.box.half_width if self.box else 0)

    @property
    def tallest(self):
        return max(z for _, z in self.roof_line + (self.box.outline if self.box else ()))


MODELS = {
    "city_car": TrafficCar(
        plate="AB-137-CD",
        length=4.05,
        half_width=0.875,
        underside=0.17,
        axles=(0.8, 3.35),
        wheel_radius=0.315,
        roof_line=(
            *((0, 0.5), (0.05, 0.64), (0.25, 0.76), (0.92, 0.92), (1.12, 0.97), (1.95, 1.4)),
            *((2.5, 1.455), (3.15, 1.43), (3.62, 1.33), (3.93, 0.97), (4.02, 0.8), (4.05, 0.58)),
        ),
        belt_line=((0, 0.56), (0.9, 0.85), (1.3, 0.91), (3.1, 0.97), (3.75, 1.03), (4.05, 0.92)),
        windscreen=(1.14, 1.93),
        rear_window=(3.64, 3.9),
        side_windows=(1.28, 3.62),
        pillars=(2.22, 3.1),
        doors=(1.22, 2.24, 3.12),
    ),
    "compact": TrafficCar(
        plate="DK-482-FM",
        length=4.45,
        half_width=0.91,
        underside=0.16,
        axles=(0.88, 3.55),
        wheel_radius=0.325,
        roof_line=(
            *((0, 0.48), (0.05, 0.64), (0.3, 0.77), (1.1, 0.94), (1.28, 0.985), (2.15, 1.4)),
            *((2.8, 1.465), (3.6, 1.44), (4.05, 1.35), (4.33, 0.99), (4.42, 0.8), (4.45, 0.56)),
        ),
        belt_line=((0, 0.55), (1.0, 0.86), (1.4, 0.92), (3.3, 0.98), (4.1, 1.03), (4.45, 0.92)),
        windscreen=(1.3, 2.13),
        rear_window=(4.07, 4.3),
        side_windows=(1.45, 4.08),
        pillars=(2.45, 3.38),
        doors=(1.38, 2.47, 3.42),
        front="slim",
        rear="bar",
        wheel=1,
    ),
    "suv": TrafficCar(
        plate="EV-905-GT",
        length=4.55,
        half_width=0.94,
        underside=0.23,
        axles=(0.88, 3.58),
        wheel_radius=0.36,
        lean=0.27,
        flare=0.035,
        roof_line=(
            *((0, 0.6), (0.05, 0.8), (0.28, 0.95), (1.08, 1.08), (1.24, 1.12), (1.98, 1.58)),
            *((2.6, 1.665), (3.55, 1.64), (4.08, 1.53), (4.4, 1.13), (4.51, 0.92), (4.55, 0.62)),
        ),
        belt_line=((0, 0.66), (1.0, 1.0), (1.4, 1.06), (3.3, 1.12), (4.1, 1.18), (4.55, 1.05)),
        windscreen=(1.26, 1.96),
        rear_window=(4.1, 4.37),
        side_windows=(1.42, 4.08),
        pillars=(2.42, 3.34),
        doors=(1.34, 2.44, 3.4),
        roof_bars="chrome",
        raised=True,
    ),
    "panel_van": TrafficCar(
        plate="FL-261-QS",
        length=4.45,
        half_width=0.93,
        underside=0.18,
        axles=(0.84, 3.55),
        wheel_radius=0.325,
        lean=0.12,
        wheel=2,
        roof_line=(
            *((0, 0.56), (0.05, 0.76), (0.25, 0.92), (0.85, 1.08), (1.0, 1.13), (1.68, 1.7)),
            *((2.1, 1.81), (3.1, 1.84), (4.15, 1.8), (4.33, 1.7), (4.42, 1.02), (4.45, 0.58)),
        ),
        belt_line=((0, 0.62), (0.8, 0.98), (1.2, 1.06), (2.6, 1.1), (4.45, 1.1)),
        windscreen=(1.02, 1.66),
        rear_window=(4.335, 4.41),
        side_windows=(1.18, 4.18),
        pillars=(2.18, 3.25),
        doors=(1.12, 2.2, 3.28),
        rear="tall",
        rear_doors=True,
    ),
    "van": TrafficCar(
        plate="GA-718-NB",
        length=5.95,
        half_width=1.02,
        underside=0.24,
        axles=(0.95, 4.95),
        wheel_radius=0.345,
        lean=0.07,
        wheel=2,
        roof_line=(
            *((0, 0.6), (0.05, 0.88), (0.25, 1.08), (0.75, 1.27), (0.9, 1.35), (1.52, 2.17), (1.78, 2.41)),
            *((2.25, 2.52), (4.0, 2.56), (5.6, 2.54), (5.83, 2.47), (5.92, 1.5), (5.95, 0.62)),
        ),
        belt_line=((0, 0.7), (0.8, 1.18), (1.1, 1.28), (5.95, 1.34)),
        windscreen=(0.92, 1.5),
        rear_window=(5.85, 5.915),
        side_windows=(1.02, 2.12),
        pillars=(),
        doors=(1.02, 2.14, 3.4),
        over_glass=0.24,
        rear="tall",
        rear_doors=True,
        camper=True,
    ),
    "saloon": TrafficCar(
        plate="BT-356-LK",
        length=4.7,
        half_width=0.915,
        underside=0.15,
        axles=(0.9, 3.75),
        wheel_radius=0.335,
        roof_line=(
            *((0, 0.46), (0.05, 0.62), (0.3, 0.74), (1.2, 0.92), (1.38, 0.965), (2.3, 1.37), (2.9, 1.43)),
            *((3.4, 1.4), (4.02, 1.1), (4.15, 1.055), (4.58, 1.02), (4.66, 0.9), (4.7, 0.55)),
        ),
        belt_line=((0, 0.54), (1.1, 0.84), (1.5, 0.9), (3.5, 0.97), (4.7, 0.95)),
        windscreen=(1.4, 2.28),
        rear_window=(3.44, 4.02),
        side_windows=(1.55, 3.85),
        pillars=(2.55, 3.42),
        doors=(1.48, 2.57, 3.45),
        rear="bar",
        wheel=1,
    ),
    "estate": TrafficCar(
        plate="CW-624-VT",
        length=4.78,
        half_width=0.915,
        underside=0.16,
        axles=(0.9, 3.75),
        wheel_radius=0.335,
        roof_line=(
            *((0, 0.46), (0.05, 0.62), (0.3, 0.74), (1.2, 0.92), (1.38, 0.965), (2.25, 1.39), (2.9, 1.46)),
            *((3.9, 1.44), (4.42, 1.36), (4.68, 0.98), (4.75, 0.8), (4.78, 0.55)),
        ),
        belt_line=((0, 0.54), (1.1, 0.84), (1.5, 0.9), (3.5, 0.97), (4.4, 1.01), (4.78, 0.92)),
        windscreen=(1.4, 2.23),
        rear_window=(4.44, 4.65),
        side_windows=(1.55, 4.42),
        pillars=(2.55, 3.42),
        doors=(1.48, 2.57, 3.48),
        roof_bars="black",
    ),
    "runabout": TrafficCar(
        plate="EH-088-JD",
        length=3.67,
        half_width=0.745,
        underside=0.2,
        axles=(0.62, 3.05),
        wheel_radius=0.29,
        lean=0.13,
        flare=0.03,
        nose=(0.09, 0.35),
        tail=(0.05, 0.3),
        roof_line=(
            *((0, 0.52), (0.03, 0.78), (0.12, 0.86), (0.85, 0.95), (0.98, 1.0), (1.42, 1.42), (1.7, 1.49)),
            *((3.05, 1.48), (3.3, 1.42), (3.57, 0.95), (3.64, 0.8), (3.67, 0.5)),
        ),
        belt_line=((0, 0.6), (0.8, 0.87), (3.67, 0.93)),
        windscreen=(1.0, 1.4),
        rear_window=(3.32, 3.54),
        side_windows=(1.1, 3.28),
        pillars=(1.95, 2.72),
        doors=(1.05, 1.97, 2.75),
        front="round",
        rear="small",
        wheel=2,
    ),
    "old_4x4": TrafficCar(
        plate="AF-745-ZS",
        length=3.9,
        half_width=0.83,
        underside=0.28,
        axles=(0.72, 3.02),
        wheel_radius=0.37,
        lean=0.09,
        flare=0.055,
        nose=(0.05, 0.25),
        tail=(0.03, 0.2),
        roof_line=(
            *((0, 0.62), (0.03, 0.9), (0.1, 1.0), (1.05, 1.08), (1.18, 1.12), (1.5, 1.66), (1.7, 1.75)),
            *((3.6, 1.76), (3.77, 1.71), (3.86, 1.05), (3.88, 0.9), (3.9, 0.55)),
        ),
        belt_line=((0, 0.7), (1.0, 1.02), (3.9, 1.05)),
        windscreen=(1.2, 1.48),
        rear_window=(3.78, 3.85),
        side_windows=(1.28, 3.66),
        pillars=(2.24, 2.32),
        doors=(1.24, 2.28),
        front="round",
        rear="small",
        wheel=2,
        raised=True,
        spare_wheel=True,
    ),
    "pickup": TrafficCar(
        plate="FN-409-RH",
        length=5.3,
        half_width=0.93,
        underside=0.27,
        axles=(0.92, 4.12),
        wheel_radius=0.385,
        lean=0.24,
        flare=0.045,
        tail=(0.05, 0.3),
        roof_line=(
            *((0, 0.62), (0.05, 0.84), (0.28, 0.99), (1.1, 1.11), (1.26, 1.15), (1.98, 1.66), (2.45, 1.75)),
            *((3.25, 1.72), (3.48, 1.63), (3.66, 1.15), (5.2, 1.14), (5.27, 1.08), (5.3, 0.6)),
        ),
        belt_line=((0, 0.68), (1.0, 1.0), (1.4, 1.06), (3.6, 1.11), (5.3, 1.1)),
        windscreen=(1.28, 1.95),
        rear_window=(3.5, 3.64),
        side_windows=(1.45, 3.44),
        pillars=(2.47,),
        doors=(1.36, 2.49, 3.4),
        rear="tall",
        raised=True,
        cover=(3.8, 5.17),
    ),
    "delivery_van": TrafficCar(
        plate="GC-532-WX",
        length=5.4,
        half_width=1.0,
        underside=0.22,
        axles=(0.95, 4.35),
        wheel_radius=0.345,
        lean=0.06,
        wheel=2,
        roof_line=(
            *((0, 0.6), (0.05, 0.88), (0.25, 1.06), (0.75, 1.22), (0.9, 1.3), (1.5, 1.95), (1.75, 2.13)),
            *((2.2, 2.22), (5.1, 2.24), (5.28, 2.17), (5.37, 1.4), (5.4, 0.6)),
        ),
        belt_line=((0, 0.7), (0.8, 1.12), (1.1, 1.2), (5.4, 1.26)),
        windscreen=(0.92, 1.48),
        rear_window=(5.3, 5.365),
        side_windows=(1.02, 2.02),
        pillars=(),
        doors=(1.02, 2.06, 3.25),
        over_glass=0.2,
        front="slim",
        rear="tall",
        rear_doors=True,
    ),
    "minibus": TrafficCar(
        plate="DV-291-PC",
        length=5.15,
        half_width=0.96,
        underside=0.2,
        axles=(0.95, 4.15),
        wheel_radius=0.34,
        lean=0.11,
        roof_line=(
            *((0, 0.58), (0.05, 0.84), (0.25, 1.0), (0.85, 1.16), (1.0, 1.22), (1.65, 1.78), (2.05, 1.92)),
            *((4.75, 1.94), (4.97, 1.86), (5.11, 1.15), (5.15, 0.6)),
        ),
        belt_line=((0, 0.66), (0.8, 1.04), (1.2, 1.12), (5.15, 1.16)),
        windscreen=(1.02, 1.62),
        rear_window=(4.99, 5.1),
        side_windows=(1.15, 4.9),
        pillars=(2.1, 3.5),
        doors=(1.1, 2.14, 3.4),
        over_glass=0.13,
        rear="tall",
        wheel=1,
    ),
    "motorhome": TrafficCar(
        plate="FT-873-GM",
        length=6.6,
        half_width=1.0,
        underside=0.24,
        axles=(0.95, 4.7),
        wheel_radius=0.345,
        lean=0.07,
        wheel=2,
        roof_line=(
            (0, 0.6),
            (0.05, 0.88),
            (0.25, 1.08),
            (0.75, 1.27),
            (0.9, 1.35),
            (1.5, 2.12),
            (1.7, 2.2),
            (2.3, 2.2),
        ),
        belt_line=((0, 0.7), (0.8, 1.18), (1.1, 1.28), (2.3, 1.3)),
        windscreen=(0.92, 1.45),
        rear_window=None,
        side_windows=(1.02, 1.98),
        pillars=(),
        doors=(1.02, 2.0),
        over_glass=0.24,
        rear="tall",
        camper=True,
        box=Box(
            outline=(
                *((2.12, 0.36), (2.12, 2.08), (1.4, 2.12), (1.0, 2.24), (0.98, 2.46), (1.25, 2.84), (1.7, 2.98)),
                *((6.35, 2.96), (6.55, 2.84), (6.6, 2.6), (6.6, 0.42)),
            ),
            half_width=1.13,
        ),
    ),
    "lorry": TrafficCar(
        plate="EZ-160-BF",
        length=7.2,
        half_width=1.05,
        underside=0.3,
        axles=(1.12, 5.45),
        wheel_radius=0.43,
        lean=0.05,
        flare=0.0,
        nose=(0.07, 0.3),
        wheel=2,
        roof_line=((0, 0.6), (0.03, 1.2), (0.1, 1.4), (0.4, 2.3), (0.6, 2.46), (1.6, 2.5)),
        belt_line=((0, 0.8), (0.1, 1.3), (0.5, 1.36), (1.6, 1.38)),
        windscreen=(0.11, 0.39),
        rear_window=None,
        side_windows=(0.52, 1.36),
        pillars=(),
        doors=(0.46, 1.42),
        over_glass=0.24,
        front="lorry",
        rear="small",
        box=Box(outline=((1.74, 0.98), (1.74, 3.2), (7.2, 3.2), (7.2, 0.98)), half_width=1.15),
    ),
    "bus": TrafficCar(
        plate="GF-037-HA",
        length=8.6,
        half_width=1.2,
        underside=0.3,
        axles=(1.9, 6.4),
        wheel_radius=0.45,
        lean=0.03,
        flare=0.0,
        nose=(0.07, 0.4),
        tail=(0.04, 0.3),
        wheel=2,
        roof_line=(
            *((0, 0.6), (0.03, 1.12), (0.3, 2.4), (0.52, 2.76), (0.9, 2.86), (8.2, 2.86)),
            *((8.48, 2.74), (8.57, 1.5), (8.6, 0.6)),
        ),
        belt_line=((0, 0.75), (0.05, 1.08), (0.4, 1.16), (8.6, 1.22)),
        windscreen=(0.06, 0.4),
        rear_window=(8.5, 8.56),
        side_windows=(0.6, 8.25),
        pillars=(1.62, 2.95, 4.3, 5.65, 7.0),
        doors=(0.66, 1.62),
        over_glass=0.42,
        front="lorry",
        rear="tall",
    ),
}
NAMES = list(MODELS)
