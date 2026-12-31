extends "res://tests/support/game_test.gd"
## Plays with two players: menu, gamepads and keyboard of each one, driving, distance and countdown, traffic, back to
## one player.
## GAME_TEST=1 TRAFFIC=2 FUEL=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/two_players.gd [-- FOLDER: screenshots, with a window]

const FIRST := Gestures.GAMEPAD  ## the two simulated gamepads
const SECOND := Gestures.SECOND_GAMEPAD
const MOVES := 2.0  ## faster than this, a car answers to the control (m/s)
const STANDS := 0.3  ## slower than this, it does not
const KM := 92.0
const TOO_FAR := 2.6  ## from player 1: the countdown starts (km)

var menu: Node
var devices: Node


func run() -> void:
	folder = picture_folder()
	open_world(KM)
	menu = world.menu
	devices = settings.devices
	await frames(5)
	await wait_for_scenery()
	devices.simulated_ones.append(SECOND)
	await _start_from_the_menu()
	await _drive_with_each_device()
	await _swap_and_unplug()
	await _look_around()
	await _bump_into_each_other()
	await _use_their_own_gauge_and_horn()
	await _drive_far_apart()
	await _start_and_stop_the_countdown()
	await _let_the_countdown_end()
	await _come_back_on_the_road()
	await _jump_on_the_map()
	await _refuel_player_2()
	await _change_car_of_player_2()
	await _go_back_to_one_player()


# ------------------------------------------------------------------ helpers

func _car(seat: int) -> Variant:
	return world.players[seat].car


## Between the two cars (m).
func _distance() -> float:
	return _car(0).global_position.distance_to(_car(1).global_position)


func _speeds() -> Vector2:
	return Vector2(_car(0).linear_velocity.length(), _car(1).linear_velocity.length())


func _put_at(seat: int, km: float) -> void:
	world.placement.park(world.players[seat], world.placement.on_route(point_at(km)))
	_car(seat).freeze = not world.ground_ready(world.players[seat])


func _stop_both() -> void:
	for seat in 2:
		_car(seat).hold_still()


## Speed of each car after holding a control for a second, both starting from a standstill.
func _speeds_after(press: Callable, release: Callable) -> Vector2:
	_stop_both()
	await frames(4)
	await press.call()
	await frames(60)
	var speeds := _speeds()
	await release.call()
	_stop_both()
	await frames(30)
	return speeds


func _speeds_after_trigger(gamepad: int) -> Vector2:
	return await _speeds_after(gestures.move_axis.bind(JOY_AXIS_TRIGGER_RIGHT, 1.0, gamepad), gestures.move_axis.bind(JOY_AXIS_TRIGGER_RIGHT, 0.0, gamepad))


func _speeds_after_key(key: Key) -> Vector2:
	return await _speeds_after(gestures.hold_key.bind(key), gestures.release_key.bind(key))


func _only_first_moves(speeds: Vector2) -> bool:
	return speeds.x > MOVES and speeds.y < STANDS


func _only_second_moves(speeds: Vector2) -> bool:
	return speeds.y > MOVES and speeds.x < STANDS


# ------------------------------------------------------------------ menu and controls

func _start_from_the_menu() -> void:
	var here: Vector3 = world.world_position()
	menu.open("pause")
	await photo("pause_one")
	menu.show_page("two_players")
	await photo("page_two")
	verify("two gamepads: one each, the keyboard for player 1",
		settings.controls.device_label(0) == "Gamepad or Keyboard" and settings.controls.device_label(1) == "Gamepad")
	await gestures.hold_button(JOY_BUTTON_X, SECOND)
	await photo("page_two_button")
	menu.page.find_child("start", true, false).pressed.emit()
	await frames(20)
	await wait_for_scenery()
	verify("two players, two pictures, the whole screen no longer draws the scenery",
		world.players.size() == 2 and world.split_screen.views.size() == 2 and root.disable_3d)
	var moved: float = world.world_position().distance_to(here)
	verify("player 1 did not move (%.1f m), player 2 is lined up behind (%.1f m)" % [moved, _distance()], moved < 1.0 and _is_lined_up())
	await photo("two")


