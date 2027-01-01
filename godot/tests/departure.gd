extends "res://tests/support/game_test.gd"
## The first drive, the skip controls, the return to Grenoble from a saved position, and the films of the other departures.
## GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 Godot --headless --path godot --fixed-fps 60 --script res://tests/departure.gd

var menu: Node


func run() -> void:
	folder = picture_folder()
	open_world(0.078, true)
	menu = world.menu
	await wait_for_scenery()
	var start: Vector3 = world.world_position()
	verify("start centred beyond the crossing", start.distance_to(world.points[13]) < 0.3)
	_check_street()
	_check_turn()
	await _leave_for_the_chalet()
	verify("Enter twice starts the film", menu.departure != null and not world.players[0].hud.visible)
	var previous: Vector3 = world.camera.position
	await seconds(2.0)
	verify("aerial tracking shot", world.camera.position.y > world.car.position.y + 65 and world.camera.position.distance_to(previous) > 5)
	await photo("grenoble")
	await seconds(9.0)
	verify("closer to the street", world.camera.position.y < world.car.position.y + 24)
	await photo("street")
	await seconds(11.0)
	verify("the camera reaches the car", world.camera.position.distance_to(world.car.position) < 9.0)
	await photo("title")
	await seconds(8.0)
	verify("the car stayed parked", paused and start.distance_to(world.world_position()) < 0.05)
	verify("the film finishes on its own", await happens_within(5.0, func() -> bool: return menu.departure == null))
	_driving()
	await photo("driving")
	await _skip()
	await _saved_game()
	await _other_departures()


func _check_street() -> void:
	var city: Node = world.scenery.find_child("Grenoble", true, false)
	verify("town details loaded", city != null)
	var fronts := 0
	var signs := 0
	for district: Node in world.scenery.find_children("Grenoble", "Node3D", true, false):
		for child in district.get_children():
			if child is MultiMeshInstance3D:
				fronts += child.multimesh.instance_count
			if child is MeshInstance3D and child.mesh is TextMesh:
				signs += 1
	verify("shopfronts and balconies, %d details, %d signs" % [fronts, signs], fronts > 1000 and signs > 10)


func _check_turn() -> void:
	var traffic: Node = world.traffic
	var turns: RefCounted = traffic._turns
	var random := RandomNumberGenerator.new()
	var car: Node = load("res://src/road/traffic_car.gd").new(4, random)
	car.lane = 1
	car.s = turns._grenoble.stop_at - 15.0
	verify("clear junction at the start", not traffic._may_appear(0, 138.0) and not traffic._may_appear(1, car.s))
	var approaching: Vector2 = turns.limits(car, random, [[0, 116.0, 9.0]])
	var gone: Vector2 = turns.limits(car, random, [[0, 159.0, 9.0]])
	verify("the left turn gives way to cars leaving Grenoble", approaching.y > 0.0 and approaching.y < 15.0)
	verify("the left turn opens again", is_inf(gone.y))
	car.free()


func _driving() -> void:
	verify("controls and display returned", not paused and not menu.is_open and not menu.at_home and world.players[0].hud.visible)
	verify("traffic and pedestrians pause with the game", world.traffic.process_mode == Node.PROCESS_MODE_PAUSABLE and world.passers_by.process_mode == Node.PROCESS_MODE_PAUSABLE)
	verify("camera in driving position", world.car.position.distance_to(world.camera.position) < 12.0 and not world.camera.home)


## From the home screen, through the page of the journey.
func _leave_for_the_chalet() -> void:
	await gestures.tap_key(KEY_ENTER)
	await frames(4)
	await gestures.tap_key(KEY_ENTER)


## As if no journey were under way.
func _home() -> void:
	world.voyage.forget()
	menu.at_home = true
	menu.open("pause")
	await frames(5)


func _skip() -> void:
	await _home()
	await gestures.tap_button(JOY_BUTTON_A)
	await frames(4)
	await gestures.tap_button(JOY_BUTTON_A)
	verify("controller starts the film", menu.departure != null)
	await gestures.tap_button(JOY_BUTTON_B)
	_driving()
	await _home()
	await _leave_for_the_chalet()
	await gestures.tap_key(KEY_ESCAPE)
	_driving()
	await _home()
	await _leave_for_the_chalet()
	await frames(4)
	await gestures.click(menu.departure._skip.get_global_rect().get_center())
	_driving()


func _saved_game() -> void:
	settings.last_position = [world.points[250], Vector3.FORWARD, 2.4, "Grenoble"]
	world.placement.go_to(1.5)
	await wait_for_scenery()
	await _home()
	await gestures.tap_key(KEY_ENTER)
	verify("Continue never plays the film", not menu.is_open and menu.departure == null and world.players[0].km() > 1.4)
	await _home()
	await gestures.tap_key(KEY_DOWN)
	await _leave_for_the_chalet()
	await wait_for_scenery()
	verify("explicit new departure returns to the café", menu.departure != null and absf(world.players[0].km() - 0.078) < 0.005)
	await gestures.tap_key(KEY_ENTER)
	_driving()


## The foot of the Lautaret has a film of its own; any other place, a short one.
func _other_departures() -> void:
	await _film_from(80.88, "Villar-d'Arêne   →   Serre Chevalier", 28.0)
	await _film_from(35.5, "Les Roberts   →   Briançon", 12.0)


func _film_from(km: float, title: String, length: float) -> void:
	await _home()
	menu.depart(km)
	await wait_for_scenery()
	var film: Control = menu.departure
	verify("film from km %.2f: %s" % [world.players[0].km(), film.story.goal], absf(world.players[0].km() - km) < 0.01 and film.story.goal == title)
	var lowest := INF
	var closest := INF
	var behind := 0
	while is_instance_valid(film) and film.elapsed < length - 0.2:
		await physics_frame
		var eye: Vector3 = world.camera.global_position
		lowest = minf(lowest, eye.y + world.offset.y - _ground_under(eye))
		closest = minf(closest, eye.distance_to(world.car.global_position))
		behind = maxi(behind, world.traffic.traffic_cars.filter(_is_right_behind).size())
	verify("the camera stays above the ground (%.1f m) and off the car (%.1f m)" % [lowest, closest], lowest > 0.35 and closest > 3.0)
	verify("nobody waits behind the car", behind == 0)
	verify("then one drives", await happens_within(2.0, func() -> bool: return menu.departure == null))
	_driving()


func _is_right_behind(car: Node3D) -> bool:
	var there: Vector3 = world.car.global_transform.affine_inverse() * car.global_position
	return car.lane == 0 and there.z < 0.0 and there.z > -60.0


func _ground_under(eye: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 60.0, eye + Vector3.DOWN * 200.0, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y + world.offset.y if not hit.is_empty() else -INF
