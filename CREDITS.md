# Credits and licences

The **code** of this repository (`godot/*.gd`, `godot/shaders/`, `godot/tests/`, `tools/`, scripts) and its documentation are under the
[MIT licence](LICENSE). The **scenery**, which the tools build or the game downloads, comes from other people's work and keeps their
licences. Anyone who distributes the game or its packs has to keep these mentions. The game shows the credits in Settings > About.

## Maps, relief and photos

| What | From | Licence |
| --- | --- | --- |
| Roads, buildings, car parks, junctions, places | © OpenStreetMap contributors, [openstreetmap.org/copyright](https://www.openstreetmap.org/copyright) | ODbL 1.0 |
| Relief (LiDAR HD), aerial photos, BD TOPO, BD Forêt | © IGN, [geoservices.ign.fr](https://geoservices.ign.fr) | Licence Ouverte 2.0 (Etalab) |
| Itinerary | computed by OSRM from OpenStreetMap | ODbL 1.0 |
| Timetables and bus stops of the valley of Serre Chevalier | [AltiGo](https://transport.data.gouv.fr/datasets/donnees-de-transport-en-commun-reseau-altigo-communaute-de-communes-du-brianconnais-format-gtfs), Communauté de communes du Briançonnais; [ZOU ! Express](https://transport.data.gouv.fr/datasets/lignes-des-reseaux-transport-zou-provence-alpes-cote-d-azur-express-3-3), Région Provence-Alpes-Côte d'Azur | Licence Ouverte 2.0 (Etalab) |

The files that hold positions drawn from OpenStreetMap (`route.json`, `road_network.bin`, `traffic.bin`, `driving_lines.bin`,
`street_lamps.bin`, `walkways.bin`) are themselves offered under the ODbL 1.0; the way they are made is in `tools/`.

Street photos of Panoramax (authors "Eric S", "Matthieu F4FNE", "Lejun", "benoitdd" and IGN, CC BY-SA 4.0) were looked at to
describe façades in Le Monêtier-les-Bains and Le Bourg-d'Oisans, and those of its other contributors to
describe the roundabouts and the bus shelters of the valley of Serre Chevalier. No photo, nor any part of one, is in the project.

## Cars

All modified: colours, lights, gauges, steering wheel, number plate, bed of the truck.

| Car in the game | Original | Author | Licence |
| --- | --- | --- | --- |
| Concept | [Car Concept](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept), 2024 | Eric Chadwick, Darmstadt Graphics Group GmbH | CC BY 4.0 |
| V12 supercar | V12 Goblin, [Stunt Rally 3](https://github.com/stuntrally/stuntrally3) | ollitei | CC BY |
| Hot hatch | Stunt Rally 3 | lubomircenovsky | CC BY-SA 3.0; the modified model (`garage/hatchback*`) stays under this licence |
| GT coupe | Stunt Rally 3 | Neubi | CC0 |
| Off-roader | Stunt Rally 3 | clarabox | CC0 |
| Old truck | Stunt Rally 3 | irokrhus | CC0 |

The Khronos and 3D Commerce logos of Car Concept are trademarks that its licence does not cover: `tools/workshop/textures/cars.py` removes them.
The shapes of some cars recall real ones: keep it in mind before any commercial use.

## Sky, materials, plants, font

| What | From | Licence |
| --- | --- | --- |
| Milky Way and faint stars | Deep Star Maps 2020, NASA/Goddard Space Flight Center Scientific Visualization Studio; Gaia DR2: ESA/Gaia/DPAC | free use with mention |
| Moon | CGI Moon Kit, NASA/Goddard Scientific Visualization Studio | free use with mention |
| Bright stars | Bright Star Catalogue, 5th edition, Hoffleit and Warren, Yale University | free use with mention |
| Materials, trees, bushes, grass, rocks, clouds | [Poly Haven](https://polyhaven.com) | CC0 |
| Font Overpass | Red Hat, `godot/fonts/OFL.txt` | SIL Open Font License 1.1 |

The name of the bus company Resalp, those of the bus stops and those of the resort are written in plain letters, as seen along the road; no logo of theirs is in the
game, which has no link with them.

Other sounds, dashboards, façades, road signs, race banners and shop signs are made by the tools of this project (MIT). Shops carry invented,
generic names.

## Weather

"Real weather" comes from [Open-Meteo.com](https://open-meteo.com), CC BY 4.0, turned into the terms of the game. The data is not part of the game: it is
read when the player asks for it.

## Rain

| What | From | Licence |
| --- | --- | --- |
| How the drops, their splashes and the rings on the puddles are drawn (`rain.gdshader`, `splash.gdshader`, `wet.gdshaderinc` in `godot/shaders/`, modified) | [Overcast](https://github.com/alanfischer/overcast), © 2026 Alan Fischer | MIT, below |
| Sound of the rain (`godot/sounds/rain.ogg`) | [downpour01](https://freesound.org/people/klangfabrik/sounds/190546/) by klangfabrik, cut and looped for Overcast | CC0 |

<details><summary>Licence of Overcast</summary>

```
MIT License

Copyright (c) 2026 Alan Fischer

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

</details>

## Passers-by

| What | From | Licence |
| --- | --- | --- |
| The people in the streets (`people/` in the scenery), the one who comes with the breakdown lorry, the host of the chalet and the girl of the journey (`godot/people/`), with their motions, simplified and cut into one sheet each | [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox), © 2020 Microsoft | MIT, below |

<details><summary>Licence of Microsoft Rocketbox</summary>

```
MIT License

Copyright (c) 2020 Microsoft

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

</details>

## Music of the car radio

| Author | Licence |
| --- | --- |
| Kevin MacLeod, [incompetech.com](https://incompetech.com) | CC BY 4.0 |
| Jason Shaw, [audionautix.com](https://audionautix.com) | CC BY 4.0 |
| TeknoAXE, [teknoaxe.com](https://teknoaxe.com) | CC BY 4.0 |
| Loyalty Freak Music, [loyaltyfreakmusic.com](https://loyaltyfreakmusic.com) | CC0 1.0 |

[docs/music.md](docs/music.md) lists every piece with its source. Silence was cut at both ends, the loudness made even and the format changed. The game
names the author and the piece whenever it plays one. The stations, their names and their tiles are invented.

## Engine

[Godot Engine](https://godotengine.org) 4.8 (MIT) with Jolt Physics (MIT). Scenery built with [Blender](https://www.blender.org) and
Python (NumPy, SciPy, Shapely, Pillow, pyproj).

This project is not affiliated with any of the people, organisations or brands named above, nor with Logitech.
