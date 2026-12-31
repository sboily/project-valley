"""The microlight: its small flat four at a few speeds, with the propeller that it turns through a gearbox."""

import numpy as np

from workshop.sounds.engine_profiles import Cylinder, EngineProfile
from workshop.sounds.engines import EngineLoop
from workshop.sounds.synthesis import SHIPPED, at_loudness, band, clock, filtered, low_pass, rms, whole_waves, write

ENGINE = EngineProfile(
    speeds=(2000, 3400, 5400),
    cylinders=(Cylinder(0, 0, 0.30), Cylinder(180, 0, 0.55), Cylinder(360, 0, 0.34), Cylinder(540, 0, 0.60)),
    line_length=1.1,
    line_reflection=0.5,
    formants=((130, 60, 1.0), (290, 130, 1.0), (640, 300, 0.7), (1400, 600, 0.4)),
    cutoff_open=3000,
    cutoff_released=1500,
    intake_frequency=460,
    intake_gain=0.5,
    breath=0.2,
    saturation=1.4,
    balance_at_idle=(-6, -2, -8, -16, -30),
    balance_at_top=(-9, -3, -4.5, -12, -25),
)
GEARBOX, BLADES = 2.43, 3  # the propeller turns that much slower than the engine
BITE = 0.8  # of the propeller, against the engine at full speed
LEVELS = (-25, -20, -16)  # dB


def write_microlight():
    for rank, (speed, level) in enumerate(zip(ENGINE.speeds, LEVELS, strict=True)):
        engine = EngineLoop(ENGINE, speed, True, seed=4000 + rank).compute()
        engine = engine / rms(engine)
        sound = engine + _propeller(len(engine), speed) * BITE * (speed / ENGINE.speeds[-1]) ** 1.5
        write(f"microlight_{speed}", at_loudness(sound, level), folder=SHIPPED, thin=2)


def _propeller(length, speed):
    """Each blade slaps the air behind the trike: a hum with sharp harmonics, and a chopped breath."""
    t = clock(length)
    passing = whole_waves(speed / 60 / GEARBOX * BLADES, length)
    hum = sum(np.sin(2 * np.pi * passing * k * t + k) / k**0.8 for k in range(1, 9))
    noise = np.random.default_rng(speed).standard_normal(length)
    chopped = filtered(noise, band(700, 900), low_pass(3500)) * (0.4 + 0.6 * np.sin(np.pi * passing * t) ** 4)
    return hum / rms(hum) + 0.55 * chopped / rms(chopped)
