# Project Valley

**Drive 116 km of real Alpine road, from Grenoble to Briançon, at full scale.**

[Version française](LISEZ-MOI.md)

![The road in summer](docs/images/summer.jpg)

A free driving game made with [Godot 4.8](https://godotengine.org). The road, the mountains, the villages and the trees come from the open data
of IGN and OpenStreetMap: laser-measured relief, aerial photos, real bridges, tunnels, signs and junctions. You cross Vizille, Le
Bourg-d'Oisans, the Chambon dam, La Grave below the glaciers of La Meije, the Col du Lautaret and the Serre Chevalier valley, up to the old
town of Briançon inside the ramparts of Vauban.

| | |
| --- | --- |
| ![Inside view](docs/images/inside.jpg) | ![Winter](docs/images/winter.jpg) |
| ![In front of the ramparts of Briançon](docs/images/ramparts.jpg) | ![A street of the old town of Briançon](docs/images/old_town.jpg) |
| ![Thunderstorm in the plain of Le Bourg-d'Oisans](docs/images/storm.jpg) | ![Rain on the windscreen, at night in Le Monêtier-les-Bains](docs/images/rain.jpg) |
| ![Autumn](docs/images/autumn.jpg) | ![Split screen](docs/images/two_players.jpg) |

- Six cars, from a 4.8 tonne truck to a V12, each with its own dashboard, working gauges and mirrors, in the colour you like and with your own number plate
- Any hour of the day or night, summer, autumn and winter, rain, thunderstorms, snow and fog, drops on the windscreen, a road that gets slippery, seas of clouds below; or the time and weather there really are up there
- Collisions that dent the car, break its headlights and tire its engine, and a breakdown lorry that takes it to one of eleven garages
- A journey from Grenoble to a chalet above Villeneuve, in seven stages: stop where you like, quit, and take it up again later. Family pictures on the way, kept in a notebook
- A logbook of your trips: distances, speeds, fuel, climbs, impacts and best times, kept on your computer
- Fifteen models of cars, vans, lorries and buses on the road, filling stations, races against one to seven opponents, elimination races with 24 cars, races against the clock, assisted driving for children
- People in the streets of the towns and villages, more or fewer according to the hour and the weather, who cross at the zebra crossings and keep clear of your car
- The valley of Serre Chevalier as one knows it: its roundabouts with their sculptures and flowers, its bus shelters, and its buses at their real hours
- The fifty ski lifts of Serre Chevalier at work, and in winter its 240 km of ski runs with their skiers; waterfalls that freeze
- Two side roads to add or not: the climb of the Col du Galibier, 8.9 km of hairpins up to 2642 m, and that of the Col du Granon, 11.7 km at 9 % up to 2413 m
- A car radio: four stations of free music, jazz, blues, rock and techno, and your own music
- One player, or two on a split screen
- Keyboard, gamepad, or Logitech G923 wheel with force feedback (Mac)
- English and French

## Playing

### On a Mac

1. Download **[Project Valley for Mac](https://github.com/sboily/project-valley/releases/latest)** (`.dmg`, 30 MB). It needs a Mac with an
   Apple processor (M1 or later). It has only been tried on an M5 Max so far: tell us how it runs on yours.
2. Open it, drag the game into Applications, and start it.
3. Choose a journey: Serre Chevalier (3.1 GB to download), Leaving Grenoble (2.0 GB) or the whole route (6.5 GB, 8.6 GB on the disk). Pick your car while
   the scenery comes: you can drive as soon as the first stretch is there, and the rest follows while you play. The radio (0.2 GB) and two side roads are optional.
   The climbs of the Col du Galibier (230 MB) and of the Col du Granon (275 MB) are side roads that you can add or not.

### On Windows

*Comes with the next release, after 0.14.0: it is not on the download page yet.*

1. Download **[Project Valley for Windows](https://github.com/sboily/project-valley/releases/latest)** (`-windows.zip`, 50 MB). It needs a 64-bit
   Windows 10 or 11 and a graphics card that runs Vulkan or Direct3D 12, with its latest driver.
2. Right-click on it, *Extract all*, and start `Project Valley.exe`. Nothing else to install.
3. The program is not signed: Windows may show a blue window, "Windows protected your PC", the first time. *More info*, then *Run anyway*. Only
   do so for a file that comes from this page.

The journeys and their sizes are the same as on a Mac. The scenery, the settings and the pictures go into `%APPDATA%\Project Valley`: to remove the game, delete
that folder and the program. This version is young, and it has not been tried on every graphics card: tell us how it runs on yours.

### On Linux, or from the code

There is no program to install for Linux yet, and nobody has tried it: reports are welcome. Install
[Godot 4.8](https://godotengine.org/download), standard version. You need a graphics card that runs its Forward+ renderer (Vulkan, Metal or
Direct3D 12). Then:

```sh
git clone https://github.com/sboily/project-valley.git
cd project-valley
./play.sh
```

The game downloads its scenery in the same way. On Windows, open `godot/project.godot` in Godot and press F5.

### Controls

| Main controls | Keyboard | Gamepad |
| --- | --- | --- |
| Drive | arrow keys or W A S D | triggers and left stick |
| Handbrake | Space | A / cross |
| Change view | C | Y / triangle |
| Back on the road | R | D-pad down |
| Map | M | Select |
| Menu | Esc | Start |

Everything else, wheel, races, two players, weather, seasons, is in the [player's guide](docs/guide.md).

## Building the scenery

```sh
tools/build.sh
```

It needs [uv](https://docs.astral.sh/uv/), Blender 5, Godot 4.8 and about 25 GB of free space, and downloads several gigabytes from public
servers. [docs/technical.md](docs/technical.md) describes the steps, the packs and how the game works.

## Taking part

[CONTRIBUTING.md](CONTRIBUTING.md) says how to report a problem or propose a change, [docs/tests.md](docs/tests.md) how to check it, and
[CHANGELOG.md](CHANGELOG.md) what has changed. Please read the [code of conduct](CODE_OF_CONDUCT.md); security problems go through
[SECURITY.md](SECURITY.md).

## Licence and credits

The code is under the [MIT licence](LICENSE). The scenery keeps the licences of its sources, listed in [CREDITS.md](CREDITS.md): © OpenStreetMap
contributors (ODbL), © IGN (Licence Ouverte 2.0), cars by Eric Chadwick / DGG (CC BY 4.0) and the artists of Stunt Rally 3 (CC BY, CC BY-SA
3.0, CC0), sky by NASA, ESA/Gaia and Yale, materials by Poly Haven (CC0).
