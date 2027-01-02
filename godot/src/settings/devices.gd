class_name Devices
extends Node
## The gamepads, the steering wheel and the keyboard, and who plays with what.
##
## With two players, a gamepad belongs to a single one; the keyboard goes to whoever has none, or to player 1 if each
## has one. The steering wheel gives way as soon as a key or a gamepad drives, and takes over again once it is touched.

signal changed  ## a device arrived, left or changed hands

## During tests (GAME_TEST), only the simulated mouse and gamepad count, which carry this device number.
const SIMULATED := 5
const BOTH := -1  ## the two players share the keyboard
const WHEEL_MAKERS: Array[String] = ["1133", "1103", "3767", "13422"]  ## as USB numbers: Logitech, Thrustmaster, Fanatec, Moza
const DRIVING_ACTIONS: Array[String] = ["accelerate", "brake", "steer_left", "steer_right"]

var testing := OS.has_environment("GAME_TEST")
var simulated_ones: Array[int] = [SIMULATED]  ## a two-player test adds one
var steering_wheel: SteeringWheel
var wheel_active := false  ## its player drives with it
var gamepad_active := false  ## last control received: gamepad (true) or keyboard
var two_players := false  ## split screen
var _silenced: Array[String] = []  ## kinds (GUID) of steering wheels that the system shows as joysticks
var _held: Array[Array] = [[], []]  ## with two players: each player's gamepads
var _with_gamepad: Array[bool] = [false, false]  ## with two players: last control received from each


func _ready() -> void:
	for device in Input.get_connected_joypads():
		_silence_if_wheel(device)
	Input.joy_connection_changed.connect(plug)
	steering_wheel = SteeringWheel.new()
	steering_wheel.connection.connect(func(yes: bool) -> void:
		wheel_active = yes
		plug(SteeringWheel.DEVICE, yes))
	add_child(steering_wheel)


## Notes which device this gesture comes from.
func note(e: InputEvent) -> void:
	if steering_wheel.present:
		_note_driver(e)
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		gamepad_active = true
	elif e is InputEventKey or e is InputEventMouseButton:
		gamepad_active = false
	else:
		return
	if two_players:
		var seat := player_of(e)
		if seat >= 0:
			_with_gamepad[seat] = gamepad_active


## Does the steering wheel drive, or another device of its player?
func _note_driver(e: InputEvent) -> void:
	if e.device == SteeringWheel.DEVICE and (e is InputEventJoypadMotion or e is InputEventJoypadButton):
		wheel_active = wheel_active or e is InputEventJoypadButton or absf(e.axis_value) > 0.15
	elif wheel_active and (e is InputEventKey or e is InputEventJoypadMotion or e is InputEventJoypadButton):
		var seat := player_of(e) if two_players else 0
		if seat < 0 or two_players and not SteeringWheel.DEVICE in _held[seat]:
			return
		if DRIVING_ACTIONS.any(func(a: String) -> bool: return e.is_action_pressed(Controls.action(a, seat))):
			wheel_active = false


## True for the player's own gestures during an automatic test.
func to_ignore(e: InputEvent) -> bool:
	if not testing or e.device in simulated_ones or e.device == SteeringWheel.DEVICE:
		return false
	return e is InputEventMouse or e is InputEventJoypadButton or e is InputEventJoypadMotion


## At rest, the pedals of a steering wheel look like a stick pushed to its end: in the menus the choice would run on its own, and on the
## road the camera would turn. A wheel that the system shows as a joystick, as Windows does, is therefore not listened to.
func _silence_if_wheel(device: int) -> void:
	if not _is_silent(device) and not Input.is_joy_known(device) and Input.get_joy_info(device).get("vendor_id", "") in WHEEL_MAKERS:
		_silenced.append(Input.get_joy_guid(device))
		Input.add_joy_mapping(Input.get_joy_guid(device) + ",Steering wheel,", true)  # none of its axes and buttons leads anywhere


