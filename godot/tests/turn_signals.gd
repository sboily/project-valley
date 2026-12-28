extends "res://tests/support/game_test.gd"
## Turn signals: lamps of each car, controls (keyboard, gamepad, steering wheel), lever coming back by itself; place of
## the cars given to the grass shaders; settings pages.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/turn_signals.gd

const LEFT := 1
const RIGHT := -1
## Buttons, in the order of the wheel.
const L2 := 128
const R3 := 1024
const L3 := 2048
const LONG_PRESS := 72  ## frames
const PAGE := Vector2(1270, 712)  ## room for a page of the menu on the smallest screen (pixels)


## What the lamps of the car show for a second and a half.
class Lamps:
	var left := 0.0
	var right := 0.0
	var flashes := 0
	var _lit := false

	func note(blinking: Vector2) -> void:
		left = maxf(left, blinking.x)
		right = maxf(right, blinking.y)
		var lit := blinking != Vector2.ZERO
		flashes += int(lit and not _lit)
		_lit = lit

	func only(side: int) -> bool:
		return left == float(side == LEFT) and right == float(side == RIGHT)

	func _to_string() -> String:
		return str([left, right, flashes])


var car: Variant  ## its "signals" are made again whenever the settings change: never to be kept


func run() -> void:
	open_world(92.0)
	car = world.car
	await wait_for_scenery()
	for i in load("res://src/car/garage.gd").MODELS.size():
		await _check_lamps(i)
	car.change_to(load("res://src/car/garage.gd").index_of("hatchback"))
	await frames(4)
	await _signal_with_the_keyboard()
	await _signal_with_the_gamepad()
	await _signal_with_the_wheel()
	await _turn_until_the_lever_returns()
	await _check_the_grass()
	await _measure_the_settings_pages()
	await _go_full_screen()


# ------------------------------------------------------------------ lamps

func _watch_lamps() -> Lamps:
	var lamps := Lamps.new()
	for i in roundi(1.5 * STEPS_PER_SECOND):
		await physics_frame
		var blinking: Variant = car._body._signal_lamps[0].get_shader_parameter("blinking")
		lamps.note(blinking if blinking else Vector2.ZERO)
	return lamps


func _check_lamps(model: int) -> void:
	car.change_to(model)
	await frames(4)
	car.signals.push(LEFT)
	var left := await _watch_lamps()
	car.signals.push(RIGHT)
	var right := await _watch_lamps()
	car.signals.push(RIGHT)  # the same side again: off
	var off := await _watch_lamps()
	car.signals.hazard = true
	var hazard := await _watch_lamps()
	car.signals.hazard = false
	verify("%s: left, right, off, hazard %s %s %s %s" % [car.spec.key, left, right, off, hazard],
		left.only(LEFT) and left.flashes in [2, 3] and right.only(RIGHT) and off.flashes == 0 and hazard.left == 1.0 and hazard.right == 1.0)


# ------------------------------------------------------------------ controls

func _signal_with_the_keyboard() -> void:
	await gestures.tap_key(KEY_B)
	verify("B: left", car.signals.lever == LEFT)
	await gestures.tap_key(KEY_N)
	verify("N: right", car.signals.lever == RIGHT)
	await gestures.tap_key(KEY_N)
	verify("N again: off", car.signals.lever == 0)
	await gestures.tap_key(KEY_J)
	verify("J: hazard", car.signals.hazard)
	await gestures.tap_key(KEY_J)
	verify("J again: off", not car.signals.hazard)


func _signal_with_the_gamepad() -> void:
	var player: Node = world.players[0]
	var km: float = player.km()
	await gestures.tap_button(JOY_BUTTON_DPAD_LEFT)
	await frames(70)
	verify("d-pad left, short press: turn signal, without changing village", car.signals.lever == LEFT and absf(player.km() - km) < 0.2)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("d-pad up: hazard", car.signals.hazard)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT, gestures.GAMEPAD, LONG_PRESS)
	await wait_for_scenery()
	await frames(20)
	verify("d-pad right, long press: next village (km %.1f -> %.1f), turn signal off" % [km, player.km()], player.km() > km + 0.3 and car.signals.lever == 0)


