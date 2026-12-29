"""The rumble of a waterfall, as heard from its foot: masses of water landing one after the other, and the spray."""

import numpy as np

from workshop.sounds.synthesis import (
    SHIPPED,
    at_loudness,
    band,
    filtered,
    high_pass,
    length_of,
    low_pass,
    slow_wave,
    write,
)

LEVEL = -20  # dB
LONG = length_of(8.0)


def write_water():
    random = np.random.default_rng(67)
    rumble = filtered(random.standard_normal(LONG), band(170, 130), high_pass(45), low_pass(900))
    splashes = filtered(random.standard_normal(LONG), band(700, 500), low_pass(3000))
    spray = filtered(random.standard_normal(LONG), high_pass(1500), low_pass(7000))
    sound = (
        rumble / rumble.std() * (0.75 + 0.5 * slow_wave(random, LONG, 0.4, 3))
        + 0.7 * splashes / splashes.std() * (0.6 + 0.8 * slow_wave(random, LONG, 0.6, 5))
        + 0.35 * spray / spray.std() * (0.8 + 0.4 * slow_wave(random, LONG, 0.5, 4))
    )
    write("waterfall", at_loudness(sound, LEVEL), folder=SHIPPED)
