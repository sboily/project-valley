"""The two unbranded buses of the valley: the town bus of the line that goes up and down it, and the coach that comes
from Grenoble or Italy. `workshop garage` writes them with the cars of the players.

Frame of a bus: s = distance to the front, y = offset from the axis (left: positive), z = height (m).
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class Bus:
    length: float
    half_width: float
    outline: tuple  # seen from the side, clockwise from the bottom of the front: (s, z)
    axles: tuple  # distance to the front
    wheel_radius: float
    window_line: tuple  # bottom and top of the windows (height)
    windscreen: tuple  # bottom and top (height)
    doors: tuple  # on the right: (start, end)
    pillars: tuple  # between the windows
    seats: tuple  # first and last row
    lower_panel: str  # colour of the lower half of the sides
    stripe: str | None = None  # colour of the line above it
    windows_to_front: bool = True  # the glass of the sides goes round to the windscreen
    roof_units: tuple = ()  # on the roof: (start, end, half width, height)


BUSES = {
    "city_bus": Bus(
        length=10.7,
        half_width=1.25,
        outline=((0.12, 0.3), (0.0, 0.55), (0.0, 1.05), (0.1, 1.9), (0.26, 2.72), (0.42, 2.92), (0.7, 3.0))
        + ((10.35, 3.0), (10.58, 2.9), (10.68, 2.7), (10.7, 0.55), (10.6, 0.3)),
        axles=(2.65, 7.95),
        wheel_radius=0.48,
        window_line=(1.28, 2.68),
        windscreen=(1.12, 2.5),
        doors=((0.55, 1.8), (5.05, 6.3)),
        pillars=(1.95, 3.5, 5.0, 6.4, 7.95, 9.3),
        seats=(2.6, 9.6),
        lower_panel="24373c",
        roof_units=((2.0, 5.2, 0.8, 0.24), (7.2, 9.4, 0.7, 0.16)),
    ),
    "coach": Bus(
        length=12.2,
        half_width=1.26,
        outline=((0.12, 0.34), (0.0, 0.6), (0.0, 1.15), (0.16, 2.0), (0.52, 3.05), (0.78, 3.32), (1.15, 3.42))
        + ((11.8, 3.42), (12.02, 3.32), (12.12, 3.1), (12.2, 1.5), (12.2, 0.6), (12.1, 0.34)),
        axles=(2.8, 8.9),
        wheel_radius=0.5,
        window_line=(1.72, 3.08),
        windscreen=(1.2, 2.95),
        doors=((0.6, 1.5), (6.6, 7.4)),
        pillars=(2.3, 3.9, 5.5, 7.1, 8.7, 10.3),
        seats=(2.4, 11.2),
        lower_panel="e4e6e6",
        stripe="2f8fb8",
        roof_units=((4.6, 7.0, 0.75, 0.2),),
    ),
}
