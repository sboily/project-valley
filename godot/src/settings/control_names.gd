class_name ControlNames
## Readable names of keys, buttons and axes. Buttons are written "b0", axes with their direction "a0-", see controls.gd.

const NOTHING := "–"
const ARROWS := {KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→"}


## A key, by the letter actually printed on this keyboard.
static func key(code: int) -> String:
	if not code:
		return NOTHING
	var names := {
		KEY_SPACE: L10n.text("Space"), KEY_ESCAPE: L10n.text("Esc"), KEY_PAGEDOWN: L10n.text("Page Down"), KEY_PAGEUP: L10n.text("Page Up"),
		KEY_ENTER: L10n.text("Enter"), KEY_BACKSPACE: L10n.text("Backspace"), KEY_SHIFT: L10n.text("Shift"), KEY_CTRL: L10n.text("Ctrl"), KEY_TAB: L10n.text("Tab"),
	}.merged(ARROWS)
	if names.has(code):
		return names[code]
	var letter := DisplayServer.keyboard_get_label_from_physical(code as Key) if DisplayServer.get_name() != "headless" else code as Key
	if letter > KEY_SPACE and letter < KEY_SPECIAL:  # letters and symbols
		return char(letter)
	return OS.get_keycode_string(letter if letter else code as Key)


## A gamepad button or axis, by its Xbox or PlayStation name.
static func gamepad(code: String, device := 0) -> String:
	if code == "":
		return NOTHING
	var names := {
		"b0": ["A", L10n.text("Cross")], "b1": ["B", L10n.text("Circle")], "b2": ["X", L10n.text("Square")], "b3": ["Y", L10n.text("Triangle")],
		"b4": ["Select / Back", "Share"], "b5": ["Guide", "PS"], "b6": ["Start", "Options"],
		"b7": [L10n.text("Left stick click"), "L3"], "b8": [L10n.text("Right stick click"), "R3"], "b9": ["LB", "L1"], "b10": ["RB", "R1"],
		"b11": [L10n.text("D-pad ↑")], "b12": [L10n.text("D-pad ↓")], "b13": [L10n.text("D-pad ←")], "b14": [L10n.text("D-pad →")],
		"a4+": [L10n.text("Left trigger"), "L2"], "a5+": [L10n.text("Right trigger"), "R2"],
		"a0-": [L10n.text("Left stick ←")], "a0+": [L10n.text("Left stick →")], "a1-": [L10n.text("Left stick ↑")], "a1+": [L10n.text("Left stick ↓")],
		"a2-": [L10n.text("Right stick ←")], "a2+": [L10n.text("Right stick →")], "a3-": [L10n.text("Right stick ↑")], "a3+": [L10n.text("Right stick ↓")],
	}
	if not names.has(code):
		return L10n.text("Button ") + code
	var brand := Input.get_joy_name(device)
	var playstation := "PS" in brand or "Sony" in brand or "Dual" in brand
	return names[code][-1 if playstation else 0]


## A button, a pedal or a direction of the steering wheel.
static func wheel(code: String) -> String:
	if code.begins_with("b"):
		return SteeringWheel.NAMES[int(code.substr(1)) - SteeringWheel.DRIVING]
	return {"a6+": L10n.text("Accelerator"), "a7+": L10n.text("Brake pedal"), "a9+": L10n.text("Wheel left"), "a9-": L10n.text("Wheel right")}.get(code, NOTHING)


## What answers "accept" (ui_accept) on the device in use.
static func accept() -> String:
	var devices := Settings.devices
	if not devices.gamepad_active or devices.gamepads().is_empty():
		return key(KEY_ENTER)
	return SteeringWheel.NAMES[0] if devices.wheel_active else gamepad("b0", devices.gamepads()[0])
