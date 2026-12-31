extends "res://tests/support/game_test.gd"
## Simulated G923 wheel: menus, controls, direct steering, pedals, manual gearbox, force feedback, two players:
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/steering_wheel.gd
## With a window and a folder as argument: screenshots of the wheel page and of the rev counter.

## Buttons, in the order of the wheel.
const CROSS := 1
const CIRCLE := 4
const RIGHT_PADDLE := 16
const LEFT_PADDLE := 32
const OPTIONS := 512
## Positions of the d-pad.
const DPAD_DOWN := 4
const DPAD_RELEASED := 8

var menu: Node
var car: Variant
var wheel: Variant


func run() -> void:
	folder = picture_folder()
	open_world(12.0)
	menu = world.menu
	car = world.car
	wheel = settings.devices.steering_wheel
	await frames(5)
	await wait_for_scenery()
	await _go_through_the_menus()
	await _move_the_horn()
	await _visit_the_settings()
	await _steer()
	await _press_the_pedals()
	await _take_turns_with_the_keyboard()
	await _shift_gears()
	await _reverse()
	await _reverse_with_assisted_driving()
	await _play_with_two_players()
	await _unplug()


# ------------------------------------------------------------------ gestures

## Presses a button, or the d-pad, and releases it.
func _press(button: int, dpad := DPAD_RELEASED) -> void:
	wheel.simulate(wheel.angle, 0, 0, 0, button, dpad)
	await frames(3)
	wheel.simulate(wheel.angle)
	await frames(3)


## Holds the wheel at this angle (degrees, positive to the left) and the pedals (0 to 1) for this long (s).
func _hold(duration: float, angle: float, throttle := 0.0, brake := 0.0, clutch := 0.0) -> void:
	wheel.simulate(angle, throttle, brake, clutch)
	await seconds(duration)


## Pulls a paddle twice, with the feet where they are.
func _pull_twice(paddle: int, throttle: float, brake := 0.0) -> void:
	for i in 2:
		wheel.simulate(0.0, throttle, brake, 0.0, paddle)
		await seconds(0.1)
		await _hold(0.4, 0.0, throttle, brake)


## Forwards (m/s).
func _speed() -> float:
	return car.linear_velocity.dot(car.global_basis.z)


func _is_stopped() -> bool:
	return car.linear_velocity.length() < 0.3


# ------------------------------------------------------------------ menus

func _go_through_the_menus() -> void:
	verify("without the wheel: nothing changes", not wheel.present and settings.devices.wheel_of(0) == null)
	wheel.simulate(0.0)
	await frames(3)
	verify("once connected, it drives", wheel.present and settings.devices.wheel_of(0) == wheel)
	await _press(OPTIONS)
	verify("Options opens the menu", menu.is_open and menu.page_name == "pause")
	var focused := root.gui_get_focus_owner()
	await _press(0, DPAD_DOWN)
	verify("the d-pad goes down the list", root.gui_get_focus_owner() != focused)
	await _press(CIRCLE)
	verify("Circle closes it", not menu.is_open)


func _move_the_horn() -> void:
	menu._tab = "Wheel"
	menu.open("settings")
	wheel.simulate(-62.0, 0.7, 0.2, 0.0)
	await photo("page_wheel")
	wheel.simulate(0.0)
	var button: Button = menu.page.find_child("horn_3", true, false)
	verify("the horn is on R2", button.text == "R2")
	button.pressed.emit()
	await frames(2)
	await _press(CROSS)
	var keys: Dictionary = settings.controls.keys
	verify("it can be moved to ×, and the handbrake takes R2", keys.horn[3] == "b40" and keys.handbrake[3] == "b55" and button.text == "× button")
	settings.reset_controls()


func _visit_the_settings() -> void:
	for tab: String in ["Controls", "Driving"]:
		menu._tab = tab
		menu.show_page("settings")
		await photo("page_" + tab.to_lower())
	menu.close()
	await frames(2)
	var hint: Callable = settings.controls.hint
	verify("the hints name the buttons of the wheel", hint.call("refuel") == "Circle" and hint.call("accelerate") == "Accelerator")


# ------------------------------------------------------------------ driving

func _steer() -> void:
	var stop: float = car.spec.steer_angle  # of the front wheels
	await _hold(0.4, 90.0)
	verify("a quarter turn to the left: wheels at %.1f°, precise" % rad_to_deg(car.steering), car.steering > 0.14 and car.steering < 0.2 * stop)
	await _hold(0.5, -360.0)
	verify("at the stop on the right: %.1f°" % rad_to_deg(car.steering), absf(car.steering + stop) < 0.01)


func _press_the_pedals() -> void:
	await _hold(4.0, 0.0, 1.0)
	verify("pedal to the floor: %.0f km/h in 4 s, gear %d" % [car.linear_velocity.length() * 3.6, car.drivetrain.gear],
		car.linear_velocity.length() > 15.0 and car.drivetrain.gear > 1)
	wheel.orders.clear()
	await _hold(0.4, 40.0, 0.3)
	var torque := float(wheel.orders[-1].split(" ")[1])
	verify("in a left-hand bend, the wheel pulls to the right (%.2f)" % torque, torque < -0.04 and torque >= -1.0)
	await _hold(6.0, 0.0, 0.0, 0.9)
	verify("brake held: the car stops and does not reverse (%.2f m/s, gear %d)" % [car.linear_velocity.length(), car.drivetrain.gear],
		_is_stopped() and car.drivetrain.gear == 1)
	await _hold(0.3, 0.0)
	await _hold(1.5, 0.0, 0.0, 0.8)
	verify("released then pressed: it reverses (%.1f m/s)" % _speed(), _speed() < -1.0)


