class_name Controls
extends RefCounted
## Which key, button or axis does what: the player's choices, and the matching input actions of Godot.
##
## With two players, each has their own actions: player 2's carry the same name followed by "_2", see action().

enum {KEY_1, KEY_2, GAMEPAD, WHEEL}  ## the four slots of an action

## Action: [displayed name, key 1, key 2, gamepad, steering wheel]. Physical keys: the position counts, not the
## letter (KEY_W is the Z key of an AZERTY keyboard). Gamepad: button "b0", or axis and direction "a0-". Steering
## wheel: see steering_wheel.gd.
const ACTIONS := {
	accelerate = ["Accelerate", KEY_UP, KEY_W, "a5+", "a6+"],
	brake = ["Brake / reverse", KEY_DOWN, KEY_S, "a4+", "a7+"],
	steer_left = ["Steer left", KEY_LEFT, KEY_A, "a0-", "a9+"],
	steer_right = ["Steer right", KEY_RIGHT, KEY_D, "a0+", "a9-"],
	handbrake = ["Handbrake", KEY_SPACE, KEY_NONE, "b0", "b40"],
	gear_up = ["Gear up", KEY_X, KEY_NONE, "b10", "b50"],
	gear_down = ["Gear down", KEY_Z, KEY_NONE, "b9", "b49"],
	view = ["Change view", KEY_C, KEY_V, "b3", "b43"],
	free_camera = ["Free camera (drone)", KEY_F, KEY_NONE, "b8", ""],
	headlights = ["Headlights", KEY_L, KEY_NONE, "b2", "b42"],
	time_forward = ["Time forward (hold)", KEY_H, KEY_NONE, "", "b57"],
	time_back = ["Time back (hold)", KEY_G, KEY_NONE, "", "b58"],
	horn = ["Horn", KEY_K, KEY_NONE, "b7", "b55"],
	left_signal = ["Left turn signal", KEY_B, KEY_NONE, "b13", "b47"],
	right_signal = ["Right turn signal", KEY_N, KEY_NONE, "b14", "b48"],
	hazard = ["Hazard lights", KEY_J, KEY_NONE, "b11", "b56"],
	refuel = ["Refuel, call the breakdown lorry", KEY_E, KEY_NONE, "b1", "b41"],
	recenter = ["Back on the road", KEY_R, KEY_NONE, "b12", "b52"],
	map = ["Open the map", KEY_M, KEY_NONE, "b4", "b44"],
	mini_map = ["Show or hide the small map", KEY_I, KEY_NONE, "", ""],
	next_village = ["Next village", KEY_PAGEDOWN, KEY_NONE, "b14", "b54"],
	previous_village = ["Previous village", KEY_PAGEUP, KEY_NONE, "b13", "b53"],
	radio = ["Radio (show, on, off)", KEY_T, KEY_NONE, "b11", "b61"],
	previous_station = ["Previous station", KEY_Y, KEY_NONE, "b13", "b60"],
	next_station = ["Next station", KEY_U, KEY_NONE, "b14", "b59"],
	next_track = ["Next track (my music)", KEY_O, KEY_NONE, "b12", "b51"],
	pause = ["Menu", KEY_ESCAPE, KEY_P, "b6", "b46"],
}
## With two players, these still belong to everyone.
const SHARED: Array[String] = [
	"time_forward", "time_back", "map", "mini_map", "radio", "previous_station", "next_station", "next_track", "pause",
]
## With two players and no gamepad: the arrows and the keys near them are for player 2, the rest of the keyboard for
## player 1.
const NEIGHBOUR_KEYS := {
	accelerate = KEY_UP, brake = KEY_DOWN, steer_left = KEY_LEFT, steer_right = KEY_RIGHT, handbrake = KEY_ENTER, view = KEY_SLASH, headlights = KEY_APOSTROPHE,
	horn = KEY_COMMA, gear_up = KEY_BRACKETRIGHT, gear_down = KEY_BRACKETLEFT, refuel = KEY_SEMICOLON, recenter = KEY_PERIOD,
	left_signal = KEY_MINUS, right_signal = KEY_EQUAL, hazard = KEY_BACKSPACE,
}
## The menus work with a gamepad: d-pad or left stick, A to confirm, B to go back; and with the d-pad or the red dial of
## the steering wheel.
const MENU_GAMEPAD: Array[Array] = [
	["ui_accept", "b0"], ["ui_cancel", "b1"], ["ui_up", "b11"], ["ui_down", "b12"], ["ui_left", "b13"], ["ui_right", "b14"],
	["ui_up", "a1-"], ["ui_down", "a1+"], ["ui_left", "a0-"], ["ui_right", "a0+"],
]
const MENU_WHEEL: Array[Array] = [
	["ui_accept", "b0"], ["ui_cancel", "b1"], ["ui_up", "b11"], ["ui_down", "b12"], ["ui_left", "b13"], ["ui_right", "b14"],
	["ui_accept", "b21"], ["ui_down", "b19"], ["ui_up", "b20"],
]
const PEDAL_DEAD_ZONE := 0.06

