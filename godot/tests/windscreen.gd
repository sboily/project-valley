extends "res://tests/support/game_test.gd"
## The rain on the windscreen, seen from the driver's seat, and the wipers that start and stop by themselves.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/windscreen.gd

const VILLAGE := 100.6  ## a straight stretch in the open (km)
const TUNNEL := 55.36  ## the middle of the Tunnel des Commères (km)
const CLEAR := 0  ## in Settings.WEATHERS
const LIGHT_RAIN := 3
const HEAVY_RAIN := 4
const CARS := ["concept", "v12", "coupe", "hatchback", "offroad", "truck"]

var car: RigidBody3D
var strokes := 0  ## counted since the last question


func run() -> void:
	settings._values.weather = CLEAR
	open_world(VILLAGE)
	car = world.car
	car.keyboard = false
	car.wiped.connect(func(_haste: float) -> void: strokes += 1)
	settings.adjust("view", world.camera.View.INTERIOR)
	await wait_for_scenery()
	await _check_dry_weather()
	await _check_the_rain()
	await _check_the_shelters()
	await _check_the_outside_view()
	await _check_the_cars()


func _glass() -> Node3D:
	return car._cockpit.windscreen


func _choose(which: int) -> void:
	settings.adjust("weather", which)
	world.weather.now = world.weather.at(world.players[0].km())
	world.weather.settle()
	await seconds(4.0)


## Strokes of the wipers in ten seconds, one there and one back, at this speed (m/s).
func _strokes_at(speed: float) -> int:
	strokes = 0
	for k in 600:
		car.linear_velocity = car.global_basis.z * speed  # held there, on a car that does not move
		await process_frame
	return strokes


func _hold_still() -> void:
	world.placement.go_to(VILLAGE)
	await wait_for_scenery()
	await seconds(1.0)


# ------------------------------------------------------------------ rain and shelters

func _check_dry_weather() -> void:
	await seconds(12.0)
	verify("dry weather: nothing on the glass, wipers at rest", not _glass()._glass.visible and strokes == 0 and _glass().turn == 0.0)


func _check_the_rain() -> void:
	await _choose(LIGHT_RAIN)
	verify("light rain: drops on the glass", _glass()._glass.visible and _glass()._wet == 1.0)
	var few := await _strokes_at(0.0)
	await _choose(HEAVY_RAIN)
	var many := await _strokes_at(0.0)
	verify("the wipers go by themselves, more in a downpour (%d strokes, %d)" % [few, many], few >= 2 and many > few)
	var received: float = _glass()._fallen
	await seconds(2.0)
	var parked: float = _glass()._fallen - received
	verify("they clean the glass as they pass", _glass()._fallen - _glass()._wiped[0] < 4.0)
	var fast := await _strokes_at(25.0)
	received = _glass()._fallen
	for k in 120:
		car.linear_velocity = car.global_basis.z * 25.0
		await process_frame
	verify("the faster, the more rain on the glass (%.1f, %.1f)" % [parked, _glass()._fallen - received], _glass()._fallen - received > parked * 1.5)
	verify("and the faster the wipers (%d strokes)" % fast, fast > many)
	await _hold_still()


func _check_the_shelters() -> void:
	world.placement.go_to(TUNNEL)
	await wait_for_scenery()
	await seconds(6.0)
	strokes = 0
	var received: float = _glass()._fallen
	await seconds(12.0)
	verify("in a tunnel: no more drops, wipers at rest", _glass()._fallen - received < 0.3 and strokes <= 2 and _glass().turn == 0.0)
	verify("those that are left dry little by little (%.2f)" % _glass()._wet, _glass()._wet < 0.95 and _glass()._wet > 0.3)
	await seconds(70.0)
	verify("then nothing is left", not _glass()._glass.visible)
	await _hold_still()
	await seconds(3.0)
	verify("out of it, they start again", _glass()._glass.visible)


func _check_the_outside_view() -> void:
	settings.adjust("view", world.camera.View.EXTERIOR)
	await frames(3)
	strokes = 0
	await seconds(4.0)
	verify("from outside, it no longer costs anything", not _glass().is_visible_in_tree() and not _glass().is_processing() and strokes == 0)
	settings.adjust("view", world.camera.View.INTERIOR)
	await frames(3)
	verify("back at the wheel, the glass is already wet", _glass()._glass.visible and _glass()._wet == 1.0)


# ------------------------------------------------------------------ the cars

func _check_the_cars() -> void:
	for key: String in CARS:
		car.change_to(load("res://src/car/garage.gd").index_of(key))
		world.camera.review()
		await frames(5)
		var glass := _glass()
		var shape: RefCounted = glass._shape
		var foot: Vector3 = shape.point(0.0, 0.0)
		var roof: Vector3 = shape.point(0.0, 1.0)
		verify("%s: a sloping glass %.2f m high" % [key, shape.height], roof.y > foot.y + 0.15 and foot.z > roof.z and shape.height > 0.35)
		verify("%s: its wipers stay on the glass" % key, shape.wipers.all(_stays_on.bind(shape)))
		verify("%s: those of the model have made room for them" % key, _fixed_wipers(shape) == 0)
		strokes = 0
		await seconds(3.0)
		verify("%s: they move" % key, strokes > 0)


## The tip of the blade, all along its sweep, between the pillars and below the roof.
func _stays_on(wiper: Array, shape: RefCounted) -> bool:
	for share in 11:
		var angle := deg_to_rad(lerpf(wiper[1], wiper[2], share / 10.0))
		var tip: Vector2 = wiper[0] + Vector2(cos(angle), sin(angle)) * wiper[3].y
		if tip.y > shape.height or absf(tip.x) > shape.pillar[0].x:
			return false
	return true


## Triangles of the wipers that the model has at the foot of the glass.
func _fixed_wipers(shape: RefCounted) -> int:
	var count := 0
	for part: MeshInstance3D in car._cockpit.find_children("outside", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for k in range(0, corners.size(), 3):
				count += int(_glass()._is_wiper(arrays[Mesh.ARRAY_VERTEX][corners[k]], shape))
	return count
