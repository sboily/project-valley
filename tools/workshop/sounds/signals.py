"""Sounds that warn: horns, relay of the turn signals, beeps of the races, chime of the fuel reserve."""

from dataclasses import dataclass

import numpy as np

from workshop.sounds.synthesis import (
    at_loudness,
    at_peak,
    band,
    bands,
    clock,
    fade_in,
    fade_out,
    filtered,
    high_pass,
    length_of,
    low_pass,
    write,
)


def write_signals():
    for name, horn in HORNS.items():
        write(name, blow(horn))
    for bounce, (name, modes) in enumerate(RELAY.items()):
        write(name, relay(modes, bounce), looped=False)
    write("beep", beep(660, 0.28), looped=False)  # one per red light
    write("start_beep", beep(1320, 0.85), looped=False)  # at green
    write("finish", finish(), looped=False)
    write("chime", reserve_chime(), looped=False)


# ---------------------------------------------------------------- horns
@dataclass(frozen=True)
class Horn:
    """A steel membrane beating against its core, at the bottom of a flared pipe."""

    notes: tuple  # Hz
    formants: tuple  # Hz, width (Hz), gain
    cutoff: float  # Hz
    hardness: float  # of the beat


HORNS = {
    "horn_car": Horn((404, 503), ((1150, 500, 0.8), (2500, 700, 1.0), (3700, 900, 0.5)), 7000, 5.0),
    "horn_sport": Horn((440, 554), ((900, 350, 0.8), (1900, 600, 1.0), (3200, 900, 0.7)), 8000, 4.0),
    "horn_truck": Horn((156, 208, 262), ((320, 160, 1.0), (760, 300, 0.9), (1500, 600, 0.5)), 3800, 6.0),
}


def blow(horn):
    """A loop of one second."""
    random = np.random.default_rng(sum(horn.notes))
    length = length_of(1.0)
    t = clock(length)
    sound = np.zeros(length)
    for rank, note in enumerate(horn.notes):
        beat = 1 + 0.025 * np.sin(2 * np.pi * (5 + rank) * t + random.random() * 6)
        wave = np.sin(2 * np.pi * note * t + 0.06 * np.sin(2 * np.pi * (3 + 2 * rank) * t))
        membrane = np.tanh(horn.hardness * (wave - 0.35)) + 0.25 * np.maximum(wave, 0) ** 8
        sound += beat * membrane * (1 - 0.12 * rank)
    air = filtered(random.standard_normal(length), band(2600, 1500), low_pass(6000))
    pipe = bands(*horn.formants, floor=0.35)
    sound = filtered(sound - sound.mean(), pipe, low_pass(horn.cutoff), high_pass(110))
    return at_loudness(sound / sound.std() + 0.02 * air / air.std(), -13)


# ---------------------------------------------------------------- turn signals
# how the plastic box rings when the blade sticks, then when it drops back: Hz, duration (s), gain
RELAY = {
    "tick": ((2350, 0.0050, 1.0), (3900, 0.0030, 0.8), (6100, 0.0018, 0.5), (520, 0.0120, 0.55)),
    "tock": ((1650, 0.0060, 1.0), (2900, 0.0035, 0.7), (4700, 0.0020, 0.35), (390, 0.0150, 0.70)),
}


def relay(modes, rank):
    random = np.random.default_rng(80 + rank)
    duration = 0.09
    length = length_of(duration)
    t = clock(length)
    sound = np.zeros(length)
    for start, gain in ((0, 1.0), (0.0042 + 0.002 * rank, 0.35)):  # the blade bounces once
        since = np.maximum(t - start, 0)
        box = sum(a * np.sin(2 * np.pi * frequency * since) * np.exp(-since / fall) for frequency, fall, a in modes)
        click = 0.5 * random.standard_normal(length) * np.exp(-since / 0.0012)
        sound += (t >= start) * gain * (box + click)
    return at_peak(sound, 0.7) * fade_out(t, duration, 0.02)


# ---------------------------------------------------------------- races, reserve
def beep(frequency, duration):
    t = clock(length_of(duration))
    sound = (
        np.sin(2 * np.pi * frequency * t)
        + 0.3 * np.sin(4 * np.pi * frequency * t)
        + 0.12 * np.sin(6 * np.pi * frequency * t)
    )
    return at_peak(sound, 0.5) * fade_in(t, 0.004) * np.clip((duration - t) / 0.06, 0, 1)


def finish():
    """Three notes of a trumpet, the last one held as a chord."""
    duration = 1.7
    t = clock(length_of(duration))
    sound = (
        trumpet(t, 0, 523.25, 0.16)
        + trumpet(t, 0.16, 659.25, 0.16)
        + trumpet(t, 0.32, 783.99, 0.5)
        + 0.7 * trumpet(t, 0.32, 1046.5, 0.5)
        + 0.5 * trumpet(t, 0.32, 659.25, 0.5)
    )
    return at_peak(sound, 0.6) * fade_out(t, duration, 0.1)


def trumpet(t, start, note, fall):
    since = np.maximum(t - start, 0)
    harmonics = sum(np.sin(2 * np.pi * note * k * since) / k**1.7 for k in (1, 2, 3, 4, 5))
    return (t > start) * fade_in(since, 0.006) * np.exp(-since / fall) * harmonics


def reserve_chime():
    """Two bells: the fuel is running low."""
    duration = 1.1
    t = clock(length_of(duration))
    sound = 0
    for start, note in ((0, 1046), (0.24, 784)):
        since = np.maximum(t - start, 0)
        bell = np.sin(2 * np.pi * note * since) + 0.25 * np.sin(4 * np.pi * note * since)
        sound = sound + (t > start) * np.exp(-since / 0.22) * bell
    return at_peak(sound, 0.6) * fade_in(t, 0.003) * fade_out(t, duration, 0.05)
