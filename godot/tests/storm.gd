extends "res://tests/support/game_test.gd"
## Lightning, and the thunder that comes after it.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/storm.gd

const VILLAGE := 100.6  ## (km)
const TUNNEL := 55.36  ## the middle of the Tunnel des Commères (km)
const LA_GRAVE := 77.5  ## (km)
const HEAVY_RAIN := 4  ## in Settings.WEATHERS
const STORM := 5
const CHANGING := 8
const WINTER := 2  ## in Settings.SEASONS
const SOUND := 340.0  ## (m/s)

var storm: Node3D
var heard: Array[float] = []  ## distance of the lightning whose thunder has come (m)


func run() -> void:
	settings._values.weather = HEAVY_RAIN
	open_world(VILLAGE)
	storm = world.weather.storm
	storm.thunder.connect(func(distance: float) -> void: heard.append(distance))
	await wait_for_scenery()
	await _check_other_weathers()
	await _check_the_lightning()
	await _check_the_thunder()
	await _check_the_eyes()
	await _check_a_pause()
	_check_along_the_road()


func _strike(distance: float) -> void:
	storm._wait = 1000.0  # no other one
	storm._coming.clear()
	heard.clear()
	storm.strike(0.0, distance)


func _check_other_weathers() -> void:
	await seconds(40.0)
	verify("no lightning in a mere downpour", storm._age == INF and storm.light == 0.0)


func _check_the_lightning() -> void:
	settings.adjust("weather", STORM)
	verify("in a storm, lightning strikes before long", await happens_within(45.0, func() -> bool: return storm.light > 0.3))
	verify("a bolt shows", storm._bolt.visible and storm._bolt.mesh.get_faces().size() > 900)
	verify("the sky lights up", world.day_cycle._sky.get_shader_parameter("flash").w > 0.05)
	await seconds(1.2)
	verify("and goes dark again", storm.light == 0.0 and not storm._bolt.visible and world.day_cycle._sky.get_shader_parameter("flash").w == 0.0)
	var struck := [0]
	var before := [storm._age]
	await happens_within(60.0, func() -> bool:
		struck[0] += int(storm._age < before[0])
		before[0] = storm._age
		return false)
	verify("a few flashes a minute (%d)" % struck[0], struck[0] >= 4 and struck[0] <= 17)


func _check_the_thunder() -> void:
	for distance: float in [700.0, 3400.0]:
		_strike(distance)
		var wait := distance / SOUND
		var early := await happens_within(wait - 0.1, func() -> bool: return heard.size() > 0)
		var there := await happens_within(0.3, func() -> bool: return heard == [distance])
		verify("lightning %d m away: thunder %.1f s later" % [distance, wait], there and not early)
		var sounds: Node = world.players[0].sounds
		var clap: AudioStreamPlayer = sounds._thunder[-1]
		verify("it is heard: %s" % clap.stream.resource_path.get_file(), clap.playing and clap.stream.resource_path.contains("near") == (distance < 1500.0))
	var loud: Array[float] = []
	for distance: float in [500.0, 7000.0]:
		storm.thunder.emit(distance)
		loud.append(world.players[0].sounds._thunder[-1].volume_linear)
	verify("the further, the fainter (%.2f, %.2f)" % loud, loud[0] > loud[1] * 1.8)
	world.placement.go_to(TUNNEL)
	await wait_for_scenery()
	await seconds(1.0)
	storm.thunder.emit(500.0)
	verify("hushed in a tunnel", world.players[0].sounds._thunder[-1].volume_linear < loud[0] * 0.4)


## Bright flashes in quick succession are dangerous for some people: never more than three in one second.
func _check_the_eyes() -> void:
	var gentle := true
	for k in 300:
		_strike(2000.0)
		gentle = gentle and storm._strokes.size() <= 3 and storm._strokes[0].x == 0.0
	verify("never more than three flashes in a second", gentle and storm.BETWEEN.x > 1.0 + storm.LASTING)


func _check_a_pause() -> void:
	_strike(500.0)
	await frames(2)
	paused = true
	await seconds(3.0)
	verify("in a pause, the light goes out and the thunder waits", storm.light == 0.0 and heard.is_empty())
	paused = false
	verify("it comes afterwards", await happens_within(2.0, func() -> bool: return heard == [500.0]))


func _check_along_the_road() -> void:
	settings.adjust("weather", CHANGING)
	verify("the weather that varies: a storm in La Grave", world.weather.at(LA_GRAVE).storm > 0.8 and world.weather.at(VILLAGE).storm == 0.0)
	settings.adjust("season", WINTER)
	verify("but not in winter", world.weather.at(LA_GRAVE).storm == 0.0)
