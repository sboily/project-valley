# Checking the game

The checks need the scenery (built or, for some, downloaded). They run from the root of the project.

## All of them

```sh
tools/test.sh                # everything that needs no window, four tests at a time: about two minutes
tools/test.sh 2              # two at a time
tools/test.sh 4 fuel packs   # only these
```

It prints one line per test (result, command, number of checks, time). A successful run removes its temporary logs. If a check fails, the
script keeps the logs for the whole run and prints their location. The exit code is 0 if all is well, 1 otherwise.
`GODOT` gives another path to the Godot program, `LIMIT` another time limit for each test
(300 seconds).

The traffic and the opponents of a race are drawn at random: a check of `two_players` or `race_menu` may very rarely fail because of a car that
was in the way. If it passes the next time, it was that.

## One at a time

In the commands below, `Godot` stands for the Godot 4.8 program (on a Mac: `/Applications/Godot.app/Contents/MacOS/Godot`), and `HEADLESS` for
`--headless --audio-driver Dummy --fixed-fps 60 --path godot`.

`GAME_TEST=1` keeps the checks away from the settings of the player, and from the gamepads and the steering wheel plugged in: always set it. Each
test prints a line per check (`ok` or `FAILED`), then `NAME: all good` or its number of failures, which is also its exit code. An error in a
script counts as a failure. A test that does not print this last line did not go to its end, whatever its exit code.

