"""What an old car radio lets through between two stations, and deep in a tunnel: hiss and crackles."""

import numpy as np

from workshop.sounds.synthesis import (
    RATE,
    SHIPPED,
    at_loudness,
    bands,
    clock,
    fade_in,
    fade_out,
    filtered,
    high_pass,
    length_of,
    low_pass,
    pulses,
    slow_wave,
    write,
)

HISS = 4.0  # length of the loop (s)
TUNING = 0.42  # length of a change of station (s)
LEVEL = -24  # dB


def _hiss(random, length):
    noise = filtered(random.standard_normal(length), bands((1800, 1500, 1.0), (4500, 2500, 0.5)), high_pass(300))
    return filtered(noise / noise.std(), low_pass(7500, 3))


def _crackles(random, length, per_second):
    starts = random.random(int(per_second * length / RATE)) * length
    strengths = random.exponential(1.0, len(starts)) * random.choice((-1, 1), len(starts))
    return pulses(length, starts, strengths, lambda t: np.exp(-t / 0.0006) * np.sin(2 * np.pi * 1900 * t), 0.006)


def write_radio_sounds():
    random = np.random.default_rng(2058)
    length = length_of(HISS)
    swell = 0.45 + 0.55 * slow_wave(random, length, 0.5, 5)  # the signal comes and goes
    static = _hiss(random, length) * swell + 2.6 * _crackles(random, length, 28)
    write("radio_static", at_loudness(static, LEVEL), folder=SHIPPED)

    # Turning the button: hiss, and the whistle of a station passed on the way.
    length = length_of(TUNING)
    t = clock(length)
    pitch = 2300 * np.exp(-t / 0.10) + 340
    whistle = np.sin(2 * np.pi * np.cumsum(pitch) / RATE) * np.exp(-(((t - 0.12) / 0.07) ** 2))
    sweep = (_hiss(random, length) + 0.55 * whistle) * fade_in(t, 0.02) * fade_out(t, TUNING, 0.22) ** 1.5
    write("radio_tuning", at_loudness(sweep, LEVEL), looped=False, folder=SHIPPED)
