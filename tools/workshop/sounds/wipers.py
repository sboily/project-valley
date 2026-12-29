"""The stroke of a wiper heard from the driver's seat: rubber on wet glass, the motor, the knock when it turns back."""

import numpy as np

from workshop.sounds.synthesis import SHIPPED, at_loudness, band, clock, filtered, high_pass, length_of, low_pass, write

DURATION = 0.72  # of a slow stroke (s)
LEVEL = -24  # dB


def write_wipers():
    random = np.random.default_rng(17)
    length = length_of(DURATION + 0.12)
    t = clock(length)
    turn = np.clip(t / DURATION, 0, 1)
    speed = np.sin(np.pi * turn)  # the blade starts and stops gently
    rubber = filtered(random.standard_normal(length), band(900, 500), high_pass(350), low_pass(2600))
    water = filtered(random.standard_normal(length), band(3000, 1500), high_pass(1200), low_pass(6000))
    rubbing = (rubber / rubber.std() + 0.35 * water / water.std()) * speed**1.3
    motor = 0.35 * speed * (np.sin(2 * np.pi * 118 * t) + 0.5 * np.sin(2 * np.pi * 236 * t + 1.0))
    since = t - DURATION * 0.97
    knock = np.where(since > 0, np.exp(-since / 0.018) * np.sin(2 * np.pi * 96 * since), 0) * 3.0
    write("wiper", at_loudness(rubbing + motor + knock, LEVEL), looped=False, folder=SHIPPED)
