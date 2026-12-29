"""Tools to compute sounds: filters, pulses, loudness, writing.

A loop is computed over its whole length with periodic filters, as if it had always been playing: its two ends join
without a click. A filter is described by its response: a function that gives the gain for each frequency (Hz).
"""

import wave

import numpy as np

from workshop import godot_import
from workshop.paths import ASSETS, GAME

FOLDER = ASSETS / "sounds"
SHIPPED = GAME / "sounds"  # kept with the code: these come with the game, not with the scenery
RATE = 44100  # samples per second
LOOPED, ONCE = 2, 1  # loop modes of the importer of Godot


def write(name, samples, looped=True, folder=FOLDER, thin=1):
    """Writes a mono sound (-1 to 1) and tells Godot whether it repeats. thin: one sample out of so many is enough for a
    dull sound."""
    if thin > 1:
        samples = filtered(samples, low_pass(RATE / thin * 0.42, 6))[::thin]
    file = folder / f"{name}.wav"
    with wave.open(str(file), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE // thin)
        output.writeframes((np.clip(samples, -1, 1) * 32767).round().astype("<i2").tobytes())
    godot_import.note(
        file,
        godot_import.SOUND,
        force__8_bit="false",
        force__mono="false",
        force__max_rate="false",
        edit__trim="false",
        edit__normalize="false",
        edit__loop_mode=LOOPED if looped else ONCE,
        edit__loop_begin=0,
        edit__loop_end=-1,
        compress__mode=0,
    )


# ---------------------------------------------------------------- time
def length_of(duration):
    """Number of samples in a duration (s)."""
    return int(duration * RATE)


def clock(length):
    """Time of each sample (s)."""
    return np.arange(length) / RATE


def whole_waves(frequency, length):
    """The closest frequency (Hz) that has a whole number of periods in the loop."""
    return round(frequency * length / RATE) * RATE / length


def slow_wave(random, length, lowest, highest, count=5):
    """Slow irregular wave, between 0 and 1, made of frequencies between lowest and highest (Hz)."""
    turn = np.arange(length) / length
    periods = random.integers(max(1, round(lowest * length / RATE)), max(2, round(highest * length / RATE)) + 1, count)
    return 0.5 + 0.5 * sum(np.sin(2 * np.pi * (n * turn + random.random())) for n in periods) / count


def pulses(length, starts, strengths, shape, duration):
    """Periodic sum of pulses. starts: in samples, not always whole; shape: function of the time since the start (s)."""
    total = np.zeros(length)
    reach = int(duration * RATE)
    for start, strength in zip(starts, strengths, strict=True):
        first = int(np.ceil(start))
        places = np.arange(first, first + reach)
        np.add.at(total, places % length, strength * shape((places - start) / RATE))
    return total


# ---------------------------------------------------------------- filters
def low_pass(cutoff, order=2):
    return lambda f: 1 / np.sqrt(1 + (f / cutoff) ** (2 * order))


def high_pass(cutoff, order=2):
    return lambda f: 1 / np.sqrt(1 + (cutoff / np.maximum(f, 0.1)) ** (2 * order))


def bands(*peaks, floor=0.0):
    """Resonances, each given by its frequency (Hz), its width (Hz) and its gain, above a gain common to all."""
    return lambda f: sum(gain * (1 / np.sqrt(1 + ((f - centre) / width) ** 2)) for centre, width, gain in peaks) + floor


def band(centre, width):
    return bands((centre, width, 1.0))


def filtered(samples, *responses):
    frequencies = np.fft.rfftfreq(len(samples), 1 / RATE)
    gain = responses[0](frequencies)
    for response in responses[1:]:
        gain = gain * response(frequencies)
    return np.fft.irfft(np.fft.rfft(samples) * gain, len(samples))


# ---------------------------------------------------------------- levels
def rms(samples):
    return np.sqrt(np.mean(samples**2))


def sensitivity_of_the_ear(f):
    """Weighting curve A."""
    f = np.maximum(f, 1.0) ** 2
    return 1.2589 * 12194**2 * f**2 / ((f + 20.6**2) * np.sqrt((f + 107.7**2) * (f + 737.9**2)) * (f + 12194**2))


def loudness(samples):
    """Perceived level (dB, curve A)."""
    return 20 * np.log10(rms(filtered(samples, sensitivity_of_the_ear)) + 1e-9)


def at_loudness(samples, level, crest=0.95):
    """Brings a sound to a perceived level (dB); the peaks that would go beyond the crest are rounded off."""
    samples = samples - samples.mean()
    samples = samples * 10 ** ((level - loudness(samples)) / 20)
    peak = np.abs(samples).max()
    return samples if peak <= crest else np.tanh(samples / peak * 1.2) / np.tanh(1.2) * crest


def at_peak(samples, peak):
    return samples / np.abs(samples).max() * peak


def fade_in(t, duration):
    return np.minimum(1, t / duration)


def fade_out(t, end, duration):
    return np.minimum(1, (end - t) / duration)
