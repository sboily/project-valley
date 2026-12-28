class_name ChoiceRow
extends Button
## A row of settings: a title, and a value between two arrows. Left and right change the value, Enter or a click go to
## the next one.

const VALUE_WIDTH := 190.0
const BACK_ARROW := Vector2(290.0, 210.0)  ## a click between these distances to the right edge goes back
const NO_YES: Array[String] = ["No", "Yes"]
const DRIVING: Array[String] = ["Standard", "Assisted"]
const GEARBOXES: Array[String] = ["Automatic", "Manual"]

var _key: String
var _values: Array
var _names: Array
var _value := Look.label("", 18, Look.BLACK, true)
var _previous := Arrow.new(-1)
var _next := Arrow.new(1)


## key: name of the setting; values and their displayed names go together.
func _init(title: String, key: String, values: Array, names: Array) -> void:
	_key = key
	_values = values
	_names = names
	name = "choice_" + key
	custom_minimum_size.y = 41
	Look.style(self, 18, 10)
	var row := Look.fill_with_row(self, 18)
	var label := Look.label(title, 18, Look.BLACK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_value.custom_minimum_size.x = VALUE_WIDTH
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for x: Control in [label, _previous, _value, _next]:
		row.add_child(x)
	pressed.connect(_step.bind(1, true))
	Settings.change.connect(_show_value)  # it can also change from elsewhere, like full screen with F11
	_show_value()


## One column of a table of choices: their names, or their values.
static func column(table: Array, index: int) -> Array:
	return table.map(func(row: Array) -> Variant: return row[index])


func _index() -> int:
	var current: Variant = Settings.value(_key)
	for i in _values.size():
		if _values[i] == current if current is String else is_equal_approx(float(_values[i]), float(current)):
			return i
	return 0


func _show_value() -> void:
	var i := _index()
	_value.text = _names[i]
	_previous.shown = i > 0
	_next.shown = i < _values.size() - 1


func _step(step: int, loop: bool) -> void:
	var i := _index() + step
	Settings.adjust(_key, _values[posmod(i, _values.size()) if loop else clampi(i, 0, _values.size() - 1)])


func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
		_step(-1 if e.is_action_pressed("ui_left", true) else 1, false)
		accept_event()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var from_right: float = size.x - e.position.x
		var back := from_right > BACK_ARROW.y and from_right < BACK_ARROW.x
		_step(-1 if back else 1, not back)
		accept_event()
		grab_focus()


## A small triangle, hidden at the ends of the list without moving the rest.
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
		if shown:
			var c := size / 2.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(6 * _direction, 0), c + Vector2(-5 * _direction, -7), c + Vector2(-5 * _direction, 7)]), Look.BLACK)