## One car right behind the other.
func _is_lined_up() -> bool:
	return _distance() > 6.0 and _distance() < 12.0


func _drive_with_each_device() -> void:
	var speeds := await _speeds_after_trigger(FIRST)
	verify("gamepad 1: only player 1 moves (%.1f and %.1f m/s)" % [speeds.x, speeds.y], _only_first_moves(speeds))
	_put_at(0, 92.1)
	await frames(10)
	speeds = await _speeds_after_trigger(SECOND)
	verify("gamepad 2: only player 2 moves (%.1f and %.1f m/s)" % [speeds.x, speeds.y], _only_second_moves(speeds))
	speeds = await _speeds_after_key(KEY_UP)
	verify("keyboard: only player 1 moves (%.1f and %.1f m/s)" % [speeds.x, speeds.y], _only_first_moves(speeds))


func _swap_and_unplug() -> void:
	devices.plug(FIRST, false)
	var speeds := await _speeds_after_key(KEY_W)
	verify("gamepad 1 disconnected: player 1 keeps the keyboard (%.1f and %.1f m/s)" % [speeds.x, speeds.y],
		_only_first_moves(speeds) and settings.controls.device_label(0) == "Keyboard")
	settings.swap()
	speeds = await _speeds_after_trigger(SECOND)
	verify("controls swapped: the remaining gamepad drives player 1 (%.1f and %.1f m/s)" % [speeds.x, speeds.y],
		_only_first_moves(speeds) and settings.controls.device_label(1) == "Keyboard")
	devices.plug(SECOND, false)
	var arrows := await _speeds_after_key(KEY_UP)
	var letters := await _speeds_after_key(KEY_W)
	verify("without a gamepad: arrows for player 2, W for player 1 (%.1f %.1f, %.1f %.1f m/s)" % [arrows.x, arrows.y, letters.x, letters.y],
		_only_second_moves(arrows) and _only_first_moves(letters))
	settings.swap()
	devices.plug(SECOND, true)
	devices.plug(FIRST, true)
	verify("once connected again, each one comes back", devices._held[0] == [FIRST] and devices._held[1] == [SECOND])


func _look_around() -> void:
	var first: Node3D = world.players[0].camera
	await gestures.tap_button(JOY_BUTTON_Y, SECOND)
	verify("Y on gamepad 2: only player 2's view changes",
		first.view == first.View.EXTERIOR and world.players[1].camera.view != first.View.EXTERIOR)
	await frames(20)
	await photo("view_of_player_2")
	var angle := func() -> float: return first.global_basis.z.angle_to(_car(0).global_basis.z)
	var before: float = angle.call()
	await gestures.move_axis(JOY_AXIS_RIGHT_X, 1.0, SECOND)
	await frames(60)
	verify("player 2's right stick does not turn player 1's camera", absf(angle.call() - before) < 0.05)
	await gestures.move_axis(JOY_AXIS_RIGHT_X, 0.0, SECOND)


# ------------------------------------------------------------------ driving together

func _bump_into_each_other() -> void:
	_put_at(0, 92.1)
	_put_at(1, 92.085)
	await frames(20)
	_car(1).launch_at(12.0)
	var before: Vector3 = _car(0).global_position
	await frames(180)
	var pushed: float = _car(0).global_position.distance_to(before)
	verify("player 2 pushes player 1 (%.1f m)" % pushed, pushed > 0.5)
	verify("neither went under the road nor on the roof", world.players.all(func(player: Node) -> bool:
		return player.car.global_basis.y.y > 0.8 and player.world_position().y > world.points[player.index].y - 1.0))


