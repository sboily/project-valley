class_name ChoiceRow
extends Button
## A row of settings: a title, and a value between two arrows. Left and right change the value, Enter or a click go to
## the next one.

const VALUE_WIDTH := 190.0
const ARROW_MARGIN := 16.0  ## extra room either side of the chevron for a click (px)
const NO_YES: Array[String] = ["No", "Yes"]
const DRIVING: Array[String] = ["Standard", "Assisted"]
const GEARBOXES: Array[String] = ["Automatic", "Manual"]

var _key: String
var _values: Array
var _names: Array
var _value := Look.label("", 18, Look.TEXT, true)
var _previous := Arrow.new(-1)
var _next := Arrow.new(1)
var _slider: HSlider


## key: name of the setting; values and their displayed names go together.
func _init(title: String, key: String, values: Array, names: Array, slider := false) -> void:
	_key = key
	_values = values
	_names = names
	name = "choice_" + key
	custom_minimum_size.y = 41
	Look.style(self, 18, 10)
	var row := Look.fill_with_row(self, 18)
	var label := Look.label(title, 18, Look.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_value.custom_minimum_size.x = VALUE_WIDTH
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if slider:
		_add_slider(row)
	for x: Control in [_previous, _value, _next]:
		row.add_child(x)
	if _names == NO_YES:
		_previous.hide()
		_next.hide()
		_value.custom_minimum_size.x = VALUE_WIDTH + 52
	pressed.connect(_step.bind(1, true))
	Settings.change.connect(_show_value)  # it can also change from elsewhere, like full screen with F11
	_show_value()


## Dragging the volume does not add another stop on the keyboard or gamepad.
func _add_slider(row: HBoxContainer) -> void:
	_slider = HSlider.new()
	_slider.name = "level"
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.scrollable = false
	_slider.max_value = _values.size() - 1
	_slider.step = 1
	_slider.custom_minimum_size = Vector2(300, 32)
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.add_theme_stylebox_override("slider", Look.surface(Look.LINE, 3))
	for state: String in ["grabber_area", "grabber_area_highlight"]:
		_slider.add_theme_stylebox_override(state, Look.surface(Look.ACCENT, 3))
	_slider.value_changed.connect(func(level: float) -> void:
		grab_focus()
		Settings.adjust(_key, _values[int(level)]))
	row.add_child(_slider)
	var gap := Control.new()
	gap.custom_minimum_size.x = 20
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)


## One column of a table of choices: their names, or their values.
static func column(table: Array, index: int) -> Array:
	return table.map(func(row: Array) -> Variant: return row[index])


## The value of the setting, or the nearest one: the time may be any.
func _index() -> int:
	var current: Variant = Settings.value(_key)
	if current is String:
		return maxi(_values.find(current), 0)
	var gaps := _values.map(func(value: Variant) -> float: return absf(float(value) - float(current)))
	return gaps.find(gaps.min())


func _show_value() -> void:
	var i := _index()
	_value.text = _names[i]
	_previous.shown = i > 0
	_next.shown = i < _values.size() - 1
	if _slider:
		_slider.set_value_no_signal(i)
	if _names == NO_YES:
		queue_redraw()


## Two-state choices have a switch as well as a readable yes or no.
func _draw() -> void:
	if _names != NO_YES:
		return
	var on := _index() == 1
	var centre := Vector2(size.x - 39, size.y / 2.0)
	var track := Look.surface(Look.ACCENT if on else Color("556372"), 0, 10)
	draw_style_box(track, Rect2(centre - Vector2(20, 10), Vector2(40, 20)))
	draw_circle(centre + Vector2(10 if on else -10, 0), 7, Look.BLACK if on else Look.TEXT, true, -1.0, true)


func _step(step: int, loop: bool) -> void:
	var i := _index() + step
	Settings.adjust(_key, _values[posmod(i, _values.size()) if loop else clampi(i, 0, _values.size() - 1)])


func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
		_step(-1 if e.is_action_pressed("ui_left", true) else 1, false)
		accept_event()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var arrow := _previous.get_global_rect().grow(ARROW_MARGIN)
		var back := _previous.visible and arrow.has_point(get_global_transform() * e.position)
		_step(-1 if back else 1, not back)
		accept_event()
		grab_focus()


## A small chevron, dimmed at the ends without moving the value.
class Arrow extends Control:
	var shown := true:
		set(yes):
			shown = yes
			queue_redraw()
	var _direction: int

	func _init(direction: int) -> void:
		_direction = direction
		custom_minimum_size = Vector2(22, 0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		var point := c + Vector2(3 * _direction, 0)
		var back := c - Vector2(3 * _direction, 0)
		var tint := Look.ACCENT if shown else Color(Look.MUTED, 0.24)
		draw_polyline([back - Vector2(0, 6), point, back + Vector2(0, 6)], tint, 2.0, true)