func _take_turns_with_the_keyboard() -> void:
	await gestures.hold_key(KEY_UP)
	await frames(1)
	verify("an arrow key: the keyboard drives", settings.devices.wheel_of(0) == null)
	gestures.release_key(KEY_UP)
	wheel.simulate(30.0)
	await frames(3)
	verify("turning the wheel: it takes over again", settings.devices.wheel_of(0) == wheel)


# ------------------------------------------------------------------ manual gearbox

func _shift_gears() -> void:
	settings.adjust("self_return", false)  # nobody steers here: the car ends up in the meadow
	world.placement.put_back(world.players[0])
	settings.adjust("gearbox", 1)
	await _hold(1.0, 0.0)
	verify("at a standstill, first gear", car.drivetrain.manual and car.drivetrain.gear == 1)
	await _hold(5.0, 0.0, 1.0)
	var highest_rpm: float = car.spec.max_rpm * 0.9
	var ceiling: float = car.linear_velocity.length()
	verify("without shifting, first gear tops out (%.0f km/h, %.0f rpm)" % [ceiling * 3.6, car.drivetrain.rpm],
		car.drivetrain.gear == 1 and car.drivetrain.rpm > highest_rpm)
	await photo("rev_counter")
	await _pull_twice(RIGHT_PADDLE, 1.0)
	verify("two paddle pulls: third gear", car.drivetrain.gear == 3)
	await seconds(1.5)
	verify("it accelerates again (%.0f km/h)" % (car.linear_velocity.length() * 3.6), car.linear_velocity.length() > ceiling + 5.0 / 3.6)
	await _pull_twice(LEFT_PADDLE, 0.3)
	verify("a downshift that would over-rev is refused (gear %d)" % car.drivetrain.gear, car.drivetrain.gear == 2)
	var before: float = car.linear_velocity.length()
	await _hold(0.8, 0.0, 1.0, 0.0, 1.0)
	verify("clutch down: the engine races (%.0f rpm), the car no longer accelerates" % car.drivetrain.rpm,
		car.drivetrain.rpm > highest_rpm and car.linear_velocity.length() < before + 0.3)
	await _hold(5.0, 0.0, 0.0, 1.0)
	verify("at a standstill, it keeps its gear", car.drivetrain.gear == 2 and _is_stopped())


func _reverse() -> void:
	await _pull_twice(LEFT_PADDLE, 0.0, 1.0)
	verify("left paddle: reverse", car.drivetrain.gear == car.drivetrain.REVERSE)
	await _hold(1.5, 0.0, 0.6)
	verify("the accelerator goes backwards (%.1f m/s)" % _speed(), _speed() < -1.0)
	await _hold(1.5, 0.0, 0.0, 0.8)
	verify("the brake stops the car", _is_stopped() and car.drivetrain.gear == car.drivetrain.REVERSE)
	settings.adjust("gearbox", 0)


## Assisted driving leaves the pedals to the player: braking to a stop, releasing, then braking again goes backwards.
func _reverse_with_assisted_driving() -> void:
	world.placement.put_back(world.players[0])
	settings.adjust("assisted", true)
	await _hold(2.0, 0.0, 1.0)
	verify("assisted driving: it goes forwards (%.1f m/s)" % _speed(), car.assisted != null and _speed() > 3.0)
	await _hold(4.0, 0.0, 0.0, 0.9)
	verify("brake held: it stops and stays there", _is_stopped())
	await _hold(0.3, 0.0)
	await _hold(1.5, 0.0, 0.0, 0.8)
	verify("released then pressed: it reverses (%.1f m/s)" % _speed(), _speed() < -1.0)
	settings.adjust("assisted", false)


# ------------------------------------------------------------------ two players

func _play_with_two_players() -> void:
	world.play_together(true)
	await frames(20)
	await wait_for_scenery()
	var devices: Node = settings.devices
	var labels: Array[String] = [settings.controls.device_label(0), settings.controls.device_label(1)]
	verify("two players: player 1 with the wheel (%s), player 2 with the gamepad (%s)" % labels,
		labels[0].begins_with("G923 wheel") and devices.wheel_of(0) == wheel and devices.wheel_of(1) == null)
	var first: Variant = world.players[0].car
	var second: Variant = world.players[1].car
	await _hold(0.5, 90.0)
	verify("it only steers its own car", first.steering > 0.1 and absf(second.steering) < 0.01)
	settings.swap()
	await seconds(0.5)
	await _hold(0.5, 95.0)
	verify("swapped: it steers the other one", devices.wheel_of(1) == wheel and second.steering > 0.1 and absf(first.steering) < 0.01)
	await _press(OPTIONS)
	menu.show_page("two_players")
	await photo("page_two")
	menu.close()


func _unplug() -> void:
	world.home = true  # the game does not pause during the other tests
	wheel._change_to("absent")
	await frames(3)
	verify("disconnected: the game pauses", menu.is_open and settings.devices.wheel_of(1) == null)
