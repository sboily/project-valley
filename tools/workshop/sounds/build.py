"""Step "sounds": the sounds of the game, computed without any recording.

Writes assets/sounds/*.wav, 44.1 kHz mono. Those of the weather, of the radio, of the waterfalls and of the microlight,
added after the scenery was first offered for download, go to godot/sounds, beside the one recording of the game
(rain.ogg, see CREDITS.md).

    uv run workshop sounds [engines] [road] [impacts] [service] [signals] [rain] [thunder] [wipers] [radio]
        [water] [microlight]
"""

import sys

from workshop.sounds.engines import write_engines
from workshop.sounds.impacts import write_impacts
from workshop.sounds.microlight import write_microlight
from workshop.sounds.radio import write_radio_sounds
from workshop.sounds.rain import write_rain
from workshop.sounds.road import write_road_sounds
from workshop.sounds.service import write_service_sounds
from workshop.sounds.signals import write_signals
from workshop.sounds.synthesis import FOLDER
from workshop.sounds.thunder import write_thunder
from workshop.sounds.water import write_water
from workshop.sounds.wipers import write_wipers

FAMILIES = {
    "engines": write_engines,
    "road": write_road_sounds,
    "impacts": write_impacts,
    "service": write_service_sounds,
    "signals": write_signals,
    "rain": write_rain,
    "thunder": write_thunder,
    "wipers": write_wipers,
    "radio": write_radio_sounds,
    "water": write_water,
    "microlight": write_microlight,
}


def main():
    FOLDER.mkdir(parents=True, exist_ok=True)
    for family in sys.argv[1:] or FAMILIES:
        FAMILIES[family]()
    files = list(FOLDER.glob("*.wav"))
    print(len(files), "sounds,", sum(f.stat().st_size for f in files) // 2**10, "kB")
