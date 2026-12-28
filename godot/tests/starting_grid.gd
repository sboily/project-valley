extends "res://tests/support/game_test.gd"
## The start of a race between two players, on an open road and with the manual gearbox: nobody drives into the grid, the
## paddles pulled too early do nothing, and each player reads the names of the racers in their own picture.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/starting_grid.gd

const EARLY_REQUESTS := 3
const FIRST_SECONDS := 3.0  ## after the green light

var race: Node


func run() -> void:
	settings._values.merge({traffic = 3, race_traffic = true, gearbox = 1, gearbox2 = 1, opponents = 5}, true)
	open_world(99.0)
	race = world.race
	await wait_for_scenery()
	world.play_together(true)
	await frames(2)
	await wait_for_scenery()
	world.menu.start_race("monetier")
	await wait_for_scenery()
	await _wait_for_the_countdown()
	_check_the_names()
	await _change_gears_too_early()
	await _go()


func _wait_for_the_countdown() -> void:
	verify("the countdown starts", await happens_within(20.0, func() -> bool: return race.state == race.COUNTDOWN))
	verify("%d racers on the grid" % race.racers.size(), race.racers.size() == 7)
	await seconds(1.0)
	verify("the road is open: %d other cars" % world.traffic.traffic_cars.size(), not world.traffic.traffic_cars.is_empty())


func _check_the_names() -> void:
	var overlays: Array[Node] = world.find_children("*", "RaceOverlay", true, false)
	verify("each half of the screen shows the race", overlays.size() == 2)
	for overlay: Variant in overlays:
		var half: Viewport = overlay.get_viewport()
		var from_their_eyes: float = half.get_camera_3d().global_position.distance_to(overlay.player.camera.global_position)
		verify("player %d reads the names from their own camera, in their half" % (overlay.player.seat + 1), half != root and from_their_eyes < 0.5)


func _change_gears_too_early() -> void:
	var action: String = settings.controls.action("gear_up", 0)
	for i in EARLY_REQUESTS:
		Input.action_press(action)
		await seconds(0.1)
		Input.action_release(action)
		await seconds(0.1)
	verify("still waiting for the green light", race.state == race.COUNTDOWN)


func _go() -> void:
	verify("the start is given", await happens_within(10.0, func() -> bool: return race.state == race.RACING))
	await seconds(1.0)
	verify("the gears asked for on the grid are forgotten: first gear", world.players[0].car.drivetrain.gear == 1)
	await happens_within(10.0, func() -> bool: return race.stopwatch > FIRST_SECONDS)
	verify("no accident on the grid", not world.traffic.traffic_cars.any(func(car: Variant) -> bool: return car.has_crashed()))