var keys := {}  ## action -> [key 1, key 2, gamepad, steering wheel]
var _devices: Devices


func _init(devices: Devices) -> void:
	_devices = devices
	reset()


## Name, among Godot's input actions, of one of a player's controls.
static func action(what: String, seat: int) -> String:
	return what if seat == 0 else what + "_2"


# ------------------------------------------------------------------ the player's choices

func reset() -> void:
	for a: String in ACTIONS:
		keys[a] = ACTIONS[a].slice(1)


func read(file: ConfigFile) -> void:
	for a: String in ACTIONS:
		var saved: Variant = file.get_value("keys", a, [])
		if saved is Array and saved.size() == 4:
			keys[a] = saved
		elif saved is Array and saved.size() == 3:  # before the steering wheel there were three
			keys[a] = saved + ACTIONS[a].slice(4)
	_place_new_ones(file)


func write(file: ConfigFile) -> void:
	for a: String in keys:
		file.set_value("keys", a, keys[a])


## A control added by a new version of the game does not take a key that the player gave to another one.
func _place_new_ones(file: ConfigFile) -> void:
	for a: String in ACTIONS:
		if file.has_section_key("keys", a):
			continue
		for slot in 4:
			for b: String in ACTIONS:
				if a != b and keys[a][slot] and keys[a][slot] == keys[b][slot] and keys[b][slot] != ACTIONS[b][slot + 1]:
					keys[a][slot] = _nothing(slot)


static func _nothing(slot: int) -> Variant:
	return "" if slot >= GAMEPAD else KEY_NONE


## Assigns a control to an action; if it was used elsewhere, the two actions swap controls.
func bind(what: String, slot: int, control: Variant) -> void:
	var former: Variant = keys[what][slot]
	for a: String in keys:
		for k: int in ([slot] if slot >= GAMEPAD else [KEY_1, KEY_2]):
			if keys[a][k] == control and not (a == what and k == slot):
				keys[a][k] = former
	keys[what][slot] = control


func clear_slot(what: String, slot: int) -> void:
	keys[what][slot] = _nothing(slot)


# ------------------------------------------------------------------ Godot's input actions

func install_menus() -> void:
	for x in MENU_GAMEPAD:
		var e := _event(x[1], _any_gamepad())
		if not InputMap.action_has_event(x[0], e):
			InputMap.action_add_event(x[0], e)
	for x in MENU_WHEEL:
		InputMap.action_add_event(x[0], _event(x[1], SteeringWheel.DEVICE))


func install(stick_dead_zone: float) -> void:
	for a: String in keys:
		for seat in 2:
			var id := action(a, seat)
			if seat > 0 and (not _devices.two_players or a in SHARED):
				if InputMap.has_action(id):
					InputMap.erase_action(id)
				continue
			if not InputMap.has_action(id):
				InputMap.add_action(id)
			InputMap.action_erase_events(id)
			InputMap.action_set_deadzone(id, stick_dead_zone if a in ["steer_left", "steer_right"] else PEDAL_DEAD_ZONE if a in ["accelerate", "brake"] else 0.5)
			_add_events(id, a, seat)


func _add_events(id: String, a: String, seat: int) -> void:
	for code: int in _keys_of(a, seat):
		if code:
			var e := InputEventKey.new()
			e.physical_keycode = code as Key
			InputMap.action_add_event(id, e)
	for device in _gamepads_for(a, seat):
		var e := _event(keys[a][WHEEL if device == SteeringWheel.DEVICE else GAMEPAD], device)
		if e:
			InputMap.action_add_event(id, e)