func _press_on_wheel(button: int) -> void:
	var wheel: Variant = settings.devices.steering_wheel
	wheel.simulate(0.0, 0, 0, 0, button)
	await frames(3)
	wheel.simulate(0.0)
	await frames(3)


func _signal_with_the_wheel() -> void:
	settings.devices.steering_wheel.simulate(0.0)
	await frames(3)
	await _press_on_wheel(L3)
	verify("wheel, L3: left", car.signals.lever == LEFT)
	await _press_on_wheel(R3)
	verify("wheel, R3: right", car.signals.lever == RIGHT)
	await _press_on_wheel(L2)
	verify("wheel, L2: hazard", car.signals.hazard)
	car.signals.hazard = false
	car.signals.lever = 0


# ------------------------------------------------------------------ the lever

## The lever comes back by itself after the bend, not before nor in a gentle curve.
func _turn_until_the_lever_returns() -> void:
	car.keyboard = false
	await _turn("tight left-hand bend", 1.0, 2.2, 0)
	await _turn("swerve", 0.12, 0.5, LEFT)
	await _turn("tight bend to the other side", -1.0, 2.2, LEFT)
	car.gas = 0.0
	car.keyboard = true


## Signals to the left, turns the wheel this way for this long (s), then straightens up.
func _turn(what: String, steering: float, duration: float, lever_after: int) -> void:
	world.placement.go_to(90.0)
	await wait_for_scenery()
	await frames(10)
	car.signals.lever = 0
	car.steer_input = 0.0
	car.linear_velocity = car.global_basis.z * 6.0
	car.gas = 0.25
	await seconds(0.3)
	car.signals.push(LEFT)
	car.steer_input = steering
	await seconds(duration)
	var meanwhile: int = car.signals.lever
	car.steer_input = 0.0
	await seconds(1.2)
	verify("%s: turn signal %d during, %d after" % [what, meanwhile, car.signals.lever], meanwhile == LEFT and car.signals.lever == lever_after)


# ------------------------------------------------------------------ grass, pages, full screen

## The grass bends under the car: it has to know where it is.
func _check_the_grass() -> void:
	await frames(3)
	var place: Transform3D = car.get_global_transform_interpolated()
	var given: Transform3D = world._footprints.slots[0]
	verify("place given to the grass", given.origin.distance_to(place * Vector3(0, 0, car.middle)) < 0.5 and given.basis.z.dot(place.basis.z) > 0.99)


func _measure_the_settings_pages() -> void:
	for tab: String in load("res://src/menu/pages/settings_page.gd").TABS:
		world.menu._tab = tab
		world.menu.open("settings")
		await frames(3)
		var size: Vector2 = world.menu.page.get_child(1).size
		verify("page %s: %d x %d" % [tab, size.x, size.y], size.y <= PAGE.y and size.x <= PAGE.x)


## The menu button, the shortcuts, and the window enlarged by the system, which nothing else may undo.
func _go_full_screen() -> void:
	world.menu.open("pause")
	await frames(3)
	var button: Button = world.menu.page.find_child("full_screen", true, false)
	button.pressed.emit()
	await frames(3)
	var area := button.get_global_rect()
	verify("full screen button: \"%s\" (%d x %d at %d, %d)" % [button.text, area.size.x, area.size.y, area.position.x, area.position.y],
		settings.value("full_screen") and button.text == "Exit full screen" and area.end.x < PAGE.x)
	await gestures.tap_key(KEY_F11)
	verify("F11 leaves it", not settings.value("full_screen") and button.text == "Full screen")
	settings.window.adopt(DisplayServer.WINDOW_MODE_FULLSCREEN)
	settings.adjust("race_id", settings.value("race_id"))
	await frames(2)
	verify("green button of the window: the setting follows, and choosing a race changes nothing",
		settings.value("full_screen") and button.text == "Exit full screen")
	settings.window.adopt(DisplayServer.WINDOW_MODE_MINIMIZED)
	verify("window made smaller: the setting stays", settings.value("full_screen"))
	settings.adjust("full_screen", false)
	world.menu.close()
