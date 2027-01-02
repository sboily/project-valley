# How it works

Three stages, from the slowest to the fastest:

1. **The workshop** (`tools/`, in Python, plus Blender driven by Python) reads the data of IGN and OpenStreetMap and writes the
   files of the game. It only runs when the scenery changes.
2. **The game files** (`godot/assets/`): 512 m tiles in glTF, textures and small files of places (`.trees`, `.grass`, `.rocks`,
   `traffic.bin`, `route.json`…). Godot converts them once into `godot/.godot/`.
3. **The game** (`godot/`), in GDScript and shaders, for Godot 4.8 (Forward+ renderer, Jolt physics at 120 Hz).

Only the code is in this repository. The scenery is either downloaded by the game as packs, or rebuilt with `tools/build.sh`.

The window title and startup log use the name and version in `godot/project.godot`. The custom data directory preserves the original
`user://` path across the change to Project Valley. Changing it would hide existing settings, logbooks and scenery downloads. Windows, which came
later, has a name of its own (`custom_user_dir_name.windows`).

## Where things are

The game, `godot/src/`: one folder per subject, one class per file, the class bearing the name of the file.

| Folder | Role | Start reading at |
| --- | --- | --- |
| `boot/` | first scene: goes straight to the world, or to the pages of the first start | `boot.gd`, `first_start.gd` |
| `world/` | the landscape: tiles loaded around the players, materials, plants, tunnels, seasons and snow, barriers | `world.gd`, `scenery.gd` |
| `sky/` | time of day, sun, Moon and stars, shadow of the mountains, street lamps | `day_cycle.gd` |
| `weather/` | overcast sky, rain, snowfall, fog and low clouds, thunderstorms, the real weather of the moment, wet road, what keeps the rain off, spray behind the cars | `weather.gd` |
| `road/` | the road network, the line followed by automatic drivers, traffic | `road_path.gd`, `traffic.gd` |
| `people/` | the passers-by of the towns and villages: how many, where, what they do, what they see of the cars | `passers_by.gd` |
| `car/` | driving: engine and gearbox, wheels, controls, lights, bodywork; the data sheets of the six cars | `car.gd`, `garage.gd` |
| `cockpit/` | inside view: gauges (one file per style), navigation screen, mirrors, rain on the windscreen and wipers | `cockpit.gd` |
| `fuel/` | tank, filling stations, pump | `fuel.gd` |
| `damage/` | what collisions do to a car: blows, dents, cracks, smoke, breakdowns | `damage.gd` |
| `flight/` | the microlight: how it flies, what it looks like, its views and its sounds | `microlight.gd` |
| `towing/` | help for a stranded player, broken down or out of fuel: the breakdown lorry, the garages, the jerrycan and the scenes they are seen in | `towing.gd` |
| `chalet/` | the chalet above Villeneuve where the journey ends: its lane, the house, its rooms, and the film of the arrival | `chalet_site.gd` |
| `voyage/` | the journey from Grenoble to the chalet: its stages, its file, what shows how far it has got, and the pictures on the way | `voyage.gd` |
| `logbook/` | what the players have driven: the trip under way, the last ones, the totals | `logbook.gd` |
| `sound/` | engines, tyres, wind, horns, one mix per player | `car_sounds.gd` |
| `radio/` | car radio: stations, the player's own music, tiles, buttons | `radio.gd` |
| `player/` | what belongs to one player: camera, dials, small map, way back to the road, split screen | `player.gd` |
| `race/` | events, opponents, grid, standings | `race.gd` |
| `menu/` | home, pause and settings (`pages/`), map (`map/`), controls shared by the pages (`widgets/`) | `menu.gd` |
| `settings/` | settings and their file, controls, gamepads, steering wheel, languages | `settings.gd` |
| `packs/` | downloadable scenery, updates, the journeys of the first start | `packs.gd`, `journeys.gd` |
| `drawing/` | text, pictograms and road plan drawn by hand on several screens | |

Beside it, `godot/shaders/`, `godot/locale/` (French texts), `godot/fonts/`, `godot/tests/` (see [tests.md](tests.md)) and
`godot/assets/`, which holds everything the workshop writes and is left out of Git.

The workshop, `tools/workshop/`: a Python package with one folder per subject. `uv run workshop` lists its commands, one per step;
`tools/build.sh` runs them all, with Blender in between.

| Folder | Role | Start reading at |
| --- | --- | --- |
| `download/` | one module per data set, every request through `client.py`; `corridor.py` says what is looked at around the road | `region.py` |
| `geometry/` | the step that builds the landscape: the route, the ground, bridges, pavements, water, then the files of the game | `build.py` |
| `relief/` | altitudes surveyed by laser, mountains in detail, simplified relief far away | `survey.py` |
| `road/` | network, route and streets, their altitudes and surfaces, tunnels, dam, car parks, traffic, driving lines, snowbanks | `model.py`, `graph.py` |
| `walkways/`, `people/` | where one can walk in the towns and villages; the passers-by and their motions | `build.py` in each, `cast.py` |
| `signs/` | the sheet of the signs (`atlas.py`, `panels.py`) and the rules that place them, one file per kind of place | `build.py` |
| `buildings/`, `vegetation/` | houses, trees, bushes, grass and rocks | `along_route.py`, `planting.py` |
| `village/` | the places described wall by wall: `tables/` holds the descriptions, `houses/` and `furniture/` turn them into meshes | `villages.py`, `table_reader.py` |
| `shapes/` | lines, surfaces and facets, shared by all of the above | |
| `cars/`, `cockpit/` | cars of the players and of the traffic; interiors, with the measures of each car in `drawings/` | `garage.py`, `assembly.py` |
| `textures/`, `sky/`, `sounds/` | materials, atmosphere and stars, engines and tyres | `build.py` in each |
| `radio/` | music and tiles of the car radio; `programme.json` says what each station plays | `build.py` |
| `blender/` | everything that runs inside Blender: export of the tiles, pictures of the plants and façades, cockpits | `export.py`, `renders.py` |
| `packs/` | the scenery cut into files to download | `build.py` |