| Command | What it checks |
| --- | --- |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/languages.gd` | every text is translated, the language changes while playing |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/route.gd -- 0 12` | an automatic driver from km 0 to km 12. Use `-- 12 21` to continue through Péage-de-Vizille or `-- 5 8.7 galibier` for the Galibier |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/road_surface.gd` | road height at five points across each section from Grenoble to km 21, the width of zebra crossings and conflicting lane markings at the Rondeau and the N85 exit. Append `-- full` to survey the lanes to Briançon, all pedestrian crossings and a selection of town signs, junctions and climbing lanes |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/measures.gd` | speed, acceleration and braking of the six cars (with `--fixed-fps 120`) |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/reversing.gd` | reversing and turning round on a dry, a wet and a white road, tight circles, white lamps of the six cars (with `--fixed-fps 120`) |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/way_back.gd` | return to the road, small map |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/turn_signals.gd` | turn signals, full screen, size of the settings pages |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/cockpit.gd -- -` | inside view of the six cars |
| `GAME_TEST=1 TRAFFIC=2 Godot HEADLESS --script res://tests/looks.gd -- -` | number plates, brake lights and paint of the cars, their choice in the garage, every model of the traffic |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/steering_wheel.gd` | a simulated wheel, manual gearbox (`WHEEL=1`: the real wheel) |
| `GAME_TEST=1 TRAFFIC=1 Godot HEADLESS --script res://tests/first_start.gd` | the first start, with small packs from a local server: the journeys, the preparations, leaving with the first stretch, the film |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/picture_trial.gd` | the settings of the picture chosen behind the loading screen: a fast computer keeps them, a slow one lowers them step by step, nothing goes up |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/packs.gd` | download of the scenery from a small local server; nothing goes out |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/saved_settings.gd` | saved files that are damaged or come from another version |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/mouse_pointer.gd` | the pointer of the mouse: shown in the menus by the mouse, hidden by a key, a gamepad or the steering wheel, and on the road |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/tile_shapes.gd` | nothing asks the graphics card for the triangles of a tile while it is dressed, and the copies read instead are right; the lighter versions of a village only lose what is too thin |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/memory.gd` | what is left behind leaves the memory |
| `GAME_TEST=1 TRAFFIC=3 Godot HEADLESS --script res://tests/closures.gd` | barrier where the scenery is missing or damaged, notice and download before it |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/side_road.gd -- granon` | a side road (`galibier` without argument): its junction, its kilometres, the barrier of the winter, the traffic that turns off, the race, its pack that arrives while playing |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/old_town.gd` | streets of the old town of Briançon, a car goes down the Grande Rue |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/briancon.gd` | drive from Briançon station into town and back, check all 17 map destinations, local guidance, park entrances, the Schappe footbridges, the station playground, parking clearance on Rue Centrale and Avenue du Général de Gaulle, the station wall, lowered kerbs and shuttle service |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/briancon_streets.gd -- /tmp/briancon.json` | optional survey of all public road segments in the town scenery and its approaches. Probe the centre and wheel tracks every 20 cm, then drive ten bends and narrow streets in each permitted direction. Missing ground, blocked centre or wheel tracks, and abrupt steps of 11.5 cm or more on side streets fail the test. The main route allows up to 18 cm at its raised islands. The optional JSON report locates lateral hits, height differences and steps over 8 cm after allowing for the slope. Check these in the game as rays can also hit raised traffic islands. |
| `GAME_TEST=1 TRAFFIC=2 Godot HEADLESS --script res://tests/traffic.gd -- 12 107.6 109.6` | traffic around km 12, beside the turning lane of Villeneuve and the islands of km 109.6 |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/bridges.gd -- 106.78 107.63` | no gap between the road and the railings of these bridges |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/guardrails.gd -- 4.46R 4.58L 4.9R 5.65L 7.24L 7.91R 8.04L 57.5L 68.2R` | the Rondeau bridge and ramps, the A480 median and the guardrails above drops stop a car crossing the tested edge |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/waterfalls.gd` | the waterfalls lie on the rock, are seen and heard from the road, freeze in winter |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/ski_lifts.gd` | the ski lifts stand on the ground, their cables clear it, they are seen from the road and run when they should; the gondola of Le Prorel has its colours |
| `GAME_TEST=1 TRAFFIC=1 SEASON=2 HOUR=9 Godot HEADLESS --script res://tests/buses.gd` | the timetables are in order; a bus comes on time in each direction, halts in front of the post, waits and leaves; what is said to a player at the stop |
| `GAME_TEST=1 TRAFFIC=0 SEASON=0 Godot HEADLESS --script res://tests/gardens.gd` | the garden trees replace the right ones, nothing grows on the road, winter hides the flowers, the electronic board tells the season |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/ski_runs.gd` | the ski runs lie on the ground and are groomed; skiers and snow groomers are there when they should |
| `GAME_TEST=1 TRAFFIC=1 Godot HEADLESS --script res://tests/microlight.gd` | how the microlight flies, lands, leaves again and meets a slope; the car is found where it was left, even from afar; a jump on the map or a second player ends the flight |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=2 HOUR=11 Godot HEADLESS --script res://tests/passers_by.gd` | how many people are in the streets, on the pavements and on the ground; umbrellas, winter clothes |
| `GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 HOUR=11 Godot HEADLESS --script res://tests/people_and_cars.gd` | they run out of the way of a car, wait before crossing, and the traffic lets them cross |
| `GAME_TEST=1 TRAFFIC=2 CAR=0 Godot HEADLESS --script res://tests/impacts.gd -- 92` | seven collisions with the traffic (`CAR`: 0 to 5) |
| `GAME_TEST=1 TRAFFIC=2 Godot HEADLESS --script res://tests/horn.gd -- 92` | horn and alarm of oncoming cars |
| `GAME_TEST=1 TRAFFIC=0 DAMAGE=2 FUEL=1 Godot HEADLESS --script res://tests/damage.gd` | crashes at several speeds, what each setting leaves of them, tired engine, breakdown alone, together and in a race |
| `GAME_TEST=1 TRAFFIC=0 FUEL=1 Godot HEADLESS --script res://tests/logbook.gd` | the logbook: what is counted, when a trip ends, its file read again (damaged ones included), its pages |
| `GAME_TEST=1 TRAFFIC=2 Godot HEADLESS --script res://tests/fuel_delivery.gd` | out of fuel: the breakdown lorry brings a jerrycan; what happens with two players |
| `GAME_TEST=1 TRAFFIC=2 FUEL=1 Godot HEADLESS --script res://tests/towing.gd` | the breakdown lorry, from the call to the way out of the garage |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/garages.gd -- 0,1,2` | these garages (0 to 10): on the ground, nothing in the way, a car gets out in both directions. With `measure` after the numbers, it prints what `garages.json` must hold |
| `GAME_TEST=1 FUEL=2 Godot HEADLESS --script res://tests/fuel.gd` | the filling stations, out of fuel |
| `GAME_TEST=1 SEASON=2 TRAFFIC=0 Godot HEADLESS --script res://tests/snow.gd` | snow along the route, braking compared with summer |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/weather.gd` | overcast sky, rain, wet road and braking, puddles, fog, snowfall, shelters, weather that varies on the way |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/storm.gd` | lightning, thunder that comes later, pause, gentle flashes |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/windscreen.gd` | drops on the windscreen, wipers of the six cars, tunnel, inside and outside |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/live_weather.gd` | real weather and real time, from a small local server; nothing goes out |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/radio.gd` | car radio: buttons shared with driving, stations, the player's own music, tunnels (needs `assets/radio/`) |
| `GAME_TEST=1 TRAFFIC=2 FUEL=1 Godot HEADLESS --script res://tests/two_players.gd` | controls, distance and return of two players |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/half_screen_texts.gd` | in split screen, the longest texts fit in each half and cover nothing, in every language |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/two_players_road.gd -- 76.4 1.4 60` | two automatic drivers 1.4 km apart for a minute |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/race.gd -- lautaret 2 5 0.5` | a race: level, opponents, pace of the player (more settings at the top of the script) |
| `GAME_TEST=1 TRAFFIC=0 Godot HEADLESS --script res://tests/close_opponents.gd -- fast` | opponents who are always close: a player quicker than them (`fast`), who then stops for a while, or slower (`slow`) |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/clear_road.gd -- 98 115.5` | nothing solid stands on the road between two kilometres; for every stretch whose scenery was built again |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/starting_grid.gd` | start of a race on an open road: no car in the grid, no early gear change |
| `GAME_TEST=1 TRAFFIC=2 FUEL=1 PART=alone Godot HEADLESS --script res://tests/race_menu.gd` | a race from the menu to the standings (`PART=two`: two players) |
| `GAME_TEST=1 TRAFFIC=0 PART=clock Godot HEADLESS --script res://tests/race_kinds.gd` | the two other kinds of race: elimination (`PART=elimination`, `PART=out`), against the clock (`PART=clock`), with two players (`PART=two`), and where the checkpoints of every race stand (`PART=places`) |
| `GAME_TEST=1 TRAFFIC=2 Godot HEADLESS --script res://tests/assisted_driving.gd -- 57 1 120` | assisted driving for two minutes |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/menus.gd -- -` | every page of the menus, with the keyboard then a gamepad |
| `GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 HOUR=9 Godot HEADLESS --script res://tests/departure.gd` | Grenoble street details, priority at the first junction, the opening film, skipping it, continuing a saved game, and the films of the other departures |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/chalet.gd` | the chalet: nothing in the way, the plants around it on their ground, a car drives up from the village, the film of the arrival, skipping it, and the way back down. With `-- measure`, it writes `chalet.json` and `chalet_plants.bin` again |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/voyage.gd` | the journey to the chalet: its page, the stages, its file read again (damaged ones included), a jump or a race that sets it aside, taking it up again with the same car, season, hour and tank, and the arrival |
| `GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot HEADLESS --script res://tests/family_photos.gd` | the pictures on the way to the chalet: what is announced, the scene on the dam, the menu, a second player or a jump in the middle of it, the picture in front of the chalet, the notebook, and the journey read again when the game starts |
| `GAME_TEST=1 Godot HEADLESS --script res://tests/camera.gd -- -` | the four views, the free camera |

