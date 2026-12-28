"""Step "sounds": all the sounds of the game, entirely computed, without a single recording.

Writes assets/sounds/*.wav, 44.1 kHz mono.

    uv run workshop sounds [engines] [road] [impacts] [service] [signals]
"""

import sys

from workshop.sounds.engines import write_engines
from workshop.sounds.impacts import write_impacts
from workshop.sounds.road import write_road_sounds
from workshop.sounds.service import write_service_sounds
from workshop.sounds.signals import write_signals
from workshop.sounds.synthesis import FOLDER

FAMILIES = {
    "engines": write_engines,
    "road": write_road_sounds,
    "impacts": write_impacts,
    "service": write_service_sounds,
    "signals": write_signals,
}


def main():
    FOLDER.mkdir(parents=True, exist_ok=True)
    for family in sys.argv[1:] or FAMILIES:
        FAMILIES[family]()
    files = list(FOLDER.glob("*.wav"))
    print(len(files), "sounds,", sum(f.stat().st_size for f in files) // 2**10, "kB")
