extends RefCounted
## The gestures of a player, simulated: keyboard, mouse, gamepad. During a test the game listens to these, and not to
## the devices really plugged in: see src/settings/devices.gd. The steering wheel has its own: SteeringWheel.simulate().

const GAMEPAD := 5  ## device number of the simulated gamepad and mouse
const SECOND_GAMEPAD := 6  ## a test with two players has to add it to devices.simulated_ones
const POINTER := Vector2(600, 300)  ## where the mouse is while it turns the camera

var _test: SceneTree  ## see game_test.gd


func _init(test: SceneTree) -> void:
	_test = test


# ------------------------------------------------------------------ keyboard

func hold_key(key: Key) -> void:
	await _press_key(key, true, 2)


func release_key(key: Key) -> void:
	await _press_key(key, false, 2)


## Presses a key for this many frames, then releases it.
func tap_key(key: Key, held := 3) -> void:
	await _press_key(key, true, held)
	await _press_key(key, false, 3)


func _press_key(key: Key, pressed: bool, wait: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	await _test.frames(wait)


# ------------------------------------------------------------------ gamepad

func hold_button(button: JoyButton, gamepad := GAMEPAD) -> void:
	await _press_button(button, true, gamepad, 2)


func release_button(button: JoyButton, gamepad := GAMEPAD) -> void:
	await _press_button(button, false, gamepad, 2)


## Presses a button for this many frames, then releases it.
func tap_button(button: JoyButton, gamepad := GAMEPAD, held := 3) -> void:
	await _press_button(button, true, gamepad, held)
	await _press_button(button, false, gamepad, 3)


func _press_button(button: JoyButton, pressed: bool, gamepad: int, wait: int) -> void:
	var event := InputEventJoypadButton.new()
	event.device = gamepad
	event.button_index = button
	event.pressed = pressed
	event.pressure = float(pressed)
	Input.parse_input_event(event)
	await _test.frames(wait)


## Moves a stick or a trigger, which stays there.
func move_axis(axis: JoyAxis, value: float, gamepad := GAMEPAD) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = gamepad
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	await _test.frames(2)


# ------------------------------------------------------------------ mouse

func hold_mouse(button: MouseButton) -> void:
	await _press_mouse(button, true)


func release_mouse(button: MouseButton) -> void:
	await _press_mouse(button, false)


func _press_mouse(button: MouseButton, pressed: bool) -> void:
	Input.parse_input_event(_mouse_event(button, pressed, POINTER))
	await _test.frames(2)


## Moves the mouse this far (pixels), in ten times.
func slide_mouse(movement: Vector2) -> void:
	for i in 10:
		var event := InputEventMouseMotion.new()
		event.device = GAMEPAD
		event.position = POINTER
		event.relative = movement / 10.0
		event.screen_relative = movement / 10.0
		Input.parse_input_event(event)
		await _test.frames(1)


## Clicks at a point of the screen, in the coordinates of the menus whatever the size of the window.
func click(place: Vector2, double := false) -> void:
	for pressed: bool in [true, false]:
		var event := _mouse_event(MOUSE_BUTTON_LEFT, pressed, place)
		event.global_position = place
		event.double_click = double and pressed
		_test.root.window_input.emit(event)  # as when a real one comes in; push_input() leaves it out
		_test.root.push_input(event, true)
		await _test.frames(2)


func _mouse_event(button: MouseButton, pressed: bool, place: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.device = GAMEPAD
	event.button_index = button
	event.position = place
	event.pressed = pressed
	return event


## Two fingers moving apart (more than 1) or together on the trackpad.
func pinch(factor: float) -> void:
	var event := InputEventMagnifyGesture.new()
	event.factor = factor
	Input.parse_input_event(event)
	await _test.frames(1)
