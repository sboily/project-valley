"""Engines: for each profile, a loop at several speeds, with the throttle open ("on") and released ("off").

Each cylinder sends a puff of exhaust in the firing order; it runs through its pipe, resonates in the line and in the
silencer. The game chains the loops and tunes them to the speed of the engine.
"""

import numpy as np

from workshop.sounds.engine_profiles import PROFILES
from workshop.sounds.synthesis import (
    RATE,
    at_loudness,
    band,
    bands,
    clock,
    filtered,
    high_pass,
    low_pass,
    pulses,
    rms,
    whole_waves,
    write,
)

SPEED_IN_HOT_GASES = 480.0  # of sound (m/s)
SHORTEST_LOOP = 2.2  # s
BANDS = ((30, 125), (125, 500), (500, 2000), (2000, 8000), (8000, 20000))  # Hz
BALANCE_RELEASED = np.array([-2, 0, 4, 6, 6])  # what the throttle, once released, takes away in each band (dB)


class EngineLoop:
    """One engine at one speed (rev/min), over a whole number of cycles."""

    def __init__(self, profile, speed, throttle_open, seed):
        self.profile = profile
        self.throttle_open = throttle_open
        self.random = np.random.default_rng(seed)
        self.cycle = 120 / speed  # two turns of the crankshaft (s)
        self.cycles = max(8, round(SHORTEST_LOOP / self.cycle))
        self.length = round(self.cycles * self.cycle * RATE)
        self.speed = speed
        self.idle = speed == profile.speeds[0]
        self.pace = speed / profile.speeds[-1]
        self.silencer = bands(*profile.formants, floor=0.25)
        self.ignitions, self.strengths = [], []  # of every cylinder, in samples; filled by the exhaust

    def _noise(self):
        return self.random.standard_normal(self.length)

    def compute(self):
        """The layers are added one by one, each set against the level of the exhaust."""
        sound, puffs = self._exhaust()
        sound += self._breath(puffs)
        sound += self._intake()
        sound += self._valves()
        if self.profile.knock:
            sound += self._knock()
        if self.profile.backfires and not self.throttle_open and self.pace > 0.28:
            sound += self._backfires()
        if self.profile.turbo:
            sound += self._turbo()
        if self.profile.gear_whine:
            sound += self._gears()
        at_idle, at_top = np.array(self.profile.balance_at_idle), np.array(self.profile.balance_at_top)
        balance = at_idle + (at_top - at_idle) * self.pace - (0 if self.throttle_open else BALANCE_RELEASED)
        return at_loudness(balanced(sound, balance), (-26 + 11 * self.pace**0.8) - (0 if self.throttle_open else 6.5))

    # ---------------------------------------------------------------- exhaust
    def _ignite(self, line, gains):
        """Draws the ignitions of the whole engine; returns the puffs that reach the given line."""
        starts, strengths = [], []
        for turn in range(self.cycles):
            for cylinder, gain in zip(self.profile.cylinders, gains, strict=True):
                jitter = (0.0022 if self.idle else 0.0009) * self.random.standard_normal()
                time = (turn + cylinder.ignition / 720 + jitter) * self.cycle
                spread = 0.12 if self.idle else 0.05 if self.throttle_open else 0.16
                strength = gain * (1 + spread * self.random.standard_normal())
                self.ignitions.append(time * RATE)
                self.strengths.append(abs(strength))
                if cylinder.line == line:
                    starts.append((time + cylinder.pipe / SPEED_IN_HOT_GASES) * RATE)
                    strengths.append(strength)
        return starts, strengths

    def _exhaust(self):
        """The sound at the end of the exhaust, and the pressure of the gases in the lines."""
        profile = self.profile
        gains = 1 + 0.10 * self.random.standard_normal(len(profile.cylinders))
        f = np.fft.rfftfreq(self.length, 1 / RATE)
        spectrum = np.zeros(len(f), complex)
        pressure = np.zeros(self.length)
        rise, fall = (0.00018, 0.0030) if self.throttle_open else (0.0006, 0.0036)
        fall /= np.sqrt(max(self.speed, 600) / 2500)
        push = 0.22 * self.cycle  # the piston drives out the rest of the gases
        push_gain = 0.30 if self.throttle_open else 0.5

        def puff(t):
            burst = (1 - np.exp(-t / rise)) * np.exp(-t / fall)
            return burst + push_gain * np.sin(np.pi * np.clip(t / push, 0, 1)) ** 2

        reach = max(0.012, fall * 5) if push < 0.012 else push + 0.004
        for line in sorted({cylinder.line for cylinder in profile.cylinders}):
            puffs = pulses(self.length, *self._ignite(line, gains), puff, reach)
            puffs -= puffs.mean()
            pressure += np.maximum(puffs, 0)
            length = profile.line_length * (1 + 0.13 * line)
            echo = np.exp(-2j * np.pi * f * 2 * length / SPEED_IN_HOT_GASES)
            reflection = 1 + profile.line_reflection * low_pass(900, 1)(f) * echo
            spectrum += np.fft.rfft(puffs) / reflection * (1 - 0.12 * line)
        cutoff = profile.cutoff_open if self.throttle_open else profile.cutoff_released
        silencer = self.silencer(f) * low_pass(cutoff * (0.55 + 0.45 * self.pace), 1.5)(f)
        spectrum *= silencer * (1j * f / 150) / (1 + 1j * f / 150)
        sound = np.fft.irfft(spectrum, self.length)
        sound /= rms(sound)
        if self.throttle_open:
            drive = profile.saturation * 0.55
            sound = np.tanh(sound * profile.saturation * 0.55) / drive
            sound /= rms(sound)
        return sound, pressure

    # ---------------------------------------------------------------- the other layers
    def _breath(self, pressure):
        """Hiss of the gases, chopped by the puffs."""
        envelope = pressure / (pressure.max() + 1e-9)
        hiss = filtered(self._noise() * (0.15 + envelope), band(1100, 900), low_pass(5200), high_pass(250))
        throttle = 1.0 if self.throttle_open else 0.5
        return hiss / rms(hiss) * self.profile.breath * throttle * (0.6 + 0.8 * self.pace)

    def _intake(self):
        """Resonance of the air box: mostly when the throttle is open."""
        opening = 0.16 * self.cycle
        starts = [i + 0.35 * self.cycle * RATE / 2 for i in self.ignitions]
        gulps = pulses(
            self.length, starts, self.strengths, lambda t: np.sin(np.pi * np.clip(t / opening, 0, 1)), opening
        )
        frequency = self.profile.intake_frequency
        gulps = filtered(gulps - gulps.mean(), bands((frequency, 90, 1.0), (frequency * 2.3, 200, 0.5)))
        throttle = 0.9 if self.throttle_open else 0.15
        return gulps / rms(gulps) * self.profile.intake_gain * throttle * (0.4 + 0.6 * self.pace)

    def _valves(self):
        """Valves and injection: small sharp clicks, two per ignition."""
        gap = RATE * self.cycle / len(self.profile.cylinders) * 0.25
        noise = self._noise()
        starts = [i + k * gap for i in self.ignitions for k in (0, 1)]
        clicks = noise * pulses(self.length, starts, [1] * len(starts), lambda t: np.exp(-t / 0.0012), 0.006)
        clicks = filtered(clicks, high_pass(2400), low_pass(7500))
        return clicks / rms(clicks) * (0.045 + 0.05 * self.pace)

    def _knock(self):
        """Knock of the diesel: the cylinder head rings at each combustion."""
        rings = 0
        for frequency, gain in ((1350, 1.0), (2150, 0.8), (3300, 0.5)):
            strengths = [s * abs(1 + 0.35 * self.random.standard_normal()) for s in self.strengths]

            def ring(t, frequency=frequency, gain=gain):
                return gain * np.sin(2 * np.pi * frequency * t) * np.exp(-t / 0.0016)

            rings = rings + pulses(self.length, self.ignitions, strengths, ring, 0.010)
        throttle = 1.0 if self.throttle_open else 0.55
        return rings / rms(rings) * self.profile.knock * throttle * (1.1 - 0.55 * self.pace)

    def _backfires(self):
        """A few bangs in the hot exhaust, throttle released."""
        starts = self.random.uniform(0, self.length, max(2, round(5 * self.length / RATE)))
        strengths = self.random.uniform(0.4, 1, len(starts))
        bangs = pulses(self.length, starts, strengths, lambda t: np.exp(-t / 0.004) * (1 - np.exp(-t / 0.0002)), 0.03)
        bangs = filtered(bangs * (1 + self._noise() * 0.8), self.silencer, low_pass(2600), high_pass(90))
        return bangs / (np.abs(bangs).max() + 1e-9) * 3.2 * self.profile.backfires

    def _turbo(self):
        t = clock(self.length)
        wobble = 1.5 * np.sin(2 * np.pi * whole_waves(3, self.length) * t)
        whistle = np.sin(2 * np.pi * whole_waves(3800 + 5200 * self.pace, self.length) * t + wobble)
        return self.profile.turbo * (1 if self.throttle_open else 0.4) * self.pace * whistle

    def _gears(self):
        """Straight-cut gears of 19 teeth, and their first harmonic."""
        t = clock(self.length)
        turns = self.speed / 60
        whine = np.sin(2 * np.pi * whole_waves(turns * 19, self.length) * t)
        whine = whine + 0.6 * np.sin(2 * np.pi * whole_waves(turns * 38, self.length) * t)
        return self.profile.gear_whine * whine


def balanced(samples, wanted):
    """Gently corrects low and high notes towards the wanted level of each band (dB).

    This makes the loops of one engine sound alike from one speed to the next.
    """
    f = np.fft.rfftfreq(len(samples), 1 / RATE)
    spectrum = np.fft.rfft(samples)
    centres = np.log([np.sqrt(low * high) for low, high in BANDS])
    gains = np.zeros(len(BANDS))

    def corrected():
        return spectrum * 10 ** (np.interp(np.log(np.maximum(f, 1)), centres, gains) / 20)

    for _ in range(5):
        power = np.abs(corrected()) ** 2
        levels = np.array([10 * np.log10(power[(f >= low) & (f < high)].sum() / power.sum()) for low, high in BANDS])
        gains = np.clip(gains + 0.8 * (np.array(wanted) - levels), -18, 18)
    return np.fft.irfft(corrected(), len(samples))


def write_engines():
    for name, profile in PROFILES.items():
        for rank, speed in enumerate(profile.speeds):
            for throttle_open in (True, False):
                loop = EngineLoop(profile, speed, throttle_open, seed=1000 + 10 * rank)
                write(f"{name}_{speed}_{'on' if throttle_open else 'off'}", loop.compute())
