class_name MousePointer
extends Node
## The pointer of the mouse shows only when it is of use: in the menus, once the mouse moves, until a key, a gamepad or the
## steering wheel takes over. On the road there is nothing to click: it stays hidden in full screen, and in a window it shows
## for a moment when the mouse moves, to go and reach the rest of the desktop.

const MEANT := 12.0  ## how far the mouse goes when a hand moves it; less is a table that shakes under the steering wheel (dots)
const STILL := 300  ## without moving, after which another movement begins (ms)
const IN_SIGHT := 2000  ## how long it stays on the road, in a window (ms)
const TURNED := 0.4  ## what a stick, a pedal or the steering wheel must travel to count
const LOOK := 0.1  ## time between two looks at where the mouse is (s)

## A page with something to click is on the screen.
var useful := true:
	set(yes):
		useful = yes
		shown = shown and yes
		_apply()
var shown := false  ## the mouse was the last thing used
var _grabbed := false  ## it turns a camera
var _elsewhere := false  ## over another window: hidden here would be hidden everywhere on a Mac
var _way := Vector2.ZERO  ## of the movement under way (dots)
var _moved_at := 0  ## (ms)
var _axes := {}  ## [device, axis] -> where it was when it last counted
var _shield := Control.new()  ## in front of the pages while the pointer is hidden: what lies under it must not light up


func _ready() -> void:
	var front := CanvasLayer.new()
	front.layer = 100
	_shield.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(_shield)
	add_child(front)
	var timer := Timer.new()
	timer.wait_time = LOOK
	timer.autostart = true
	timer.timeout.connect(_look)
	add_child(timer)
	get_window().window_input.connect(_note)  # before the pages, which keep some of the gestures for themselves
	_apply()


## What the system is asked for.
func mode() -> Input.MouseMode:
	if _grabbed:
		return Input.MOUSE_MODE_CAPTURED
	var in_sight: bool = shown and (useful or not Settings.value("full_screen"))
	return Input.MOUSE_MODE_VISIBLE if in_sight or _elsewhere else Input.MOUSE_MODE_HIDDEN


## The mouse turns a camera: the pointer disappears, then comes back where it was.
func grab(yes: bool) -> void:
	_grabbed = yes
	_apply()


## Notes which device this gesture comes from.
func _note(e: InputEvent) -> void:
	if Settings.devices.to_ignore(e):
		return
	if e is InputEventMouseMotion:
		if not _grabbed:
			_follow(e.screen_relative)
	elif e is InputEventMouseButton or e is InputEventGesture:
		_show(true)
	elif e is InputEventKey and e.pressed or e is InputEventJoypadButton or e is InputEventJoypadMotion and _has_turned(e):
		_show(false)


func _follow(movement: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - _moved_at > STILL:
		_way = Vector2.ZERO
	_way += movement
	_moved_at = now
	if not shown and _way.length() > MEANT:
		_show(true)


## A stick that does not quite come back to the middle, or a steering wheel left turned, says nothing.
func _has_turned(e: InputEventJoypadMotion) -> bool:
	var key := [e.device, e.axis]
	if absf(e.axis_value - _axes.get(key, 0.0)) < TURNED:
		return false
	_axes[key] = e.axis_value
	return true


func _show(yes: bool) -> void:
	shown = yes
	_way = Vector2.ZERO
	_moved_at = Time.get_ticks_msec()
	_apply()


func _look() -> void:
	if not useful and Time.get_ticks_msec() - _moved_at > IN_SIGHT:
		shown = false
	if not Settings.testing:
		var window := get_window()
		_elsewhere = not window.has_focus() or not Rect2i(window.position, window.size).has_point(DisplayServer.mouse_get_position())
	_apply()


## Tests leave the mouse of the computer alone.
func _apply() -> void:
	_shield.visible = useful and not shown
	if not Settings.testing and Input.mouse_mode != mode():
		Input.mouse_mode = mode()
