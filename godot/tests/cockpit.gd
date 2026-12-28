extends "res://tests/support/game_test.gd"
## Inside view of each car, while driving: screenshots, and checks that need no picture.
## GAME_TEST=1 Godot --path godot --resolution 1440x900 --script res://tests/cockpit.gd -- FOLDER [cars] [km] [views]
## [km/h]
## views: ahead, left, right, down, back, up (separated by commas). HOUR and SEASON choose the moment. FOLDER "-": no
## screenshots.

## Rotation of the view: yaw and height (rad).
const LOOKS := {ahead = Vector2.ZERO, left = Vector2(0.75, -0.1), right = Vector2(-0.75, -0.18), down = Vector2(-0.05, -0.6), back = Vector2(-2.5, -0.1),
	up = Vector2(0.0, 0.45)}

var camera: Camera3D
var car: RigidBody3D


func run() -> void:
	folder = picture_folder()
	var km := float(argument(2, "92"))
	open_world(km)
	camera = world.camera
	car = world.car
	await wait_for_scenery()
	for key in argument(1, "concept,v12,coupe,hatchback,offroad,truck").split(","):
		await _get_into(key, km)
		if car._cockpit == null:
			continue
		await _drive(float(argument(4, "60")) / 3.6)
		await _look_around(key)
		await _get_out()


func _get_into(key: String, km: float) -> void:
	car.change_to(load("res://src/car/garage.gd").index_of(key))
	camera.view = camera.View.INTERIOR
	camera.review()
	world.placement.go_to(km)
	await wait_for_scenery()
	verify("%s: the cockpit is shown" % key, car._cockpit != null and car._cockpit.visible)


func _drive(speed: float) -> void:
	car.keyboard = false
	car.linear_velocity = car.global_basis.z * speed
	car.gas = 0.45
	await frames(45)
	var cockpit: Node3D = car._cockpit
	verify("the gauges follow the car", cockpit._gauges != null and cockpit._gauges._kmh > 5.0)
	verify("steering wheel and mirrors in place", cockpit.steering_wheel != null and cockpit._mirrors != null)
	var trip_expected: bool = car.spec.key == "truck"  # the only one whose dashboard does not show it
	verify("the screen does not repeat what the dashboard says",
		not world.get_node("Hud/Speed").visible and world.get_node("Hud/Trip").visible == trip_expected)


func _look_around(key: String) -> void:
	for look in argument(3, "ahead").split(","):
		camera._orbit = LOOKS[look]
		for i in 4:
			camera._rest = 0.0  # otherwise it would come back to the front
			await process_frame
		if has_window():
			await RenderingServer.frame_post_draw
		save_picture("%s_%s" % [key, look])
	camera._orbit = Vector2.ZERO


func _get_out() -> void:
	camera.view = camera.View.EXTERIOR
	await frames(3)
	verify("from outside, it no longer costs anything", not car._cockpit.visible and car._cockpit._mirrors == null)
	car.keyboard = true