func _use_their_own_gauge_and_horn() -> void:
	var first: Node = world.players[0]
	var second: Node = world.players[1]
	verify("two gauges", first.fuel != second.fuel and first.fuel._display.is_visible_in_tree() == second.fuel._display.is_visible_in_tree())
	await gestures.hold_button(JOY_BUTTON_LEFT_STICK, SECOND)
	await frames(10)
	verify("only player 2's horn", second.sounds._horn.playing and not first.sounds._horn.playing)
	await gestures.release_button(JOY_BUTTON_LEFT_STICK, SECOND)


## Scenery and traffic have to be there for both.
func _drive_far_apart() -> void:
	_put_at(0, KM)
	_put_at(1, 93.6)
	await frames(30)
	await wait_for_scenery()
	verify("at %.0f m, the ground is loaded under both" % _distance(), world.players.all(world.ground_ready) and world.leash.separation == 0.0)
	await seconds(10.0)
	var cars: Array = world.traffic.traffic_cars
	var near: Array = [0, 1].map(func(seat: int) -> int: return _count_near(cars, _car(seat)))
	verify("traffic around each of them (%d and %d cars out of %d)" % [near[0], near[1], cars.size()], near.min() > 2)
	await photo("far_apart")


func _count_near(cars: Array, place: Node3D) -> int:
	return cars.filter(func(car: Node3D) -> bool: return car.global_position.distance_to(place.global_position) < 1000.0).size()


# ------------------------------------------------------------------ too far apart

func _sees_alert(seat: int) -> bool:
	return world.players[seat].hud.get_node("Alert").visible


func _start_and_stop_the_countdown() -> void:
	_put_at(1, KM + TOO_FAR)
	await frames(30)
	verify("at %.0f m, the countdown starts" % _distance(), world.leash.separation > 0.0 and _sees_alert(0) and _sees_alert(1))
	await photo("too_far")
	_put_at(1, 93.5)
	await frames(30)
	verify("back at %.0f m, it stops" % _distance(), world.leash.separation == 0.0 and not _sees_alert(1))
	_put_at(1, KM + TOO_FAR)
	await frames(20)
	menu.open("pause")
	var separation: float = world.leash.separation
	await frames(60)
	verify("on pause, the countdown waits", world.leash.separation == separation)
	menu.close()


func _let_the_countdown_end() -> void:
	settings._values.traffic = 0  # nobody holds player 1's wheel: once in ten, a passing car would spoil what follows
	world.traffic.restart()
	_car(0).launch_at(18.0)
	var start := Engine.get_physics_frames()
	while _distance() > 200.0 and Engine.get_physics_frames() < start + 12 * STEPS_PER_SECOND:
		await physics_frame
	var waited := (Engine.get_physics_frames() - start) * STEP
	verify("brought back after %.1f s, %.0f m behind player 1" % [waited, _distance()], waited > 8.5 and waited < 10.5 and _distance() < 30.0)
	var ahead: float = (_car(1).global_position - _car(0).global_position).dot(_car(0).global_basis.z)
	var gap: float = world.players[1].gap
	var speeds := _speeds()
	verify("behind them (%.0f m), on the road (%.1f m from the centre line), at the same speed (%.0f and %.0f km/h)" % [
		-ahead, gap, speeds.x * 3.6, speeds.y * 3.6], ahead < -5.0 and gap < 6.0 and absf(speeds.x - speeds.y) < 4.0)
	await photo("brought_back")
	await frames(90)
	# nobody drives player 1: their car, off the road for 5 s, may have been put back where it left it, some way behind
	verify("a second and a half later, all is well (%.0f m apart)" % _distance(), _car(1).global_basis.y.y > 0.8 and _distance() < 150.0)


# ------------------------------------------------------------------ jumps and refill

