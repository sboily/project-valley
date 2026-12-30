"""Impacts, from crumpled sheet metal to the crash, glass that breaks, and the clunk of the gear lever."""

import numpy as np

from workshop.sounds.synthesis import (
    SHIPPED,
    at_peak,
    clock,
    fade_in,
    fade_out,
    filtered,
    high_pass,
    length_of,
    low_pass,
    write,
)

# duration (s), pitch of the thump (Hz), share of broken glass
CRASHES = ((0.5, 95, 0), (0.9, 70, 0.25), (1.6, 52, 0.8))


def write_impacts():
    for rank, (duration, pitch, glass) in enumerate(CRASHES):
        write(f"impact_{rank + 1}", crash(rank, duration, pitch, glass), looped=False)
    write("gear_shift", gear_shift(), looped=False)
    write("glass_break", glass_break(), looped=False, folder=SHIPPED)


def crash(rank, duration, pitch, glass):
    """rank: 0 for the lightest; everything rings longer as it grows."""
    random = np.random.default_rng(40 + rank)
    length = length_of(duration)
    t = clock(length)
    sound = 0.8 * np.sin(2 * np.pi * pitch * t * (1 - 0.25 * t / duration)) * np.exp(-t / (0.05 + 0.035 * rank))
    burst = random.standard_normal(length) * np.exp(-t / (0.018 + 0.02 * rank))
    sound += 1.1 * filtered(burst, low_pass(1500, 1), high_pass(110)) * 2
    for frequency in random.uniform(180, 3800, 26):  # the body rings
        gain = 0.42 * random.random() * (400 / (frequency + 200)) ** 0.3
        wave = np.sin(2 * np.pi * frequency * t + 6 * random.random())
        sound += gain * wave * np.exp(-t / random.uniform(0.02, 0.10 + 0.05 * rank))
    for start in random.uniform(0.02, duration * 0.6, 5 + 9 * rank):  # sheet metal falling back
        since = np.maximum(t - start, 0)
        gain = (t > start) * 0.35 * random.random() * np.exp(-since / 0.012)
        clang = np.sin(2 * np.pi * random.uniform(300, 1600) * since) + 0.5 * random.standard_normal(length)
        sound += gain * clang * (1 - start / duration)
    for start in random.uniform(0.03, duration * 0.8, int(70 * glass)):
        since = np.maximum(t - start, 0)
        gain = (t > start) * 0.16 * random.random() * np.exp(-since / random.uniform(0.008, 0.03))
        sound += gain * np.sin(2 * np.pi * random.uniform(3500, 8500) * since)
    sound *= fade_in(t, 0.0008) * fade_out(t, duration, 0.05)
    return at_peak(sound, 0.95)


def glass_break():
    """A headlight or a windscreen: a sharp crack, then splinters that tinkle on the road, fewer and fewer."""
    random = np.random.default_rng(71)
    duration = 1.3
    length = length_of(duration)
    t = clock(length)
    crack = filtered(random.standard_normal(length), high_pass(1800), low_pass(9000)) * np.exp(-t / 0.014)
    sound = 2.4 * crack + 0.5 * np.sin(2 * np.pi * 820 * t) * np.exp(-t / 0.012)
    for start in 0.01 + 0.85 * random.random(95) ** 1.9:
        since = np.maximum(t - start, 0)
        gain = (
            (t > start)
            * random.uniform(0.05, 0.34)
            * (1 - start / duration)
            * np.exp(-since / random.uniform(0.01, 0.05))
        )
        pitch = random.uniform(2600, 7800)
        sound += gain * (np.sin(2 * np.pi * pitch * since) + 0.4 * np.sin(2 * np.pi * pitch * 1.63 * since))
    return at_peak(sound * fade_in(t, 0.0005) * fade_out(t, duration, 0.2), 0.8)


def gear_shift():
    random = np.random.default_rng(60)
    duration = 0.16
    length = length_of(duration)
    t = clock(length)
    sound = (
        np.sin(2 * np.pi * 105 * t) * np.exp(-t / 0.022)
        + 0.35 * np.sin(2 * np.pi * 640 * t) * np.exp(-t / 0.008)
        + 0.25 * random.standard_normal(length) * np.exp(-t / 0.005)
    )
    return at_peak(sound, 0.7) * fade_out(t, duration, 0.02)
