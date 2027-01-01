"""Petrol station, starter, jerrycan, hearth and camera: running pump, clicking nozzle, engine being started, fuel being
poured, logs that burn, shutter of the camera."""

import numpy as np

from workshop.sounds.synthesis import (
    RATE,
    SHIPPED,
    at_loudness,
    at_peak,
    band,
    clock,
    fade_in,
    fade_out,
    filtered,
    high_pass,
    length_of,
    low_pass,
    pulses,
    slow_wave,
    whole_waves,
    write,
)


def write_service_sounds():
    random = np.random.default_rng(80)  # the same for all: their order matters
    write("pump", pump(random))
    write("clunk", nozzle(random), looped=False)
    write("starter", starter(random), looped=False)
    write("pour", pour(np.random.default_rng(81)), folder=SHIPPED)
    write("hearth", hearth(np.random.default_rng(82)), folder=SHIPPED)
    write("shutter", shutter(np.random.default_rng(83)), looped=False, folder=SHIPPED)


def pump(random):
    length = length_of(3.0)
    t = clock(length)
    motor = sum(
        gain * np.sin(2 * np.pi * whole_waves(frequency, length) * t + random.random() * 6)
        for frequency, gain in ((49, 0.8), (98, 1.0), (147, 0.35), (196, 0.45), (392, 0.16), (588, 0.1))
    ) * (1 + 0.12 * np.sin(2 * np.pi * whole_waves(11.7, length) * t))
    flow = filtered(random.standard_normal(length), band(1250, 700), low_pass(3600), high_pass(300))
    flow = flow * (0.8 + 0.4 * slow_wave(random, length, 2, 9))
    return at_loudness(motor / motor.std() + 0.5 * flow / flow.std(), -24)


def pour(random):
    """Air comes into the jerrycan by gulps while the fuel runs out."""
    length = length_of(2.6)
    gulps = 15
    starts = (np.arange(gulps) + random.uniform(-0.18, 0.18, gulps)) * length / gulps
    pitches = random.uniform(210, 300, gulps)
    sound = np.zeros(length)
    for start, pitch, strength in zip(starts, pitches, random.uniform(0.6, 1.0, gulps), strict=True):

        def gulp(t, pitch=pitch):
            rising = pitch * (t + 1.6 * t**2)
            return np.sin(2 * np.pi * rising) * np.exp(-t / 0.045) * np.minimum(t / 0.008, 1)

        sound += pulses(length, [start], [strength], gulp, 0.25)
    flow = filtered(random.standard_normal(length), band(900, 600), low_pass(4000), high_pass(250))
    flow = flow * (0.6 + 0.6 * slow_wave(random, length, 3, 9))
    return at_loudness(filtered(sound / sound.std(), low_pass(1500)) + 0.45 * flow / flow.std(), -23)


def hearth(random):
    """The breath of the flames, and the logs that crack: many small ones, a few loud ones, by bursts."""
    length = length_of(9.0)
    breath = filtered(random.standard_normal(length), band(160, 130), low_pass(900), high_pass(50))
    breath = breath / breath.std() * (0.6 + 0.5 * slow_wave(random, length, 0.4, 3))
    bursts = random.uniform(0, length, 16)
    near = (bursts[random.integers(0, len(bursts), 120)] + random.normal(0, 0.12 * RATE, 120)) % length
    starts = np.concatenate([near, random.uniform(0, length, 70)])
    strengths = random.pareto(1.7, len(starts)) + 0.15
    sound = np.zeros(length)
    for start, strength, pitch in zip(
        starts, np.minimum(strengths, 5), random.uniform(900, 4200, len(starts)), strict=True
    ):

        def crack(t, pitch=pitch):
            return np.exp(-t / 0.0035) * (np.sin(2 * np.pi * pitch * t) + 0.8 * np.sin(2 * np.pi * pitch * 1.73 * t))

        sound += pulses(length, [start], [strength], crack, 0.03)
    return at_loudness(breath + 0.9 * sound / sound.std(), -26)


def shutter(random):
    """The mirror goes up, the curtain opens and closes, the mirror comes down, then the motor winds the film."""
    duration = 0.95
    length = length_of(duration)
    t = clock(length)
    sound = np.zeros(length)
    for start, gain, frequency, fall in ((0, 1.0, 1250, 0.011), (0.055, 0.7, 2600, 0.006), (0.12, 0.9, 940, 0.014)):
        since = np.maximum(t - start, 0)
        click = np.sin(2 * np.pi * frequency * since) + 0.9 * random.standard_normal(length)
        sound += (t > start) * gain * np.exp(-since / fall) * click
    turning = np.clip((t - 0.2) / 0.03, 0, 1) * np.clip((0.82 - t) / 0.05, 0, 1)
    phase = 2 * np.pi * np.cumsum(178 + 46 * np.clip((t - 0.2) / 0.25, 0, 1)) / RATE
    gears = filtered(random.standard_normal(length), band(2400, 1300), low_pass(5200))
    motor = np.tanh(1.8 * np.sin(phase)) * 0.5 + 0.35 * np.sin(5.03 * phase) + 0.4 * gears / gears.std()
    sound += 0.16 * turning * motor
    return at_peak(filtered(sound, low_pass(7500), high_pass(140)), 0.8) * fade_out(t, duration, 0.05)


def nozzle(random):
    """Two clicks: the trigger, then the catch."""
    duration = 0.22
    length = length_of(duration)
    t = clock(length)
    sound = 0
    for start, gain, frequency, fall in (
        (0, 1.0, 1850, 0.006),
        (0, 0.7, 760, 0.014),
        (0.045, 0.8, 2300, 0.005),
        (0.045, 0.5, 980, 0.012),
    ):
        since = np.maximum(t - start, 0)
        sound = sound + (t > start) * gain * np.exp(-since / fall) * np.sin(2 * np.pi * frequency * since)
    sound = sound + 0.3 * random.standard_normal(length) * np.exp(-t / 0.004)
    return at_peak(sound, 0.8) * fade_out(t, duration, 0.02)


def starter(random):
    """Electric motor slowed down by each compression, then the engine catches."""
    duration, caught = 0.95, 0.70
    length = length_of(duration)
    t = clock(length)
    compression = 0.5 + 0.5 * np.sin(2 * np.pi * 10.5 * t - 1.2)
    phase = 2 * np.pi * np.cumsum(330 * (1 - 0.16 * compression) * (1 - np.exp(-t / 0.05))) / RATE
    motor = np.tanh(2 * np.sin(phase)) * 0.5 + 0.4 * np.sin(2.51 * phase) + 0.3 * np.sin(6.02 * phase)
    sound = motor * (0.55 + 0.45 * compression)
    brushes = filtered(random.standard_normal(length), band(900, 700), low_pass(3000))
    sound = sound + 0.5 * brushes / brushes.std() * compression
    sound *= fade_in(t, 0.012) * np.clip((0.78 - t) / 0.06, 0, 1)
    since = np.maximum(t - caught, 0)
    sound += (t > caught) * 1.6 * np.sin(2 * np.pi * 62 * since) * np.exp(-since / 0.07)
    return at_loudness(filtered(sound, low_pass(4200)), -16) * fade_out(t, duration, 0.05)
