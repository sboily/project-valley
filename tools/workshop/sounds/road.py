"""What the car makes heard by moving: tyres on each kind of ground, wind, squeals, scraped metal, a car going by."""

import numpy as np

from workshop.sounds.synthesis import (
    RATE,
    at_loudness,
    band,
    bands,
    filtered,
    high_pass,
    length_of,
    low_pass,
    pulses,
    slow_wave,
    write,
)

LEVEL = -20  # dB
LONG, SHORT = length_of(5.0), length_of(3.0)


def write_road_sounds():
    random = np.random.default_rng(7)  # the same for all: their order matters
    for name, sound in (
        ("asphalt", asphalt),
        ("dirt", dirt),
        ("wind", wind),
        ("screech", squeal),
        ("scrape", scraped_metal),
        ("pass_by", passing_car),
    ):
        write(name, at_loudness(sound(random), LEVEL))


def asphalt(random):
    """Grain around 900 Hz, rumble of the body."""
    grain = filtered(random.standard_normal(LONG), band(850, 420), low_pass(2600), high_pass(200))
    rumble = filtered(random.standard_normal(LONG), high_pass(45), low_pass(170))
    return grain / grain.std() + 0.9 * rumble / rumble.std() * (0.8 + 0.4 * slow_wave(random, LONG, 0.4, 2))


def dirt(random):
    """Dirt and gravel: a rain of small stones."""
    starts = random.uniform(0, LONG, 2600)
    stones = np.zeros(LONG)
    for frequency in (900, 1700, 2900, 4300):
        chosen = random.random(len(starts)) < 0.3
        count = chosen.sum()
        strengths = random.exponential(1, count) * random.choice([-1, 1], count)

        def stone(t, frequency=frequency):
            return np.sin(2 * np.pi * frequency * t) * np.exp(-t / 0.0022)

        stones += pulses(LONG, starts[chosen], strengths, stone, 0.012) * (900 / frequency) ** 0.4
    rumble = filtered(random.standard_normal(LONG), high_pass(50), low_pass(260))
    grain = filtered(random.standard_normal(LONG), band(1500, 900), low_pass(4000))
    return (
        stones / stones.std()
        + 1.1 * rumble / rumble.std() * (0.5 + slow_wave(random, LONG, 1, 7))
        + 0.5 * grain / grain.std()
    )


def wind(random):
    """Wind on the body."""
    body = filtered(random.standard_normal(LONG), low_pass(420, 1.4), high_pass(90))
    whistle = filtered(random.standard_normal(LONG), band(1500, 500), low_pass(3500))
    gusts = 0.75 + 0.5 * slow_wave(random, LONG, 0.3, 1.6)
    return body / body.std() * gusts + 0.22 * whistle / whistle.std() * slow_wave(random, LONG, 0.3, 2)


def squeal(random):
    """Squealing rubber: two slightly detuned tyres, unstable pitch."""
    sound = np.zeros(SHORT)
    for pitch, gain in ((790, 1.0), (1010, 0.7)):
        tremble = filtered(random.standard_normal(SHORT), lambda f: f < 38)
        tremble /= tremble.std()
        frequency = pitch * (1 + 0.022 * tremble + 0.03 * (slow_wave(random, SHORT, 0.5, 3) - 0.5))
        frequency *= round(frequency.sum() / RATE) * RATE / frequency.sum()  # a whole number of waves
        phase = 2 * np.pi * np.cumsum(frequency) / RATE
        harmonics = 0.55 * np.sin(2 * phase + 0.6), 0.35 * np.sin(3 * phase + 1.1), 0.15 * np.sin(4 * phase)
        sound += gain * sum(harmonics, np.sin(phase)) * (0.55 + 0.45 * slow_wave(random, SHORT, 2, 14))
    rub = filtered(random.standard_normal(SHORT), band(1300, 700), low_pass(4000))
    return sound / sound.std() + 0.55 * rub / rub.std()


def scraped_metal(random):
    """Sheet metal scraping a guardrail or a wall."""
    noise = random.standard_normal(SHORT)
    jolts = 0.25 + slow_wave(random, SHORT, 18, 45, 9) ** 2 * 2
    return filtered(noise * jolts, bands((640, 90, 1.0), (1480, 130, 1.0), (2650, 200, 0.8), (4100, 350, 0.5)))


def passing_car(random):
    """Mostly tyres, a small distant engine."""
    tyres = filtered(random.standard_normal(SHORT), band(950, 480), low_pass(3000), high_pass(150))
    rumble = filtered(random.standard_normal(SHORT), high_pass(60), low_pass(200))
    ignitions = np.arange(round(SHORT / RATE * 2300 / 60 * 2))  # four cylinders at 2300 rev/min
    count = len(ignitions)
    engine = pulses(
        SHORT,
        ignitions * SHORT / count + random.standard_normal(count) * 8,
        1 + 0.12 * random.standard_normal(count),
        lambda t: (1 - np.exp(-t / 0.0005)) * np.exp(-t / 0.004),
        0.025,
    )
    engine = filtered(engine - engine.mean(), bands((150, 70, 1.0), (420, 160, 0.6)), low_pass(1400))
    return tyres / tyres.std() + 0.6 * rumble / rumble.std() + 0.75 * engine / engine.std()