func _come_back_on_the_road() -> void:
	_car(1).global_position += Vector3(0, 3, 0) + _car(1).global_basis.x * 14.0
	var before: Vector3 = _car(0).global_position
	await gestures.tap_button(JOY_BUTTON_DPAD_DOWN, SECOND)
	await frames(20)
	var gap: float = world.players[1].gap
	verify("d-pad down, gamepad 2: player 2 comes back on the road (%.1f m from the centre line), without disturbing the other" % gap,
		gap < 6.0 and _car(0).global_position.distance_to(before) < 15.0)


func _jump_on_the_map() -> void:
	menu.skip(world.placement.go_to.bind(48.0))
	await wait_for_scenery()
	verify("start picked on the map: both are there, one behind the other (%.1f m)" % _distance(),
		absf(world.players[0].km() - 48.0) < 0.05 and _is_lined_up())
	await photo("bourg")


## Beside the first pump of the station, on the right-hand side of the island.
func _park_at_pump(seat: int, station: Dictionary) -> void:
	var car: Variant = _car(seat)
	var first := Vector3(station.pumps[0][0], station.pumps[0][1], station.pumps[0][2])
	var last := Vector3(station.pumps[-1][0], station.pumps[-1][1], station.pumps[-1][2])
	var heading := (last - first).normalized()
	var aside: Vector3 = heading.cross(Vector3.UP).normalized() * (car.half_size.x + 1.15)
	world.placement.park(world.players[seat],
		{position = first + aside - heading * car.middle + Vector3.UP * 0.15, heading = heading, half_width = 1.0})


## Player 1 waits, without taking any.
func _refuel_player_2() -> void:
	_park_at_pump(1, world.route.stations[1])
	await frames(120)
	await gestures.tap_button(JOY_BUTTON_B, SECOND)
	await frames(150)
	var served: float = world.players[1].fuel.served
	verify("player 2 refuels (%.1f L delivered), not player 1" % served, served > 0.5 and world.players[0].fuel.served == 0.0)
	await photo("refuel")
	await gestures.tap_button(JOY_BUTTON_B, SECOND)
	await frames(60)


func _change_car_of_player_2() -> void:
	menu.open("map")
	await frames(20)
	await photo("map")
	menu.show_page("settings")
	menu.show_settings("Car")
	await photo("garage_two")
	menu.show_page("pause")
	await photo("pause_two")
	settings.adjust("split", 1)
	settings.adjust("car2", "truck")
	settings.adjust("paint2", 6)
	settings.adjust("plate2", "ZZ-222-ZZ")
	menu.close()
	await frames(30)
	await photo("top_and_bottom")
	verify("player 2 changed car, not player 1", _car(1).spec.key == "truck" and _car(0).spec.key == "concept")
	var plates: Array = [_car(0)._body._plate_text, _car(1)._body._plate_text]
	var expected: Array = [settings.value("plate") + settings.value("department"), "ZZ-222-ZZ" + settings.value("department2")]
	verify("each has their own number plate %s" % [plates], plates == expected)
	verify("and their own paint", _car(1).paint.color == load("res://src/car/paint.gd").LIST[6][1] and _car(0).paint.color == _car(0).spec.tint)


func _go_back_to_one_player() -> void:
	menu.open("pause")
	menu.play_together(false)
	await frames(20)
	verify("a single player, the whole screen draws again", world.players.size() == 1 and not root.disable_3d and not world.has_node("Car2")
		and world.get_node("Hud").visible and not InputMap.has_action("accelerate_2"))
	var before: float = _car(0).linear_velocity.length()
	await gestures.move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, SECOND)
	await frames(60)
	var speed: float = _car(0).linear_velocity.length()
	verify("all the gamepads go back to them (%.1f m/s)" % speed, speed > before + 2.0)
	await gestures.move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0, SECOND)
	await photo("only_one")
	_car(0).hold_still()
	world.play_together(true)
	await frames(60)
	verify("and it can start again", world.players.size() == 2 and _distance() < 12.0)
