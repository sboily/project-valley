class_name SteeringWheel
extends Node
## Logitech G923 steering wheel (PlayStation / PC) with its pedals and force feedback. Settings creates it at start-up.
##
## Neither macOS nor Godot can drive the motor of this wheel: a small program (tools/wheel/wheel_mac.c, compiled
## into native/) talks to it and exchanges a few lines of text with the game. It computes by itself, 250 times a second,
## everything that depends on the position of the wheel.
##
## For the rest of the game, the wheel is one more gamepad, with device number DEVICE. In the menus, its buttons have
## the same index as on a gamepad; while driving, their index is raised by DRIVING so that each has its own
## controls. car.gd reads the angle and the pedals directly.

signal connection(yes: bool)

const DEVICE := 30
const DRIVING := 40
const PROGRAM := "res://native/wheel_mac"
const PROGRAM_IN_APP := "../Helpers/wheel_mac"  ## in the game installed on a Mac, from the folder of its executable
const AXES := {throttle = 6, brake = 7, clutch = 8, steering = 9}  ## indices of the axes sent to the game
const FULL_TURN := 90.0  ## angle that counts as "fully turned" for on/off controls (degrees)
const AMPLITUDES: Array[Array] = [[270, "270° (very direct)"], [360, "360°"], [540, "540°"], [720, "720°"], [900, "900° (true to life)"]]
const STRENGTHS: Array[Array] = [[0.0, "Off"], [0.4, "Soft"], [0.7, "Standard"], [1.0, "Strong"]]
## Index of the buttons, in gamepad order, then those that only exist on the wheel.
const NAMES: Array[String] = [
	"× button", "Circle", "Square", "Triangle", "Share", "PS", "Options", "L3", "R3", "Left paddle", "Right paddle",
	"D-pad ↑", "D-pad ↓", "D-pad ←", "D-pad →", "R2", "L2", "+ button", "– button", "Dial right", "Dial left", "Enter (dial)",
	"Gear lever 1", "Gear lever 2", "Gear lever 3", "Gear lever 4", "Gear lever 5", "Gear lever 6", "Gear lever R",
]
const RANKS: Array[int] = [0, 2, 1, 3, 10, 9, 15, 16, 4, 6, 8, 7, 22, 23, 24, 25, 26, 27, 28, 17, 18, 19, 20, 21, 5]  ## button of the wheel -> index
const DPAD: Array[Array] = [[11], [11, 14], [14], [14, 12], [12], [12, 13], [13], [13, 11], []]  ## d-pad -> indices

var state := "absent"  ## absent, switching (changing mode), connected, refused (no access right), busy (held by another program), unsupported (not a Mac)
var present := false
var angle := 0.0  ## degrees, positive to the left
var gas := 0.0  ## pedals, from 0 to 1
var brake := 0.0
var clutch := 0.0
var last_button := ""  ## for the settings page
var orders: Array[String] = []  ## what would be sent, during a test without a wheel

var _tube: FileAccess
var _pid := 0
var _remaining := ""
var _restarts := 0
var _tick_count := 0
var _buttons := 0
var _dpad := 8
var _held_all := {}  ## index -> number sent when it was pressed
var _axes := {}
var _force := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## torque, stiffness, damping, friction, slope and angle asked by the car
var _fed := 0
var _vibration := Vector3.ZERO  ## amplitude, frequency (Hz), time left (s)
var _indicators := 0
var _amplitude := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_name() != "macOS":
		state = "unsupported"
	elif not Settings.testing or OS.has_environment("WHEEL"):
		_start_program()


func _start_program() -> void:
	var f := _program_path()
	if not f.is_absolute_path() or not FileAccess.file_exists(f):  # never a program from the current folder
		return
	var p := OS.execute_with_pipe(f, [], false)
	if p.is_empty():
		return
	_tube = p.stdio
	_pid = p.pid
	_amplitude = 0


static func _program_path() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join(PROGRAM_IN_APP).simplify_path()
	return ProjectSettings.globalize_path(PROGRAM)


func _physics_process(delta: float) -> void:
	_tick_count += 1
	if _tube and _tick_count % 120 == 0 and not OS.is_process_running(_pid):
		_tube = null
		_change_to("absent")
		_restarts += 1
		if _restarts <= 3:
			_start_program()
	if _tube:
		_remaining += _tube.get_buffer(8192).get_string_from_ascii()
		var lines := _remaining.split("\n")
		_remaining = lines[-1]
		for i in lines.size() - 1:
			_understand(lines[i].split(" "))
	if present:
		_control_with(delta)


func _understand(m: PackedStringArray) -> void:
	if m[0] == "E" and m.size() == 2:
		_change_to(m[1])
	elif m[0] == "V" and m.size() == 7:
		_receive(float(m[1]), float(m[2]), float(m[3]), float(m[4]), m[5].hex_to_int(), int(m[6]))


func _change_to(new_state: String) -> void:
	state = new_state
	var here := state == "connected"
	if here == present:
		return
	present = here
	_amplitude = 0
	if not here:
		_receive(0.0, 0.0, 0.0, 0.0, 0, 8)  # nothing is pressed any more
	connection.emit(here)


# ------------------------------------------------------------- from the wheel to the game

