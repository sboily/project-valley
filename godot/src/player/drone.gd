class_name Drone
extends Node
## The free camera, which flies like a drone: the game is paused, you go wherever you like and the scenery loads on the
## way. It moves the player's camera, its parent, and gives it back when it lands. From there one can also leave in the
## microlight (src/flight/).

const SPEEDS := Vector2(2.0, 400.0)  ## slowest and fastest cruising speeds (m/s)
const LEASH := 9000.0  ## furthest distance from the road (m)
const CEILING := 4500.0  ## highest above the road (m)

var flying := false
var cruise := 25.0  ## speed (m/s), set with the mouse wheel
var _momentum := Vector3.ZERO  ## current speed
var _heading := Vector2.ZERO  ## yaw and pitch (rad)
var _world: World

@onready var _camera: Camera = get_parent()


func _init(world: World) -> void:
	_world = world


func launch() -> void:
	if flying or _camera.home or _world.two_players():
		return
	flying = true
	_camera.take_off()
	get_tree().paused = true
	_camera.player.hud.visible = false
	Settings.pointer.grab(true)
	_momentum = Vector3.ZERO
	_heading = Vector2(_camera.global_rotation.y, _camera.global_rotation.x)
	_show_controls()


## Back to the car, where it had stopped.
func land() -> void:
	if not flying:
		return
	flying = false
	_camera.caption.clear()
	_camera.review()
	_camera.reposition()
	get_tree().paused = false
	_camera.player.hud.visible = true
	Settings.pointer.grab(false)


# ---------------------------------------------------------------- controls

func _input(event: InputEvent) -> void:
	if not flying or Settings.devices.to_ignore(event):
		return
	if event is InputEventMouseMotion:
		_aim(-event.screen_relative * 0.0022)
	elif event is InputEventPanGesture:
		_aim(-event.delta * 0.02)
	elif event is InputEventMagnifyGesture:
		_set_cruise(cruise * event.factor)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_set_cruise(cruise * (1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8))
	elif event.is_action_pressed("view") and _world.microlight.possible():
		_world.microlight.take_off()
	elif event.is_action_pressed("free_camera") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		land()
	else:
		return
	get_viewport().set_input_as_handled()


func _aim(turn: Vector2) -> void:
	_heading = Vector2(wrapf(_heading.x + turn.x, -PI, PI), clampf(_heading.y + turn.y, -1.5, 1.5))


func _set_cruise(speed: float) -> void:
	cruise = clampf(speed, SPEEDS.x, SPEEDS.y)
	_camera.caption.announce(tr("Flying speed: %d km/h") % roundi(cruise * 3.6))


func _show_controls() -> void:
	var key := func(action: String) -> String: return Settings.controls.label(action, Controls.KEY_1)
	if Settings.devices.gamepad_active:
		var buttons := [ControlNames.gamepad("b9"), ControlNames.gamepad("b10"), Settings.controls.hint("view"), ControlNames.gamepad("b1"), Settings.controls.hint("free_camera")]
		_camera.caption.announce(tr("Left stick: fly · right stick: look · triggers: up, down · %s, %s: speed · %s: microlight · %s or %s: back to the car") % buttons)
	else:
		var keys := ["accelerate", "brake", "steer_left", "steer_right"].map(key) + [letter(KEY_E), letter(KEY_Q), key.call("view"), key.call("free_camera")]
		_camera.caption.announce(tr("Mouse: look · %s %s %s %s: fly · %s / %s: up, down · Shift: faster · wheel: speed · %s: microlight · %s or Esc: back to the car") % keys)


## What is written on a key, on the player's own keyboard.
static func letter(key: Key) -> String:
	var label := DisplayServer.keyboard_get_label_from_physical(key) if DisplayServer.get_name() != "headless" else key
	return OS.get_keycode_string(label if label else key)


## 1 if one of the two keyboard keys for this movement is down.
static func _pressed(action: String) -> float:
	return float(Settings.controls.keys[action].slice(0, 2).any(func(key: int) -> bool: return key and Input.is_physical_key_pressed(key)))


## Where the player wants to go: sideways, up, backwards (-1 to 1 each).
func _wanted_direction() -> Vector3:
	var level := Vector2(_pressed("steer_right") - _pressed("steer_left"), _pressed("brake") - _pressed("accelerate")).limit_length()
	var stick := _camera.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if stick.length() > level.length():
		level = stick
	var up := float(Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_Q))
	for gamepad in Settings.devices.gamepads():
		up += Input.get_joy_axis(gamepad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(gamepad, JOY_AXIS_TRIGGER_LEFT)
	return Vector3(level.x, clampf(up, -1.0, 1.0), level.y)


# ------------------------------------------------------------------ flight

## Called by the camera at each picture.
func fly(delta: float) -> void:
	var look := _camera.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	_aim(-look * look.length() * 2.2 * delta)
	for gamepad in Settings.devices.gamepads():
		var faster := float(Input.is_joy_button_pressed(gamepad, JOY_BUTTON_RIGHT_SHOULDER)) - float(Input.is_joy_button_pressed(gamepad, JOY_BUTTON_LEFT_SHOULDER))
		if faster != 0.0:
			_set_cruise(cruise * exp(faster * 1.6 * delta))
	_camera.global_basis = Basis(Vector3.UP, _heading.x) * Basis(Vector3.RIGHT, _heading.y)
	var direction := _wanted_direction()
	var speed := cruise * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var wanted := (_camera.global_basis * Vector3(direction.x, 0.0, direction.z) + Vector3.UP * direction.y).limit_length() * speed
	_momentum = _momentum.lerp(wanted, 1.0 - exp(-5.0 * delta))
	if _momentum.length() >= 0.01:
		_camera.global_position = _within_reach(_above_ground(_slide(_camera.global_position, _momentum * delta)))


## Slides along walls and ground instead of going through them.
func _slide(from: Vector3, move: Vector3) -> Vector3:
	for attempt in 3:
		var obstacle := _camera.cast_ray(from, from + move + move.normalized() * 0.6)
		if obstacle.is_empty():
			break
		move = move.slide(obstacle.normal) + obstacle.normal * 0.02
		_momentum = _momentum.slide(obstacle.normal)
	return from + move


func _above_ground(place: Vector3) -> Vector3:
	var underneath := _camera.cast_ray(place + Vector3.UP * 0.4, place + Vector3.DOWN * 0.8)
	if not underneath.is_empty():
		place.y = underneath.position.y + 0.8  # not with its nose in the grass
	var ground := _world.scenery.distant_ground(place)
	if ground > -1e6 and _camera.cast_ray(place + Vector3.UP * 0.1, place + Vector3.DOWN * 3000.0).is_empty():
		place.y = maxf(place.y, ground + 4.0)  # distant terrain, without collisions
	return place


func _within_reach(place: Vector3) -> Vector3:
	var road := _world.points[_camera.player.index] - _world.offset
	var strayed := Vector2(place.x - road.x, place.z - road.z).limit_length(LEASH)
	return Vector3(road.x + strayed.x, minf(place.y, road.y + CEILING), road.z + strayed.y)
