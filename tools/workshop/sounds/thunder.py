"""Thunder, computed from the lightning itself.

The channel of a flash is kilometres long and crooked. Every piece of it cracks at the same moment, but the nearest one
is heard first and the furthest one several seconds later: that is the rumble. The air takes the treble away on the
way, and the mountains send the sound back.
"""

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

SOUND = 340.0  # speed (m/s)
STEP = 7.0  # length of the pieces of the channel (m)
CRACK = 0.011  # duration of the shock wave of one piece (s)
CLAPS = {  # name: distance (m), duration (s), highest frequency that gets this far (Hz), share of the echo, seed
    "thunder_near_1": (260, 6.5, 5200, 0.16, 3),
    "thunder_near_2": (420, 7.0, 3600, 0.24, 8),
    "thunder_far_1": (2600, 8.5, 620, 0.7, 5),
    "thunder_far_2": (3400, 9.0, 430, 0.8, 12),
    "thunder_far_3": (5200, 9.5, 260, 0.9, 21),
}


def write_thunder():
    for name, (distance, duration, treble, echo, seed) in CLAPS.items():
        write(
            name,
            clap(np.random.default_rng(seed), distance, duration, treble, echo),
            looped=False,
            folder=SHIPPED,
            thin=2,
        )


def channel(random, start, heading, length):
    """Points of a crooked line that keeps roughly to its heading."""
    count = int(length / STEP)
    slow = np.cumsum(random.normal(0, 0.10, (count, 3)), axis=0)  # the large bends
    slow -= np.linspace(0, 1, count)[:, None] * slow[-1] * 0.6
    ways = np.array(heading) + slow + random.normal(0, 0.45, (count, 3))
    ways /= np.linalg.norm(ways, axis=1)[:, None]
    return np.array(start) + np.cumsum(ways * STEP, axis=0)


def lightning(random):
    """The main channel, from the ground to the cloud, what runs inside the cloud, and a few branches."""
    trunk = channel(random, (0, 0, 0), (0, 0, 1), 2400)
    lines = [(trunk, 1.0)]
    for _ in range(2):
        angle = random.uniform(0, 2 * np.pi)
        lines.append((channel(random, trunk[-1], (np.cos(angle), np.sin(angle), 0.1), random.uniform(1200, 3000)), 0.7))
    for start in random.integers(len(trunk) // 5, len(trunk) * 4 // 5, 5):
        angle = random.uniform(0, 2 * np.pi)
        branch = channel(random, trunk[start], (np.cos(angle), np.sin(angle), -0.9), random.uniform(200, 700))
        lines.append((branch, 0.45))
    return lines


def clap(random, distance, duration, treble, echo):
    length = length_of(duration)
    t = clock(length)
    arrivals = np.zeros(length)
    first = None
    listener = np.array([distance, 0, 0])
    for points, strength in lightning(random):
        middles = (points[1:] + points[:-1]) / 2
        ways = (points[1:] - points[:-1]) / STEP
        towards = listener - middles
        far = np.linalg.norm(towards, axis=1)
        side = np.sqrt(1 - np.clip(np.sum(ways * towards, axis=1) / far, -1, 1) ** 2)  # a piece cracks sideways
        first = far.min() if first is None else first
        places = ((far - first) / SOUND + 0.02) / (t[1] - t[0])
        kept = (places > 0) & (places < length - 1)
        force = strength * side**3 / far * random.lognormal(0, 0.5, len(far))
        np.add.at(arrivals, places[kept].astype(int), force[kept])
    # the shock wave of a piece: a sudden rise, a straight fall, a sudden return
    n = int(CRACK / (t[1] - t[0]))
    wave = np.linspace(1, -1, n)
    direct = np.convolve(arrivals, wave)[:length]
    heard = direct / np.abs(direct).max() + echo * mountains(random, direct, t)
    heard = filtered(np.pad(heard, (0, length)), low_pass(treble, 1), high_pass(24))[:length]
    heard = np.tanh(
        heard / np.abs(heard).max() * (6.0 if distance < 1000 else 1.5)
    )  # the quiet rumble that follows the crack stays within hearing
    return at_peak(heard * fade_in(t, 0.004) * fade_out(t, duration, duration * 0.5) ** 1.5, 0.95)


def mountains(random, direct, t):
    """The slopes of the valley, which answer for several seconds."""
    length = len(direct)
    answers = random.standard_normal(length) * np.exp(-t / 1.5) * np.minimum(1, t / 0.25)
    for delay in random.uniform(0.6, 3.5, 6):  # a few large walls
        around = np.exp(-(((t - delay) / 0.05) ** 2))
        answers += random.standard_normal(length) * around * 4 * np.exp(-delay / 2.0)
    spectrum = np.fft.rfft(direct, 2 * length) * np.fft.rfft(answers, 2 * length)
    echo = np.fft.irfft(spectrum, 2 * length)[:length]
    echo = filtered(np.pad(echo, (0, length)), low_pass(900, 1))[:length]
    return echo / np.abs(echo).max()
