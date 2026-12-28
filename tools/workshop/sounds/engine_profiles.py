"""The engines of the game: what makes each of them sound like itself."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Cylinder:
    ignition: float  # degrees, out of the 720 of a cycle
    line: int  # exhaust line it blows into
    pipe: float  # length of its own pipe (m)


@dataclass(frozen=True)
class EngineProfile:
    speeds: tuple  # one loop per speed (rev/min), from idle to the highest
    cylinders: tuple
    line_length: float  # exhaust line, after the cylinders have joined (m)
    line_reflection: float  # share of the wave sent back by its end
    formants: tuple  # resonances of the silencer: Hz, width (Hz), gain
    cutoff_open: float  # low-pass filter with the throttle open (Hz)
    cutoff_released: float
    intake_frequency: float  # resonance of the air box (Hz)
    intake_gain: float
    breath: float  # hiss of the gases
    saturation: float
    # balance in each of the bands of engines.BANDS (dB), throttle open: at idle, then at the highest speed
    balance_at_idle: tuple
    balance_at_top: tuple
    backfires: float = 0.0
    knock: float = 0.0  # of a diesel
    turbo: float = 0.0
    gear_whine: float = 0.0


def evenly_fired(count, line=lambda i: 0, pipe=lambda i: 0.45):
    return tuple(Cylinder(720 / count * i, line(i), pipe(i)) for i in range(count))


PROFILES = {
    "six": EngineProfile(
        speeds=(900, 1300, 1850, 2650, 3700, 5100, 7000),
        cylinders=evenly_fired(6, pipe=lambda i: 0.42 + 0.05 * (i % 3)),
        line_length=2.6,
        line_reflection=0.55,
        formants=((115, 60, 1.0), (260, 120, 0.9), (560, 260, 0.8), (1250, 600, 0.5)),
        cutoff_open=3600,
        cutoff_released=1300,
        intake_frequency=420,
        intake_gain=0.55,
        breath=0.16,
        saturation=1.5,
        backfires=0.3,
        balance_at_idle=(-7, -2, -9, -17, -30),
        balance_at_top=(-13, -3, -4, -11, -23),
    ),
    "v12": EngineProfile(
        speeds=(950, 1400, 2050, 3000, 4300, 6100, 8500),
        cylinders=evenly_fired(12, line=lambda i: i % 2, pipe=lambda i: 0.5 + 0.03 * (i % 6)),
        line_length=1.9,
        line_reflection=0.5,
        formants=((140, 70, 0.7), (330, 160, 0.9), (820, 380, 1.0), (1900, 900, 0.8)),
        cutoff_open=5600,
        cutoff_released=1700,
        intake_frequency=620,
        intake_gain=0.6,
        breath=0.14,
        saturation=1.7,
        backfires=0.6,
        balance_at_idle=(-9, -2, -8, -15, -28),
        balance_at_top=(-15, -5, -2.5, -8, -19),
    ),
    # cross-plane V8: each bank coughs irregularly, hence the rumble
    "eight": EngineProfile(
        speeds=(950, 1400, 2050, 2950, 4200, 5900, 8000),
        cylinders=(
            Cylinder(0, 0, 0.40),
            Cylinder(90, 1, 0.62),
            Cylinder(180, 1, 0.48),
            Cylinder(270, 0, 0.70),
            Cylinder(360, 1, 0.55),
            Cylinder(450, 0, 0.44),
            Cylinder(540, 0, 0.66),
            Cylinder(630, 1, 0.50),
        ),
        line_length=2.3,
        line_reflection=0.6,
        formants=((90, 45, 1.2), (190, 90, 1.1), (430, 200, 0.9), (1100, 520, 0.6)),
        cutoff_open=4200,
        cutoff_released=1200,
        intake_frequency=360,
        intake_gain=0.5,
        breath=0.15,
        saturation=1.9,
        backfires=0.8,
        balance_at_idle=(-4, -3, -9, -17, -30),
        balance_at_top=(-10, -3, -4.5, -12, -24),
    ),
    # flat four, unequal pipes
    "four": EngineProfile(
        speeds=(850, 1250, 1800, 2550, 3600, 4900, 6700),
        cylinders=(Cylinder(0, 0, 0.35), Cylinder(180, 0, 1.05), Cylinder(360, 0, 0.42), Cylinder(540, 0, 0.98)),
        line_length=2.4,
        line_reflection=0.58,
        formants=((100, 50, 1.1), (215, 100, 1.1), (470, 220, 0.8), (980, 450, 0.5)),
        cutoff_open=3400,
        cutoff_released=1200,
        intake_frequency=380,
        intake_gain=0.5,
        breath=0.18,
        saturation=1.6,
        backfires=0.5,
        turbo=0.05,
        balance_at_idle=(-5, -3, -9, -16, -30),
        balance_at_top=(-10, -3, -4.5, -11, -23),
    ),
    "diesel": EngineProfile(
        speeds=(750, 1100, 1550, 2200, 3150, 4500),
        cylinders=evenly_fired(4, pipe=lambda i: 0.4 + 0.04 * i),
        line_length=3.0,
        line_reflection=0.4,
        formants=((85, 45, 1.0), (180, 90, 0.9), (390, 200, 0.6), (900, 500, 0.4)),
        cutoff_open=1500,
        cutoff_released=800,
        intake_frequency=280,
        intake_gain=0.4,
        breath=0.12,
        saturation=1.2,
        knock=0.55,
        turbo=0.06,
        balance_at_idle=(-6, -4, -6, -11, -26),
        balance_at_top=(-8, -3, -5.5, -12, -24),
    ),
    "truck": EngineProfile(
        speeds=(550, 800, 1150, 1650, 2300, 2900),
        cylinders=evenly_fired(6, pipe=lambda i: 0.5 + 0.06 * (i % 3)),
        line_length=3.6,
        line_reflection=0.5,
        formants=((70, 35, 1.2), (150, 70, 1.1), (320, 160, 0.8), (760, 400, 0.5)),
        cutoff_open=1700,
        cutoff_released=900,
        intake_frequency=210,
        intake_gain=0.5,
        breath=0.16,
        saturation=1.4,
        knock=0.7,
        gear_whine=0.05,
        balance_at_idle=(-5, -4, -6, -12, -27),
        balance_at_top=(-7, -3, -5.5, -13, -26),
    ),
}
