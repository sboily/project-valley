# Credits and licences

The **code** of this repository (`godot/*.gd`, `godot/shaders/`, `godot/tests/`, `tools/`, scripts) and its documentation are under the
[MIT licence](LICENSE). The **scenery**, which the tools build or the game downloads, comes from other people's work and keeps their
licences. Anyone who distributes the game or its packs has to keep these mentions; the home menu shows them too.

## Maps, relief and photos

| What | From | Licence |
| --- | --- | --- |
| Roads, buildings, car parks, junctions, places | © OpenStreetMap contributors, [openstreetmap.org/copyright](https://www.openstreetmap.org/copyright) | ODbL 1.0 |
| Relief (LiDAR HD), aerial photos, BD TOPO, BD Forêt | © IGN, [geoservices.ign.fr](https://geoservices.ign.fr) | Licence Ouverte 2.0 (Etalab) |
| Itinerary | computed by OSRM from OpenStreetMap | ODbL 1.0 |

The files that hold positions drawn from OpenStreetMap (`route.json`, `road_network.bin`, `traffic.bin`, `driving_lines.bin`,
`street_lamps.bin`) are themselves offered under the ODbL 1.0; the way they are made is in `tools/`.

Street photos of Panoramax (authors "Eric S", "Matthieu F4FNE", "Lejun", "benoitdd" and IGN, CC BY-SA 4.0) were looked at to
describe façades in Le Monêtier-les-Bains and Le Bourg-d'Oisans. No photo, nor any part of one, is in the project.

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

Sounds, dashboards, façades, road signs, race banners and shop signs are made by the tools of this project (MIT). Shops carry invented,
generic names.

## Engine

[Godot Engine](https://godotengine.org) 4.8 (MIT) with Jolt Physics (MIT). Scenery built with [Blender](https://www.blender.org) and
Python (NumPy, SciPy, Shapely, Pillow, pyproj).

This project is not affiliated with any of the people, organisations or brands named above, nor with Logitech.
