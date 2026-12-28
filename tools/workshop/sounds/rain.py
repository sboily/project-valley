"""Rain as the car makes it heard: drops drumming on the roof, water thrown up by the tyres."""

import numpy as np

from workshop.sounds.synthesis import (
    RATE,
    SHIPPED,
    at_loudness,
    band,
    filtered,
    high_pass,
    length_of,
    low_pass,
    pulses,
    slow_wave,
    write,
)

LEVEL = -20  # dB
LONG = length_of(6.0)


def write_rain():
    random = np.random.default_rng(11)
    write("rain_on_roof", at_loudness(roof(random), LEVEL), folder=SHIPPED)
    write("wet_road", at_loudness(wet_road(random), LEVEL), folder=SHIPPED)


def roof(random):
    """Sheet metal under a lining: many dull taps, a few big drops close to the ear, a soft rustle behind."""
    taps = np.zeros(LONG)
    for frequency, fading, rate, size in ((210, 0.012, 160, 1.0), (380, 0.007, 260, 0.75), (760, 0.004, 340, 0.45)):
        count = int(rate * LONG / RATE)
        starts = random.uniform(0, LONG, count)
        strengths = random.lognormal(-0.5, 0.8, count) * random.choice([-1, 1], count) * size

        def tap(t, frequency=frequency, fading=fading):
            return np.sin(2 * np.pi * frequency * t) * np.exp(-t / fading)

        taps += pulses(LONG, starts, strengths, tap, 0.06)
    rustle = filtered(random.standard_normal(LONG), high_pass(250), low_pass(1500))
    return taps / taps.std() + 0.5 * rustle / rustle.std() * (0.8 + 0.4 * slow_wave(random, LONG, 0.3, 2))


def wet_road(random):
    """The hiss of the water leaving the tread, and the splashes against the wheel arches."""
    hiss = filtered(random.standard_normal(LONG), band(4200, 2600), high_pass(900), low_pass(9000))
    wash = filtered(random.standard_normal(LONG), band(1300, 700), low_pass(3200))
    arches = filtered(random.standard_normal(LONG), high_pass(90), low_pass(420))
    return (
        hiss / hiss.std() * (0.85 + 0.3 * slow_wave(random, LONG, 0.5, 4))
        + 0.6 * wash / wash.std() * (0.6 + 0.8 * slow_wave(random, LONG, 1, 9))
        + 0.55 * arches / arches.std() * (0.5 + slow_wave(random, LONG, 1, 7))
    )