func _receive(a: float, g: float, f: float, e: float, buttons: int, dpad: int) -> void:
	angle = a
	gas = clampf((g - 0.02) / 0.94, 0.0, 1.0)
	brake = clampf((f - 0.03) / 0.82, 0.0, 1.0)  # the end of this pedal's travel is very stiff
	clutch = e
	if buttons != _buttons:
		for i in RANKS.size():
			if (buttons ^ _buttons) >> i & 1:
				_button(RANKS[i], buttons >> i & 1 == 1)
		_buttons = buttons
	if dpad != _dpad:
		var before: Array = DPAD[clampi(_dpad, 0, 8)]
		var after: Array = DPAD[clampi(dpad, 0, 8)]
		_dpad = dpad
		for r: int in before:
			if not r in after:
				_button(r, false)
		for r: int in after:
			if not r in before:
				_button(r, true)
	_axis(AXES.throttle, gas)
	_axis(AXES.brake, brake)
	_axis(AXES.clutch, clutch)
	_axis(AXES.steering, clampf(angle / FULL_TURN, -1.0, 1.0))


func _button(index: int, pressed: bool) -> void:
	var b := InputEventJoypadButton.new()
	b.device = DEVICE
	if pressed:
		_held_all[index] = index if get_tree().paused else index + DRIVING
		last_button = NAMES[index]
	b.button_index = _held_all.get(index, index) as JoyButton
	b.pressed = pressed
	b.pressure = float(pressed)
	Input.parse_input_event(b)


func _axis(index: int, v: float) -> void:
	var before: float = _axes.get(index, 0.0)
	if v == before or absf(v - before) < 0.005 and v != 0.0 and v != 1.0:
		return
	_axes[index] = v
	var m := InputEventJoypadMotion.new()
	m.device = DEVICE
	m.axis = index as JoyAxis
	m.axis_value = v
	Input.parse_input_event(m)


## For the tests: a wheel that does not exist.
func simulate(a: float, g := 0.0, f := 0.0, e := 0.0, buttons := 0, dpad := 8) -> void:
	_change_to("connected")
	_receive(a, g, f, e, buttons, dpad)


## Angle of the wheel relative to its stop: 1 fully left, -1 fully right.
func share() -> float:
	return clampf(angle / (float(Settings.value("wheel_range")) * 0.5), -1.0, 1.0)


# ------------------------------------------------------------- from the game to the wheel

## What the car makes you feel, to be repeated at every step: torque (-1 to the right, 1 to the left), what slows the
## movement of the wheel (damping) and what makes it heavy to move (friction). slope: what the torque loses per degree
## of wheel; the program uses it to stay ahead of the game, otherwise the delay would make a released wheel oscillate.
## Without news from the car, the wheel gently centres itself.
func force_to(torque: float, damping: float, friction_torque: float, slope := 0.0) -> void:
	_force = [clampf(torque, -1.0, 1.0), 0.0, damping, friction_torque, slope, angle]
	_fed = 3


## Shakes: those of a gamepad, turned into vibrations of the wheel.
func vibrate(weak: float, strong: float, duration: float) -> void:
	_vibration = Vector3(0.30 * strong, 15.0, duration) if strong > weak else Vector3(0.18 * weak, 34.0, duration)


## Rev lights: from 0 to 5, lighting up from the edges towards the centre.
func indicators(n: int) -> void:
	if n != _indicators:
		_indicators = n
		_say("L %d" % n)


func _control_with(delta: float) -> void:
	var a := int(Settings.value("wheel_range"))
	if a != _amplitude:
		_amplitude = a
		_say("A %d" % a)
	var o: Array = _force
	if _fed > 0:
		_fed -= 1
	else:
		o = [0.0, 0.22, 0.35, 0.0, 0.0, angle]
		indicators(0)
	var k := float(Settings.value("wheel_force"))
	_vibration.z = maxf(_vibration.z - delta, 0.0)
	var jolt := _vibration.x if _vibration.z > 0.0 and not get_tree().paused else 0.0
	var steadying := minf(k * 1.4, 1.0)  # stiffness and damping
	_say("F %.4f %.3f %.3f %.3f %.3f %.0f %.5f %.2f" % [
		o[0] * k, o[1] * steadying, o[2] * steadying, o[3] * k, jolt * k, _vibration.y, o[4] * k, o[5]])


func _say(order: String) -> void:
	if _tube:
		_tube.store_string(order + "\n")
	elif Settings.testing:
		orders.append(order)
		if orders.size() > 40:
			orders.pop_front()


## State of the wheel, in plain words, for the settings page.
func readable() -> String:
	return {
		connected = tr("G923 wheel connected."),
		switching = tr("The wheel is switching mode, please wait a few seconds…"),
		refused = tr("macOS does not let the game read the wheel. In System Settings > Privacy & Security > Input Monitoring, allow Terminal, then restart the game."),
		busy = tr("Another program is already using the wheel. Close it, then restart the game."),
		unsupported = tr("The steering wheel only works with the Mac version of the game for now. Here, play with a gamepad or the keyboard."),
	}.get(state, tr("No wheel. Plug the G923 in by USB, with its power supply: it turns by itself, then the game recognises it."))