## With a window

`GAME_TEST=1 Godot --path godot --resolution 1280x720 --script … -- FOLDER` saves pictures into FOLDER, which must exist, for `menus.gd`,
`camera.gd`, `time_of_day.gd`, `two_players.gd`, `race_menu.gd`, `race_kinds.gd`, `fuel.gd`, `looks.gd`, `steering_wheel.gd`, `horn.gd` (after the kilometre: `92 FOLDER`),
`radio.gd`, `photos.gd` (followed by kilometres, `63.3 88.9i`; `i` for the inside view) and `cockpit.gd` (followed by `coupe,truck 92 ahead,left`).
`thumbnails.gd` makes the pictures of the garage again, at 1160x632, in `godot/images/cars/`.

`fluidity.gd` checks nothing either: it times the picture, with nothing else running. `-- places 2.5,48,107` says for each place what the graphics card and
the processor take; `-- drive 94 20` drives for twenty seconds and lists the pictures that came late, with what happened then. Settings may follow
(`shadows=0 smoothing=1`), and `SCREEN=2560x1600` draws as many dots as another screen. It needs `--disable-vsync`.

`time_of_day.gd` only passes with a window: it measures the brightness of the picture and the shadow of the mountains.

`GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/sounds.gd -- FILE.wav` checks nothing: it records twenty
seconds of driving, in real time.

## On Windows

`tools/test.sh` is for a Mac, but each command above works on Windows with the Windows program of Godot: that is how to check what differs there, above all the
files (`packs.gd`, `saved_settings.gd`, `first_start.gd`). Windows refuses to replace or remove a file that someone is reading: go through
`settings/safe_file.gd`, which waits for it. Wine can stand in for a Windows computer for these three.

The picture is drawn with Vulkan there. Pictures taken with `--rendering-driver vulkan` on a Mac show most of what may differ, but not the values that are not
numbers: for these, take them on Linux, where a software Vulkan (Mesa's lavapipe) is enough. They show as black squares or as a white glow that fills the screen. Set
`rendering/textures/default_filters/anisotropic_filtering_level` to 0 in an `override.cfg` first: lavapipe itself fails on things without texture coordinates.

## Variables

`TRAFFIC` (0 none to 3 heavy), `PASSERS_BY` (0 none to 3 many), `CAR` (0 to 5), `FUEL` (0 never, 1 as in real life, 2 and 3 faster), `SEASON` (0 summer, 1 autumn, 2 winter),
`SNOW` (0 to 4, the snow line in winter), `WEATHER` (0 clear, 1 a few clouds, 2 overcast, 3 rain, 4 heavy rain, 5 thunderstorm, 6 snowfall, 7 fog, 8 varies on
the way, 9 real weather, which tests never ask for), `NOW` (seconds since 1970, instead of the present moment), `HOUR`, `MOON`, `GAME_LANGUAGE=fr`, and `PACKS=FOLDER
PACKS_ADDRESS=http://127.0.0.1:PORT/manifest.json` to read the packs of a server on this computer.

## Writing one

A test extends `godot/tests/support/game_test.gd` and writes `run()`, which calls one function per theme. The base opens the game
(`open_world`), waits (`wait_for_scenery`, `seconds`, `happens_within`), notes the checks (`verify`), takes the pictures (`photo`) and leaves
with the right exit code. The other files of `support/` are the gestures of a simulated player (`gestures`), a simple autopilot (`autopilot`), a
small web server, the time taken by the frames, and the count of the errors in the scripts.

A test is read before `Settings` and `Packs` exist: load the scripts of the game inside the functions, with `load("res://src/…")`. Then add its
line to the table of `tools/test.sh`, and to the one above.
