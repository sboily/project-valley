"""Command line of the workshop: one command per step, in the order in which they follow one another.

    uv run workshop STEP [options of the step]

The steps "export", "renders", "cockpits" and the first half of "people" run inside Blender: see tools/build.sh.
"""

import importlib
import sys

STEPS = {
    "assets": ("workshop.download.assets", "free models, photos of materials, stars and Moon"),
    "download": ("workshop.download.region", "relief, aerial photos, roads and buildings"),
    "geometry": ("workshop.geometry.build", "road, relief, tunnels, bridges, buildings, plants"),
    "textures": ("workshop.textures.build", "images of the materials"),
    "garage": ("workshop.cars.garage", "cars of the players"),
    "number-plates": ("workshop.cars.number_plates", "characters of the number plates (part of the program)"),
    "sounds": ("workshop.sounds.build", "engines, tyres, wind, horns, thunder, hiss of the radio"),
    "radio": ("workshop.radio.build", "music of the car radio"),
    "sky": ("workshop.sky.build", "atmosphere, clouds, stars, Moon, shadows of the mountains"),
    "street-lamps": ("workshop.road.street_lamps", "places of the lamps"),
    "walkways": ("workshop.walkways.build", "where people walk in the towns and villages"),
    "people": ("workshop.people.build", "passers-by and their motions"),
    "child": ("workshop.people.child", "the girl of the family, in the photos of the journey (part of the program)"),
    "host": ("workshop.people.host", "who hands over the keys of the chalet (part of the program)"),
    "rescuer": ("workshop.people.rescuer", "who brings a jerrycan with the breakdown lorry (part of the program)"),
    "ski-lifts": ("workshop.ski_lifts.build", "pylons, cables and stations of the ski lifts"),
    "ski-runs": ("workshop.ski_runs.build", "ski runs, routes of the skiers and snow guns"),
    "seasons": ("workshop.vegetation.seasons", "where leaves fall and where snow cannot reach"),
    "snowbanks": ("workshop.road.snowbanks", "snow pushed to the side of the road, marker poles"),
    "driving-lines": ("workshop.road.driving_lines", "lines followed by the automatic drivers"),
    "gardens": ("workshop.gardens.build", "ornamental trees and flowers of the valley of Serre Chevalier"),
    "buses": ("workshop.buses.build", "bus stops, timetables and buses of the valley of Serre Chevalier"),
    "packs": ("workshop.packs.build", "the scenery cut into files to download"),
}


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in STEPS:
        print(__doc__)
        for name, (_, what) in STEPS.items():
            print(f"    {name:14} {what}")
        sys.exit(2)
    step = sys.argv.pop(1)
    importlib.import_module(STEPS[step][0]).main()
