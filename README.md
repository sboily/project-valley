# Project Valley

**Drive 103 km of real Alpine road, from Grenoble to Le Monêtier-les-Bains, at full scale.**

[Version française](LISEZ-MOI.md)

![The road in summer](docs/images/summer.jpg)

A free driving game made with [Godot 4.8](https://godotengine.org). The road, the mountains, the villages and the trees come from the open data
of IGN and OpenStreetMap: laser-measured relief, aerial photos, real bridges, tunnels, signs and junctions. You cross Vizille, Le
Bourg-d'Oisans, the Chambon dam, La Grave below the glaciers of La Meije, and the Col du Lautaret.

| | |
| --- | --- |
| ![Inside view](docs/images/inside.jpg) | ![Winter](docs/images/winter.jpg) |
| ![Autumn](docs/images/autumn.jpg) | ![Split screen](docs/images/two_players.jpg) |

- Six cars, from a 4.8 tonne truck to a V12, each with its own dashboard, working gauges and mirrors
- Any hour of the day or night, summer, autumn and winter, snow that makes the road slippery
- Traffic, filling stations, races against one to seven opponents, assisted driving for children
- One player, or two on a split screen
- Keyboard, gamepad, or Logitech G923 wheel with force feedback (Mac)
- English and French

The next stretch planned is the Serre Chevalier valley, down to Briançon.

## Playing

> **State of the project.** This repository holds the code. The scenery packs are not published yet: until they are, the game can only
> be played after building the scenery with the tools below.

1. Install [Godot 4.8](https://godotengine.org/download), standard version. You need a graphics card that runs its Forward+ renderer
   (Vulkan, Metal or Direct3D 12).
2. Clone this repository and start the game:

   ```sh
   git clone https://github.com/sboily/project-valley.git
   cd project-valley
   ./play.sh          # on a Mac, double-clicking play.command does the same
   ```

3. Without scenery in the project, the game opens the page that downloads it, stretch by stretch: one stretch is enough to drive.

Developed on a Mac (Apple M5 Max). Linux and Windows have not been tried yet: reports are welcome.

| Main controls | Keyboard | Gamepad |
| --- | --- | --- |
| Drive | arrow keys or W A S D | triggers and left stick |
| Handbrake | Space | A / cross |
| Change view | C | Y / triangle |
| Back on the road | R | D-pad down |
| Map | M | Select |
| Menu | Esc | Start |

Everything else, wheel, races, two players, seasons, is in the [player's guide](docs/guide.md).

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