## The gamepads that trigger this action; -1 stands for any of them.
func _gamepads_for(a: String, seat: int) -> Array[int]:
	if _devices.two_players and not a in SHARED:
		return _devices.held_by(seat)
	var found: Array[int] = [SteeringWheel.DEVICE]
	if _devices.testing:
		found.append_array(_devices.simulated_ones)
	else:
		found.append(-1)
	return found


func _any_gamepad() -> int:
	return Devices.SIMULATED if _devices.testing else -1


static func _event(code: String, device: int) -> InputEvent:
	if code.begins_with("b"):
		var b := InputEventJoypadButton.new()
		b.device = device
		b.button_index = int(code.substr(1)) as JoyButton
		return b
	if code.begins_with("a"):
		var x := InputEventJoypadMotion.new()
		x.device = device
		x.axis = int(code.substr(1, code.length() - 2)) as JoyAxis
		x.axis_value = -1.0 if code.ends_with("-") else 1.0
		return x
	return null


## Keyboard keys that this player uses for this action.
func _keys_of(a: String, seat: int) -> Array:
	var both := [keys[a][KEY_1], keys[a][KEY_2]]
	if not _devices.two_players or a in SHARED or _devices.keyboard_owner() == seat:
		return both
	if _devices.keyboard_owner() != Devices.BOTH:
		return []
	if seat == 1:
		return [NEIGHBOUR_KEYS[a]] if NEIGHBOUR_KEYS.has(a) else []
	if a in Devices.DRIVING_ACTIONS:
		return [_left_key(a)]
	return both.filter(func(code: int) -> bool: return not code in NEIGHBOUR_KEYS.values())


## The key of player 1 when both share the keyboard: on its left side.
func _left_key(a: String) -> int:
	var second: int = keys[a][KEY_2]
	return second if second and not second in NEIGHBOUR_KEYS.values() else ACTIONS[a][2]


# ------------------------------------------------------------------ in plain words

## Readable name of a control: the letter actually printed on the keyboard, or the gamepad button (Xbox / PlayStation).
func label(what: String, slot: int) -> String:
	var code: Variant = keys[what][slot]
	return ControlNames.key(code) if slot < GAMEPAD else ControlNames.gamepad(code) if slot == GAMEPAD else ControlNames.wheel(code)


## The name of an action, without its details.
static func short_name(what: String) -> String:
	return L10n.text(ACTIONS[what][0]).get_slice(",", 0).get_slice(" (", 0)


## Control to show in the hints: that of the device used last.
func hint(what: String, seat := 0) -> String:
	if not _devices.two_players:
		var key := KEY_1 if keys[what][KEY_1] else KEY_2
		return label(what, key if not _devices.gamepad_active else WHEEL if _devices.wheel_active else GAMEPAD)
	if _devices.plays_with_gamepad(seat) and _devices.wheel_of(seat):
		return label(what, WHEEL)
	if _devices.plays_with_gamepad(seat) and not _devices.held_by(seat).is_empty():
		return ControlNames.gamepad(keys[what][GAMEPAD], _devices.held_by(seat)[0])
	var theirs := _keys_of(what, seat).filter(func(code: int) -> bool: return code != 0)
	return ControlNames.key(theirs[0]) if not theirs.is_empty() else "–"


## What this player plays with.
func device_label(seat: int) -> String:
	var found: Array[String] = []
	for device in _devices.held_by(seat):
		var pad := L10n.text("G923 wheel") if device == SteeringWheel.DEVICE else "" if _devices.testing else Input.get_joy_name(device)
		found.append(pad.trim_suffix(" Controller").replace("Wireless", "").replace("  ", " ").strip_edges() if pad != "" else L10n.text("Gamepad"))
	if _devices.keyboard_owner() == seat:
		found.append(L10n.text("Keyboard"))
	elif _devices.keyboard_owner() == Devices.BOTH and seat == 0:
		var driving := ["accelerate", "steer_left", "brake", "steer_right"].map(func(a: String) -> String: return ControlNames.key(_left_key(a)))
		found.append(L10n.text("Keyboard, left side (%s)") % " ".join(driving))
	elif _devices.keyboard_owner() == Devices.BOTH:
		found.append(L10n.text("Keyboard, arrows"))
	return L10n.text(" or ").join(found)