`tools/wheel/` holds the program of the steering wheel, and `tools/fingerprints.py` compares the files built before and after a change:
a mere tidying up must not change any of them.

## Rebuilding the scenery

```sh
tools/build.sh
```

It needs [uv](https://docs.astral.sh/uv/) (Python and its packages are then installed on their own), Blender 5 and Godot 4.8;
`BLENDER` and `GODOT` give their paths. It downloads several gigabytes from public servers of IGN, OpenStreetMap, Poly Haven, NASA
and others, and needs about 25 GB of disk space. What is already in `data/` is not downloaded again. Please keep the request
rates in `tools/workshop/download/client.py`: these services are free and shared.

**A side road** is built once the route is: `BRANCH=galibier tools/build.sh`, `BRANCH=granon tools/build.sh`. `BRANCHES`, in `download/corridor.py`, says where it starts and goes.
The geometry step then builds the route and the side road together, around the latter only, and `geometry/overlay.py` keeps the tiles that differ from
those of the route. They go into `godot/assets/branches/galibier/`, with the same subfolders: nothing of the route is touched, and nobody who does not
want the side road has anything to download again.
Where BD TOPO cuts a hairpin short, its centre line is measured on the aerial photograph and written in `geometry/measured_bends.py`: look at each of them,
opponents get stuck in those that are tighter than they really are.

A change made by hand in `blender/project-valley.blend` does not reach Godot by itself, and `build.sh` overwrites that file.

## Downloadable scenery

The program weighs a few megabytes, the scenery several gigabytes. It is cut into packs:

| Pack | Content |
| --- | --- |
| `core` | cars, sounds, sky, materials |
| `map` | the route, the distant mountains, everything that covers the whole region |
| `km-000-019`, `km-019-035`, `km-035-052`, `km-052-079`, `km-079-103`, `km-103-116` | the tiles around these kilometres |
| `galibier` | a side road, the climb of the Col du Galibier: optional, needs `km-079-103`, and under `branches` in the list, where games before version 0.10.0 do not look |
| `granon` | another one, the climb of the Col du Granon: needs `km-103-116` |
| `music` | the stations of the car radio: optional, and under `extras` in the list, where games before version 0.5.0 do not look |

At first start a page offers the journeys of `journeys.gd`, or the stretches one by one. You can drive as soon as `core`, `map` and one stretch are there; the others join the game
while it runs. An interrupted download resumes where it stopped. Where the scenery is missing, a "Road closed" barrier stops the
road: no start, no race and no traffic beyond it. `closed_road_notice.gd` tells the driver three kilometres before, and downloads what follows if asked to.

To see the first start again without touching what is installed: `PACKS=/some/empty/folder ./play.sh`. The packs then go to that folder; the settings are the usual ones.

**In a copy of the project where `tools/build.sh` has run** (`godot/assets/route.json` exists), none of this is used: the game reads the files
of the project and downloads nothing.

**Making the packs**: `uv run workshop packs FOLDER --release NAME`, after an import by Godot. The command writes the `.pvp` files and
their list, `manifest.json`. The files go into a GitHub release (2 GB per file at most) and the list into the repository, as `packs/5.json`:
the game reads it at every start (`ADDRESS` in `packs/packs.gd`).

**Updates**: a pack is made of parts. The first one is the whole pack; each update adds a small one, which only holds the files that changed since.
The game mounts them from the latest to the first, and Godot keeps the first version it meets of each file. After sixteen parts, or when the updates
weigh more than half of the pack, the command makes a new whole one (`packs/updates.py`). The name of each file carries the fingerprint of its
content, and players only download those they do not have. They serve from the next start on: the scenery page offers it.
A file that has moved from one pack to another, because the route was cut elsewhere, stays in the older parts of the first: when it changes, both packs
receive it, since the game keeps the one it meets first.

The list also names the latest version of the program (`packs/program_version.gd`): the home screen then offers its download page, and installs
nothing by itself.

The commands, in order, are in [releasing.md](releasing.md), with those that make the program to install.

**Security**: the game only accepts `https` addresses, checks the SHA-256 fingerprint of every file before opening it, and refuses a pack
that holds anything but scenery. See [SECURITY.md](../SECURITY.md).

## The game loop

`boot.tscn` is the first scene: it moves on to `world.tscn` at once unless scenery is missing. The root node of `world.tscn` carries `world.gd`, which
creates the parts listed above and gives them the players. Godot calls `_process()` once per picture and `_physics_process()` 120 times per second:
that is where `car.gd` asks each of its parts to work (`running_gear.gd` computes the wheels, `drivetrain.gd` the engine).

Two scripts are always there, before any scene: `Settings` and `Packs`. All the rest is reached from the world (`world.race`, `world.traffic`…) or from
a player (`player.car`, `player.camera`, `player.fuel`…).

The scenery streams in: five times per second, `scenery.gd` compares the tiles present with those needed around the cars. The missing ones are read, then
dressed in background tasks (`tile_dresser.gd`), then put in place without spending more than 1.2 ms per picture (`ADD_TIME`). Rocks, parked cars and
bushes, then grass, are two layers added only close by. Far away, a very simplified relief stands in for the tiles (`distant_relief.gd`). The world is
recentred on the car about every kilometre, for the precision of the physics: an absolute position is `position + world.offset`, and an object added to
the scenery goes under the `Scenery` node.

The opening street uses the installed scenery. In `world/grenoble/`, the tile dresser reads the lower edges and UVs of the wall panels
from `workshop/buildings/walls.py` to place balconies and shutters on the existing window grid. Details are grouped by material in 96 m
cells. The pavement, terrace and parking bays use distances along the route. The two pedestrian paths follow the same centre line.
The first 21 km have extra frontage detail, with the most detail near the start. Shared rounded meshes from `street_shapes.gd` form
balconies, coping and traffic islands. The tile dresser uses local variants of the road and wall materials for repairs and weathering.

`pedestrian_crossings.gd` lists the kerbs of each crossing in pairs, measured from the route axis. Each pair spans one continuous
stretch of asphalt. The same crossing frame is used in neighbouring tiles. Each tile clips the stripes to its own road and street
triangles so the paint follows the surface on both sides. The tile containing the centre adds the paved links across the medians.

On the approach to the Rondeau, `rondeau.gd` places the lamps, parapets and guardrails. The night lighting uses the same lamp
positions. `direction_signs.gd` positions the panels above the lanes. On the A480, `motorway.gd` follows the central barrier
even where the route joins or leaves the motorway. `lane_markings.gd` replaces overlapping lines at road level, leaving the
markings on the road underneath intact. `road_crossings.gd` adjusts the side roads and their collision shapes together at
the two ramp joins and two crossings. These changes apply to loaded instances and need no new scenery download.

The start button keeps the car paused while `departure_film.gd` runs the captions, traffic, pedestrians and sounds. `departure_story.gd` says
what is told and which camera goes with the place: `departure_shots.gd` in Grenoble, `valley_shots.gd` at Villar-d'Arêne, `road_shots.gd` anywhere else. Skipping and reaching the last shot both return control through `Menu.close()`.
What it shows over the picture, bars, place, hour and sentences, is in `film_frame.gd`, shared with the arrival at the chalet.

Before the very first drive, `picture_trial.gd` times the landscape behind the loading screen, as many dots as at full screen, and goes down its list of
settings until a picture takes 11 ms. Two traps for any measure: the time announced by the graphics card grows when pictures overlap, so the time between two
pictures counts too, and the faster of the two is right; and the runs with `GAME_TEST` leave the window alone, sharpness, smoothing and shadow map included.

To keep the game smooth:

- Collisions are cut into pieces of 1,400 triangles at import (`import_tile.gd`): in one block, each tile froze the picture for up to 40 ms.
- While a tile is dressed, never ask a mesh for its triangles (`surface_get_arrays()`, `get_faces()`): the graphics card finishes the picture under way
  first, and one picture is lost, 10 ms or more, even when a background task asks. `import_tile.gd` keeps a copy of what the game reworks (paint, signs,
  guardrails, streets, fronts of Grenoble) in `assets/shapes/`, and `TileShapes` reads it: `arrays()`, `faces()`, and `add_surface()` for a mesh that
  replaces another one. `tests/tile_shapes.gd` checks that nobody asks.
- A village has up to 600,000 triangles, and shows from 7 km away. `lighter_mesh.gd` prepares four lighter versions at import, without what would be
  thinner than a quarter of a dot, and cuts the largest villages into squares of 256 m, which are chosen one by one. Godot picks the version by distance:
  `Settings.DISTANCES` says how large the details lost may be on the screen.
- The roads of the small map are gathered by a background task (`road_plan.gd`), and drawn as one list of triangles: in a town, that took 5 ms every 170 m.
- To find what is slow: `tests/fluidity.gd` times places, or a drive, picture by picture. Compare two versions by turns, with pauses: a laptop that
  heats up draws the same picture up to twice as slowly after a few minutes.
- After a change in `import_tile.gd`, Godot does not import anything again by itself: delete `godot/.godot/imported/*.gltf-*.md5` and
  `*.glb-*.md5`, `touch godot/assets/{tiles,scenery}/*.gltf godot/assets/garage/*.glb`, then open the project again.
- Never call `load()` in a background task (`WorkerThreadPool`): Godot 4.8 then keeps the file in memory until the game ends. `_picture()`
  in `tile_dresser.gd` reads it in a thread of its own. `tests/memory.gd` checks that what is left behind leaves the memory.
- The `Scenery` node is not interpolated between two physics steps: otherwise each group of trees costs up to 1 ms. A moving object of the scenery
  sets its own `physics_interpolation_mode` back to "On".
- `light_angular_distance` of the Sun stays at 0: softer shadows cost 4 ms per picture in full screen.
- The ground shader writes a simple normal and leaves the fine relief to the light (`REFINE` in `lighting.gdshaderinc`): otherwise all its
  work is done twice.

## Notes by subject

- **Players.** `player.gd` gathers what belongs to one player: car, camera, dials, fuel, sounds. `split_screen.gd` draws two pictures of the
  same world, each with its own sun (shadows depend on the view) and ambient light. The 2 km rule is in `leash.gd`; in a race, `Race.bring_closer` says
  where the late one goes. A half can be narrow: what is written in it goes through `Lettering.fitting` and `Lettering.folded`, and what stands at the bottom
  asks `MiniMap.room_beside` for its place (`tests/half_screen_texts.gd`).
- **Back on the road.** `way_back.gd` remembers the last place on a road and the direction of travel. Driving the other way for more than
  1.5 s counts as a real U-turn, a spin does not. After `OFF_ROAD` seconds without a wheel on a road or a car park, `placement.gd` brings the car back.
- **Driving.** `running_gear.gd` computes each wheel (spring, slip, skid, anti-lock) and `drivetrain.gd` the engine and gearbox. The settings of each car are in `garage.gd`: `grip` (1.1 = dry
  road), `torque`, `mass`, `gears`, `tint`, `plates` (place of the number plates)… One more sheet adds a car.
- **Paint and number plates.** The colours are in `paint.gd` (one more line adds one). `number_plate.gd` puts a plate together from the characters of
  `images/number_plates.png`, drawn by `workshop number-plates`, which comes with the program; `plate_editor.gd` shows it in the garage.
- **Races.** `workshop/road/driving_lines.py` computes the line through every bend, `road_path.gd` the possible speed, `driver.gd` drives with wheel
  and pedals. The events are in `courses.gd` (`RACES`: one more line adds a race), the opponents and their levels in `opponents.gd`, the points in `race.gd`.
  Further than 340 m from the players, an opponent moves along the road without physics. `pace_setter.gd` says how hard each one drives: to stay close to a
  player who is quicker than their level, an opponent gets up to 1.35 times the grip and 2.2 times the power of their car (`Car.extra_grip`, `Car.extra_power`),
  only while behind.
- **Side roads.** `branches.gd` adds the points, streets and places of a side road after those of the route, as soon as its pack is there, even while
  playing. `World.stretches` lists the roads (`stretch.gd`): never go from the last point of one to the first of the next. `player.km()` counts through all of them,
  `player.road_km()` from the start of the road where the player is. The tiles of a side road are shown instead of those of the route of the same name
  (`tile_files.gd`), which still give their photos. Its barriers are in `snow_gates.gd`, the cars that turn off in `turn_offs.gd`.
- **Traffic.** Cars drive on the main route in both directions; density is `TRAFFICS` in `settings.gd`. The side streets stay empty.
- **Cars of the traffic.** A model is a few outlines in `workshop/cars/traffic_cars.py`; its shape comes from `traffic_shape.py`, its four views from
  `traffic_drawing.py` and `traffic_ends.py`, on a sheet that also holds the relief of the joints and the lamps. The parked cars are the same, whole, with
  the shares of each model in `road/car_parks/bays.py`. The game keeps their measures in `traffic_models.gd`: change both (`tests/looks.gd` compares
  them). One more model changes the `.objects` files, so the geometry must be computed again, and the pack format raised.
- **Houses on slopes.** The storeys of a building are level, the ground is not: `workshop/buildings/walls.py` chooses the floor that leaves the least blind
  wall, and only puts windows where the ground of the game, triangles included (`route.soil`), stays under them.
- **Bridges.** `workshop/geometry/bridge_frame.py` gives the places along a bridge and the ground under it; `bridges.py` builds the concrete ones and
  `stone_bridges.py` the arches. A deck follows the real width of its road, metre by metre: no gap between the asphalt and the railing. In town, the
  two carriageways of a road share one deck (`road/twin_carriageways.py`, `shared_decks.py`). `under_bridges.py` keeps the terrain below the decks.
- **What the maps do not say.** BD TOPO also draws two carriageways where only paint or a small island separates the directions. `road/aerial_photo.py`
  describes what the photo of IGN shows there, one small drawing per place: hatching, islands, lanes and arrows for turning left. `road/medians.py` then
  puts the route in the middle of a single roadway and raises the islands, `signs/medians.py` paints. The same file lists the pavements away from the
  houses, and the roads that BD TOPO wrongly opens in one direction. One more entry corrects one more place, without moving the kilometres that follow.
- **Car parks.** Their outlines come from OpenStreetMap, whose edges often run a few metres into a bank or over a retaining wall. `road/car_parks/banks.py`
  finds those that would be too steep, and keeps only their flat parts. A road that passes above or below a car park, without touching it, does not
  pull it to its own altitude (`CarParks.roads_apart`): the ground between them is a bank.
- **Guardrails.** `geometry/guardrails.py` puts one wherever the ground falls away behind the edge of the road, further out when a lay-by or a pavement
  comes first, and an invisible wall over it that stops the cars. No map says what they are made of: `road/street_photos.py` lists what the street
  photos show, stretch by stretch; everywhere else they are made of steel. `guardrail_styles.py` draws them.
- **Waterfalls.** `geometry/waterfalls.py` lays sheets of water on the relief, along a path read on the aerial photos, and writes `waterfalls.json`;
  `src/world/waterfalls.gd` and `shaders/waterfall.gdshader` make them move. One more entry in `WATERFALLS` adds one more.
- **Ski lifts.** The step `ski-lifts` (`workshop/ski_lifts/`) crosses BD TOPO, which has the cables with the altitude of their pylons, with
  OpenStreetMap, which has the seats, the passengers per hour and the duration of the ride. It sets the pylons on the LiDAR ground, raises them where
  the cable would come too close to it, chooses the stations from `stations.txt` (looks read on the aerial photos), cuts the trees in the way and writes
  `ski_lifts.json`. In the game, `src/world/ski_lifts/` draws each lift in five calls: shafts, heads, stations, cable, carriers. The graphics card moves
  the cabins and the chairs: the points of all the cables are in one picture that `lift_carrier.gdshader` reads, and the game only tells it how far each
  cable has run. Seen from afar, cables, pylons and cabins are drawn a little thicker, so that they never get thinner than a pixel. The cabins of the
  gondolas grow up to four times, and turn dark in front of the snow, as they look to the eye: otherwise nobody finds Le Prorel from Briançon. A lift
  known by its colours has them in `stations.txt`: cabins, pylons, and the frames of its glazed station.
- **Ski runs.** The step `ski-runs` (`workshop/ski_runs/`) reads the runs, the trails and the snow guns of OpenStreetMap. `routes.py` puts the pieces of
  runs end to end into routes that go from the top to the bottom; `borders.py` measures how wide each one is, up to the outline of the map or to the first
  trees of the LiDAR survey. It cuts the plants in the way, and writes `ski_runs.json` (the routes), `ski_runs.bin` (their borders) and `ski_runs.png` (how
  far each place is from the edge of a run, which `snow.gdshaderinc` turns into groomed snow). In the game, `src/world/ski_runs/` draws the skiers of each
  route in two calls, and the graphics card moves them: `skier.gdshader` reads the borders of the route and weaves between them. The game only tells it how
  long they have been skiing and how much of a crowd there is. The skiers on the chairs hang from the cable like the chairs (`lift_rider.gdshader`).
- **Roundabouts of the valley.** `workshop/roundabouts/designs.py` describes them one by one, from street photos and aerial ones: ring of the island, height and
  shape of the lawn, wall, beds, trees, sculptures. `sculptures.py` draws the latter from a few shapes (`solids.py`: lofts, limbs, letters), `lay.py` puts them on the
  island that `geometry/pavings.py` has raised. A roundabout without a design keeps its plain lawn. One more entry of `DESIGNS` does one more.
- **Gardens.** The step `gardens` (`workshop/gardens/`) comes after those that cut trees. `ground.py` reads from the meshes of a tile what is free and how high it is,
  `planting.py` chooses the places: beds of the roundabouts, foot of the walls, verges, and other species for some of the trees of the forests. It never touches the
  `.trees` files, which older games also read: a `.gardens` file gives the ranks of those to leave out. The plants are modelled by
  `workshop/vegetation/garden_plants.py` and photographed in Blender like the shrubs (`uv run workshop textures gardens` puts their sheets together).
  Rows of the sheets: `gardens/species.py` and `plants.gd`, change them together.
- **Buses.** `workshop/download/timetables.py` fetches the timetables that the region publishes (GTFS), and the step `buses` (`workshop/buses/`) lays the lines on
  the route: `stops.txt` says where the posts are, `posters.py` prints the timetables, `buses.json` holds the runs of a day in winter and of one in the low
  season. In the game, `bus_service.gd` brings a bus of the timetable into the traffic before it can be seen, `traffic_bus.gd` makes it halt and wait for its time,
  `bus_stops.gd` sets the posts. The shelters are street furniture (`village/furniture/shelters.py`, tables of each village); no plant grows in front of them (`SEEN_FROM_ROAD` in
  `village/furniture/catalogue.py`).
- **Electronic boards.** Their panels are street furniture (`village/furniture/landmarks.py`) and their places are in `route.json` (`message_boards`).
  `message_boards.gd` chooses what they say; `dot_letters.gd` holds the letters, lamp by lamp.
- **People in the streets.** The step `walkways` (`workshop/walkways/`) draws the pavements, the paved streets and the squares of each tile on a grid of 25 cm,
  takes away what is less than 32 cm from a wall, a pole or a trunk, and keeps the middle line of what is left (`skeleton.py`). `links.py` joins these lines
  at the zebra crossings, across the side streets and where a pavement stops and goes on. `walkways.bin` holds the ways, the room on each side, and how
  lively each one is. The step `people` turns figures and motions of Microsoft Rocketbox into three levels of detail (5000, 2000 and 600 triangles) on one
  sheet per figure, and works out where each bone goes in each picture of each motion. In the game, `src/people/` has `passers_by.gd` decide how many people
  there are and where, `passer_by.gd` what each one does, and `street_watch.gd` what they see of the cars. `person.gdshader` bends the figures on the graphics
  card, from a picture with one row per moment of a motion: no skeleton, no animation player, and 70 people cost 0.2 ms of processor. To add a figure or a
  motion: `cast.py`, then the enumeration at the top of `figures.gd` for a motion.
- **Rivers beside a road.** `Earthworks` raises the ground up to the roads, but its banks stop at the water (`_keep_rivers`).
- **Inside view.** `workshop/blender/cockpits.py` models each interior in Blender from the measures in `workshop/cockpit/drawings/` (one file per car):
  `Blender -b --factory-startup -P tools/workshop/blender/cockpits.py -- coupe`; add `--preview FOLDER eye,top` for pictures only. The three mirrors
  share one picture, refreshed every other frame.
- **Grass under the cars.** `car_footprints.gd` gives the shaders the place of the cars (`shaders/under_car.gdshaderinc`), so that nothing growing on the
  ground shows inside. Anything added to the ground must do the same.
- **Reversing.** The wheels that steer come last, so that the car swings round easily. `running_gear.gd` limits the torque to what the tyres hold, backwards as
  forwards, and slows the car down when it goes too fast for the angle of its wheels (`_haste_backwards`); with the keyboard or a gamepad, `car_controls.gd`
  already turns them less (`_most_angle`). The white lamps are in `reversing_lights.gd`, their place on each car in `garage.gd` (`reversing`).
- **Turn signals.** `turn_signals.gd` holds the lever, its rhythm and its return (`LEVER_RETURN`).
- **Damage.** `crash_sensor.gd` adds up the changes of speed while something touches the bodywork, and tells each blow once it is over (`blow.gd`).
  `damage.gd` draws the consequences; all its thresholds are at the top. The meshes do not change: `shaders/dents.gdshaderinc` moves their points on the graphics
  card, from a list of eight dents at most, and works out the new slope of the surface. `Dents.materials_of` gives this ability to every part of a player's
  car except its wheels: the materials made with `plain.gdshader` go over to `car_part.gdshader`. The number plates are placed by `Dents.moved()`, which must
  keep the same formulas as the shader. The opponents of a race and the traffic never suffer.
- **Assistance.** `assistance.gd` says why a player is stranded, broken down or out of fuel, and what they can do; `towing.gd` plays the scenes, each a
  `TowingScene`. The person with the jerrycan is made by `workshop rescuer` and comes with the program (`godot/people/`): for each picture of a motion, the
  workshop writes where the jerrycan is, and leads the arms to it (`people/arms.py`).
- **Filler flap.** `flap` and `flap_faces` in `garage.gd` say where it is on each car. `shaders/flap.gdshaderinc` draws its seam and cuts the hole in the
  bodywork; `fuel_flap.gd` adds what is behind and the door that opens. `mouth()` is where the nozzle of a pump and the spout of the jerrycan go in.
- **Logbook.** `trip_recorder.gd` follows a player's car and fills a `Trip` (`trip.gd`), step after step; `logbook.gd` ends it on the signals of `placement.gd` (`departed`),
  `race.gd` and `towing.gd`, and files it. Two files: `logbook.json`, written when a trip ends, and `logbook_trip.json`, small enough to be written every
  minute while driving, which saves the trip under way if the game stops all of a sudden. A trip keeps 240 altitudes and speeds at most, further
  and further apart (`Trip.sample`). To add a figure: a variable of `trip.gd` listed in `SUMS` or `HIGHEST`, and its cell in `trip_figures.gd`.
- **Microlight.** `flight_model.gd` works out the flight, without knowing the world: speed, bank, slope, rolling on the ground. `microlight.gd` reads the
  controls, moves it, and finds the ground and the walls with rays. Unlike the free camera, it does not pause the game. The car is hidden, frozen and
  carried along: the traffic, the landscape, the weather, the people and the small map, which all follow the car of the player, follow the flight
  without knowing it. `Player.aloft()` tells the few places that must know. What sets the car down elsewhere (`placement.set_around`) ends the flight.
- **Garages.** `garages.json` holds the place of each one and the heights of the ground under its yard, measured in the game by
  `tests/garages.gd` (see [tests.md](tests.md)): measure again after a change of the scenery there. `Garages.clearings` takes away the plants and the snowbanks in the way
  while a tile is being dressed. `tow_loading.gd` and `garage_exit.gd` are two scenes in which the car is moved by hand (`Towing.holds`); the way out is a curve
  that ends in the lane of the road (`road_path.gd`), at the speed with which the player takes over.
- **Chalet.** Invented, in a real meadow: `chalet.json` holds its place, which way it faces, the line of its lane and the heights of the ground along it and under its court, measured in the
  game by `tests/chalet.gd` with `measure`. `ChaletSite` builds everything at the start, hides it from afar, and adds the lane to the road network, which makes it
  a road like the others for the maps, the way back and the crumbling edge. Its parts are in metres around the middle of the glazed front: +z is the valley, +x
  the right of someone who looks at the house from there. `chalet_arrival.gd` waits for a car that stops in the court after having been further than 80 m away,
  alone and outside a race; it files the trip, puts the car in its place in the dark, plays the shots of `arrival_shots.gd`, shows `trip_card.gd` and gives the
  car back. The host is made by `workshop host`, like the person with the jerrycan: `people/roles.py` holds what they share. The materials `in_plaster`,
  `in_wood` and `in_stone` are those of the houses without the light of the sky.
- **Journey.** `voyage.gd` is either driving, aside or without a journey. While driving, it reads twice a second where the car is, its tank, the hour, the season and the weather, and
  compares the kilometre of the route with that of the next stage (`stages.gd`). `voyage_recorder.gd` is a second `TripRecorder`, whose figures go on from one drive and one car to
  the next. Everything is in a `VoyageLog`, written to `journey.json` at each stage, each pause, on quitting and every minute. The signals `departed` of `placement.gd` and
  `started` of `race.gd`, and a second player, set the journey aside: it then keeps the place and the state it had. `resume()` gives them back. The last
  stage is the arrival at the chalet (`finish()`). To add a stage: a line in `stages.gd`, and its sentence in `fr.po`.
- **Pictures on the way.** `photo_stops.gd` lists the places: where the middle of the scene is, clear of the parked cars, and which way the camera looks. The height is found by a ray when
  the scene is set. `photo_prompt.gd` announces them, and its key begins `photo_scene.gd`, a filmed scene like the arrival (`World.scene_of`): in the dark, the car is parked there,
  `photo_family.gd` brings two of the passers-by and the girl made by `workshop child`, then the screen is read once without anything over it. `photo_album.gd` trims it to 3:2
  and writes it to `journey_photos/`; the journey only keeps its name (`VoyageLog.photos`). `photo_signs.gd` draws the signs, `polaroid.gd` the card, `notebook_page.gd` the
  notebook.
- **Around the chalet.** What grows there comes with the game: `chalet_plants.bin` holds the trees, shrubs, flowers, tufts and rocks, by tile. `tile_dresser.gd` lays them with
  those of the scenery, so that they share its ranges, its seasons and its colours. `tests/support/chalet_planter.gd` chooses their places, each on the
  ground measured under it, clear of houses, roads and water, and low enough in front of the terrace; `tests/chalet.gd` with `measure` runs it. The lane
  (`chalet_lane.gd`) has its own shader, `track.gdshader`: the ruts are in the mesh as well as in the colours, and its banks melt into the meadow where they are low.
- **Sounds.** Computed by `workshop/sounds/`, each engine from a profile in `engine_profiles.py`, the thunder from the shape of the lightning; the rain is the only recording. The sounds in
  `godot/sounds/` come with the program (`Voice.SHIPPED`), the others with the scenery.
- **Radio.** `programme.json` (`workshop/radio/`) lists the pieces, with their source and their fingerprint: only music that its author offers under CC0 or
  CC BY, on their own site. `uv run workshop radio` brings them to the same loudness and writes `assets/radio/`, which Godot does not import: `music_loader.gd`
  opens the files in a thread, like the player's own. The stations are described by `stations.json`, tiles included: adding one takes no code. A station is
  only a list and a clock (`radio_station.gd`), which runs whether it is listened to or not. A button that also serves to drive
  belongs to the radio while the tiles are shown (`radio_remote.gd`). In the published game the music is a pack of its own, `music`: until it is there, the
  player's own music is alone.
- **Sky.** Sun and stars are where they belong for the valley at the chosen date and hour (`SEASONS` in `settings.gd`). The night is brighter than
  in reality, so that one can drive. The light curve is `TUNING` in `day_cycle.gd`.
- **Weather.** `weather.gd` works out the conditions (`conditions.gd`: clouds, grey layer and its altitude, rain, storm, snow line, fog and its top, wind) from the kilometre only, so
  that everyone has the same at the same place. `KINDS` describes each weather and `ALONG_THE_ROAD` the one that varies. Only the ground remembers: `film`,
  `puddles` and `fresh_snow` take their time (`settle()` brings them at once to where they are going). The rest of the game asks for `road_water`, `grip`
  and `air.sight`. A shader that draws something outdoors calls `SOAK` (`shaders/wet.gdshaderinc`); the formula of the water on the road is there and in `weather.gd`:
  change them together.
- **Fog and clouds.** `shaders/air.gdshaderinc` works out along the line of sight how much haze, fog and cloud there is in front of each thing, and the macro
  `LIGHT_BY_SUN` applies it: a new shader has nothing else to do. The sky does the same. The names of its local variables must not be those of a uniform of
  any shader that includes it: Godot mixes them up without a word. The few materials that are not the game's own use the engine's fog, set to the density around the
  player. Densities and thicknesses are at the top of `air.gd`.
- **Headlights.** The beam of a player's car is a picture (`light_projector`), which Godot only lays with the help of the shadows of the lamp. Without them, or in a
  view without a shadow atlas such as the mirrors, a Mac shows no light, and the graphics cards of other computers get values that are not numbers, which the glow
  spreads over the whole screen. Hence the three rules of `headlights.gd`: a lamp with a picture always has its shadows, even if nothing casts any; the mirrors leave
  it out; the traffic and the opponents have a plain cone instead (`LampGlow.make_plain`).
- **Values that are not numbers** (a division by zero, the square root of a negative number) may leave no trace on a Mac and blacken the screen on another computer.
  `docs/tests.md` says how to look for them.
- **Real weather.** `live_weather.gd` asks Open-Meteo for the measures of nine places (`PLACES`) and turns each into conditions of the game; in between, a bit of both.
  A short visibility only counts as fog when the air is damp, at the bottom of a valley; higher up it is a cloud. `present.gd` holds the clock and the calendar of the
  valley. The service is free for programs without advertising or subscription, up to 10,000 questions a day for each player; its name must stay in the menu.
- **Rain.** The drops are placed by their shader around each camera. `rain_floor.gd` finds with rays the height where they stop, over 64 m around each player: that is
  what keeps bridges and tunnels dry. The canopies of the filling stations cannot be hit by rays: they are listed in `canopies.gd`, to be completed with
  each new station (`tests/weather.gd` checks it).
- **Windscreen.** `windscreen_shape.gd` describes the glass and the wipers of each car (`SHAPES`), from the drawings of its cockpit; a new car needs its own.
  The shader keeps nothing from one picture to the next: it works out each drop from the rain received so far (`fallen`) and from what the glass had received when
  the blade last passed there (`wiped`, 64 places along the sweep). The picture of the scenery that Godot gives to such a shader has holes where the leaves and
  the mountains will be drawn: drops fill them with the colour of leaves.
- **Thunderstorm.** `storm.gd` draws the bolt, lights the clouds for a tenth of a second (`day_cycle.flash`: the sky gives its light to the scenery and to the wet
  road) and announces the thunder when it gets there (signal `thunder`). `STROKES` and `BETWEEN` keep the flashes harmless for people sensitive to flickering light:
  never more than three in a second.
- **Winter.** The amount of snow follows a simple rule (altitude, slope, side of the pass). The altitudes are at the top of
  `shaders/snow.gdshaderinc`, and the same formulas, for the grip, in `season.gd` (`GRIP`, `road_snow`): change them together.
- **Languages.** Texts are written in English in the code; `locale/fr.po` holds the French. To add a language: copy `fr.po`, translate it, and add it to
  `l10n.gd` and `project.godot`. `tests/languages.gd` checks that nothing is missing.
- **Steering wheel.** Godot cannot drive its motor. `tools/wheel/build.sh` compiles `wheel_mac.c` into `godot/native/wheel_mac`, which talks to the wheel by
  USB and exchanges lines of text with `steering_wheel.gd`. What is felt is computed in `force_feedback.gd`. Mac only for now.

## What is real and what is made up

- **Relief**: LiDAR HD of IGN. The mesh of the ground has a point every 4 to 32 m; in between, one picture per tile (`godot/assets/textures/relief/`),
  drawn from the LiDAR at 1 or 2 m, lights the gullies, terraces and boulders.
- **Mountains** (`workshop/relief/`): up to 6 km from the road, whatever can be seen from it is in detail: relief followed to within 2 m near cliffs and
  gullies, photo at 56 cm per pixel, and every tree measured by laser (place, height, width). The species comes from the forest inventory
  of IGN, the exact shape is made up. These tiles have no collisions.
- **Roads**: line, width, roundabouts, bridges and rivers from BD TOPO (IGN); stop signs, give-way signs, traffic lights and crossings from
  OpenStreetMap. Where nothing is recorded at a junction, a plausible sign is set.
- **Tunnels**: place, length and width are real; the lining is chosen from the age and kind of the tunnel (`look_of()` in `workshop/road/tunnels/shape.py`).
- **Chambon dam** (`workshop/road/dam.py`): size, profile and line from IGN and the French committee on dams; the shades of concrete are plausible.
- **Buildings**: place, outline and height are real; façades and roofs are plausible (`workshop/buildings/houses.py`). Four places are closer to reality. Two are
  described wall by wall from street photos of Panoramax: Le Monêtier-les-Bains (`monetier_*.txt` in `workshop/village/tables/`) and the way
  into Le Bourg-d'Oisans (`bourg_*.txt`). No photo is in the game, and shops carry generic names.
- **Old town of Briançon**: the third one. The line of the ramparts comes from OpenStreetMap, their height and the ditches from the LiDAR at 50 cm
  (`workshop/village/ramparts/`); streets, gates, outline and height of the houses are real. The collegiate church and the statue of the fort are
  drawn one by one (`workshop/village/landmarks/`), the squares, the stream and the lanterns placed by hand (`briancon_furniture.txt`). The façades
  are made up, in the colours and with the arches, shutters and shops of the town.
- **Briançon beyond the ramparts.** `workshop/download/briancon.py` extends the detailed tiles around the town and the
  BD TOPO survey of streets and waterways. Sainte-Catherine has its own building and elevation survey. The optional
  `briancon` entry in `route.json` holds street-facing shop fronts matched to OpenStreetMap trades, stop positions
  from AltiGo and the local shuttle path sampled at one-metre intervals. The workshop routes it along public streets
  in the permitted direction. The two buses follow a game schedule. The station, train, shelters and shop windows
  are built with their tiles in `src/world/briancon/`. The optional `central` array contains pairs of endpoints on the
  parking strip in Rue Centrale. The street furniture and paint use the same coordinates as the parked vehicles.
  The optional `station_road` holds the parking rows and three separate runs of wall along Avenue du Général de Gaulle.
  The wall follows the road grade. Its coping, fence and lighting are modelled for the game. The IGN aerial view
  guides the breaks in the boundary, tree line and parking. The street builder rounds the inside corners of urban
  blocks before laying the kerbs. It lowers the footways at the ends of the crossings that were actually painted.
  Local guidance builds a directed graph on demand from the public roads in `road_network.bin`. It joins street ends
  by 3D position, allowing a small gap where the main road has been resampled. For a local rebuild, run the downstream `street-lamps`,
  `walkways` and `gardens` steps with the new meshes and trees, as in `tools/build.sh`.
- **Briançon parks.** The outlines, paths and fixtures in `workshop/gardens/briancon.json` use game coordinates in metres.
  The plans draw on [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), IGN BD ORTHO and
  [the town’s photographs of La Schappe](https://www.ville-briancon.fr/le-parc-de-la-schappe). Planting, furniture and the
  garden fences beside houses are interpretations. The geometry step reserves the island pavilion and keeps wild growth
  clear. The gardens step cuts lawns and paths along the terrain triangles, checks the bridge landings and writes per-tile
  `.parks` files. `parks.gd` reads them on the tile worker. Rebuild geometry and gardens together after editing the plans.
  Local directions use the nearby public street. Paths inside the parks do not enter the driving graph.
- **Valley of Serre Chevalier**: the fourth one, from Le Freyssinet to Briançon. Outlines, heights and years come from BD TOPO, which also has the
  balconies of many buildings as light constructions; roofs, dormers and bell towers are read from the LiDAR at 50 cm. The kind, the colours, the
  boards and the railings of about a hundred buildings along the road were noted from street photos (`tables/building_styles.txt`); the others get those of
  their time and size (`workshop/village/houses/alpine/scheme.py`). No photo is in the game.
- **Modern blocks of Le Monêtier and of Briançon**: drawn like those of the valley, from the same sources. About fifty were looked at on street photos,
  where trees do not hide them; the others are plausible. They are the large buildings built since 1945 outside the old streets (`is_block()` in the
  same file), and those that have a line in the table.
- **Car parks**: outlines from OpenStreetMap and BD TOPO, surface deduced from the aerial photo; markings, parked cars and picnic tables are
  plausible (`workshop/road/car_parks/`).
- **Bushes and rocks**: placed where the LiDAR shows low vegetation or rough ground; their shape is made up.
- **Street lamps**: only those of the scenery; elsewhere the night is dark.
- **Interiors of the cars**: designed for the game, not copied from real ones.
