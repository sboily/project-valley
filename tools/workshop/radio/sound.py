"""A piece of music made ready for the radio: silence cut at both ends, the same loudness for all, Ogg Vorbis."""

import numpy as np
import pyloudnorm
import soundfile
from scipy.ndimage import maximum_filter1d, uniform_filter1d

LOUDNESS = -14.0  # LUFS, for every piece: nobody should reach for the volume when changing station
CEILING = 0.89  # highest peak, -1 dB
SILENCE = 0.003  # below this level, the ends are cut
MARGIN = 0.15  # s kept around the music
COMPRESSION = 0.6  # of Vorbis, from 0 (largest file) to 1: about 128 kbit/s
LOOK_AHEAD = 0.005  # s, of the limiter
BLOCK = 1 << 16  # the encoder does not like to be given a whole piece at once


def _trimmed(sound, rate):
    loud = np.flatnonzero(np.abs(sound).max(axis=1) > SILENCE)
    margin = int(MARGIN * rate)
    return sound[max(loud[0] - margin, 0) : loud[-1] + margin]


def _limited(sound, rate):
    """Lowers the sound for an instant where it would go over the ceiling."""
    peaks = np.abs(sound).max(axis=1)
    if peaks.max() <= CEILING:
        return sound
    span = 2 * int(LOOK_AHEAD * rate) + 1
    gain = CEILING / np.maximum(maximum_filter1d(peaks, span), CEILING)
    return sound * uniform_filter1d(gain, span)[:, None]


def prepare(source, target):
    """Writes the piece, unless it is already there; returns its length (s)."""
    if not target.exists() or target.stat().st_mtime < source.stat().st_mtime:
        sound, rate = soundfile.read(source, always_2d=True)
        sound = _trimmed(np.repeat(sound, 2, axis=1) if sound.shape[1] == 1 else sound, rate)
        gain = 10 ** ((LOUDNESS - pyloudnorm.Meter(rate).integrated_loudness(sound)) / 20)
        sound = _limited(sound * gain, rate)
        part = target.with_suffix(".part")
        with soundfile.SoundFile(
            part, "w", rate, 2, format="OGG", subtype="VORBIS", compression_level=COMPRESSION
        ) as out:
            for start in range(0, len(sound), BLOCK):
                out.write(sound[start : start + BLOCK])
        part.replace(target)
    return round(soundfile.info(target).duration, 2)