func _is_silent(device: int) -> bool:
	return Input.get_joy_guid(device) in _silenced


## The gamepads that the system shows.
func connected() -> Array[int]:
	return Array(Input.get_connected_joypads().filter(func(device: int) -> bool: return not _is_silent(device)), TYPE_INT, &"", null)


## Connected gamepads; with two players, those of a single player if a seat is given.
func gamepads(seat := -1) -> Array[int]:
	if two_players and seat >= 0:
		return held_by(seat)
	var found: Array[int] = simulated_ones.duplicate() if testing else connected()
	if steering_wheel and steering_wheel.present:
		found.push_front(SteeringWheel.DEVICE)
	return found


func held_by(seat: int) -> Array[int]:
	return Array(_held[seat], TYPE_INT, &"", null)


## The steering wheel, if this player drives with it.
func wheel_of(seat: int) -> SteeringWheel:
	var theirs: bool = SteeringWheel.DEVICE in _held[seat] if two_players else seat == 0
	return steering_wheel if wheel_active and steering_wheel.present and theirs else null


## This player's last gesture came from a gamepad or the steering wheel.
func plays_with_gamepad(seat: int) -> bool:
	return _with_gamepad[seat] if two_players else gamepad_active


# ------------------------------------------------------------- two players

## Who takes which gamepad. If only one is connected, it goes to player 2. The steering wheel goes to player 1.
func deal_out(swapped: bool) -> void:
	var there := gamepads()
	_held = [[], []]
	if there.size() == 1:
		_held[0 if there[0] == SteeringWheel.DEVICE else 1].append(there[0])
	elif there.size() > 1:
		_held = [[there[0]], [there[1]]]
	if swapped:
		_held.reverse()
	_assume_gamepads()


## The two players swap their devices.
func swap() -> void:
	_held.reverse()
	_assume_gamepads()
	changed.emit()


func _assume_gamepads() -> void:
	_with_gamepad = [not _held[0].is_empty(), not _held[1].is_empty()]


## A gamepad arrives or leaves. A new one goes to the player who has none; the other keeps theirs.
func plug(device: int, plugged_in: bool) -> void:
	if plugged_in and device != SteeringWheel.DEVICE:
		_silence_if_wheel(device)
		if _is_silent(device):
			return
	if not two_players:
		deal_out(Settings.value("swapped"))
	else:
		for theirs in _held:
			theirs.erase(device)
		var seat := 1 if _held[1].is_empty() else 0
		if plugged_in and _held[seat].is_empty():
			_held[seat].append(device)
			_with_gamepad[seat] = true
	changed.emit()


## The player who has the keyboard and mouse, or BOTH if they share them.
func keyboard_owner() -> int:
	if _held[0].is_empty() and _held[1].is_empty():
		return BOTH
	return 1 if _held[1].is_empty() else 0


## Which player this gesture comes from; -1 if unknown.
func player_of(e: InputEvent) -> int:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		return 0 if e.device in _held[0] else 1 if e.device in _held[1] else -1
	if keyboard_owner() != BOTH:
		return keyboard_owner()
	return 1 if e is InputEventKey and e.physical_keycode in Controls.NEIGHBOUR_KEYS.values() else 0


func with_mouse(seat: int) -> bool:
	return seat == (maxi(keyboard_owner(), 0) if two_players else 0)


## Makes this player's gamepad or steering wheel vibrate, if they play with it.
func vibrate(weak: float, strong: float, duration: float, seat := 0) -> void:
	if wheel_of(seat):
		steering_wheel.vibrate(weak, strong, duration)
		return
	var strength := float(Settings.value("vibrations"))
	if strength > 0.0 and plays_with_gamepad(seat):
		for device in (gamepads(seat) if two_players else connected()):
			Input.start_joy_vibration(device, clampf(weak * strength, 0, 1), clampf(strong * strength, 0, 1), duration)
