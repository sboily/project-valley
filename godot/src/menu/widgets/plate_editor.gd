class_name PlateEditor
extends Button
## The number plate of a player, drawn as on the car. A click or Enter, then letters and figures are typed; with a gamepad, up
## and down go through the characters, left and right change place. The last two places are the department.

const HEIGHT := 46.0  ## of the plate (pixels)
const DEPARTMENT := NumberPlate.LONGEST  ## first of the two places of the department

static var typing: PlateEditor  ## the one being edited; the menu leaves the keys to it meanwhile

var _plate_key: String
var _department_key: String
var _text := ""  ## as long as the longest plate, with spaces at the end
var _department := ""
var _place := 0
var _picture := NumberPlate.picture()  ## kept: before the first drive, no car holds it


func _init(seat: int) -> void:
	_plate_key = Settings.key_of("plate", seat)
	_department_key = Settings.key_of("department", seat)
	name = "plate"
	Look.style(self, 16, 6)
	custom_minimum_size = Vector2(HEIGHT * NumberPlate.SIZE.x / NumberPlate.SIZE.y + 20.0, HEIGHT + 14.0)
	pressed.connect(_start)
	Settings.change.connect(_read)
	_read()


func _exit_tree() -> void:
	if typing == self:
		_finish()


func _read() -> void:
	if typing != self:
		_text = String(Settings.value(_plate_key))
		_department = Settings.value(_department_key)
		queue_redraw()


func _start() -> void:
	typing = self
	_text = _text.rpad(NumberPlate.LONGEST)
	_place = 0
	queue_redraw()


## An empty plate keeps the previous number.
func _finish() -> void:
	typing = null
	var text := NumberPlate.tidy(_text.strip_edges())
	var department := NumberPlate.tidy_department(_department, Settings.value(_department_key))
	if text != "" and text != Settings.value(_plate_key):
		Settings.adjust(_plate_key, text)
	if department != Settings.value(_department_key):
		Settings.adjust(_department_key, department)
	_read()


func _input(e: InputEvent) -> void:
	if typing != self:
		return
	if e is InputEventMouseButton and e.pressed:
		_finish()
		return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return
	get_viewport().set_input_as_handled()
	if not e.is_pressed():
		return
	if e is InputEventKey and _type(e):
		return
	if e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel"):
		_finish()
	elif e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
		_move(-1 if e.is_action_pressed("ui_left", true) else 1)
	elif e.is_action_pressed("ui_up", true) or e.is_action_pressed("ui_down", true):
		_turn(1 if e.is_action_pressed("ui_up", true) else -1)


## True if the key wrote or rubbed out something.
func _type(e: InputEventKey) -> bool:
	if e.keycode == KEY_BACKSPACE:
		if _character() == " ":
			_move(-1)
		_write(" ")
		return true
	var c := String.chr(e.unicode).to_upper() if e.unicode > 0 else ""
	if c not in _allowed() and e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9:
		c = String.chr(e.physical_keycode)  # French keyboards want Shift for the figures: not here
	if c == "" or c not in _allowed():
		return false
	_write(c)
	_move(1)
	return true


func _allowed() -> String:
	return NumberPlate.CHARACTERS if _place < DEPARTMENT else NumberPlate.SMALL


func _character() -> String:
	return _text[_place] if _place < DEPARTMENT else _department[_place - DEPARTMENT]


func _write(c: String) -> void:
	if _place < DEPARTMENT:
		_text[_place] = c
	elif c in NumberPlate.SMALL:
		_department[_place - DEPARTMENT] = c
	queue_redraw()


func _move(step: int) -> void:
	_place = clampi(_place + step, 0, DEPARTMENT + 1)
	queue_redraw()


func _turn(step: int) -> void:
	var allowed := _allowed()
	_write(allowed[posmod(allowed.find(_character()) + step, allowed.length())])


func _draw() -> void:
	var width := HEIGHT * NumberPlate.SIZE.x / NumberPlate.SIZE.y
	var corner := (size - Vector2(width, HEIGHT)) / 2.0
	var scale_up := HEIGHT / NumberPlate.SIZE.y
	draw_rect(Rect2(corner - Vector2(2, 2), Vector2(width, HEIGHT) + Vector2(4, 4)), Look.BLACK)
	var characters: Array[Rect2] = []
	for cell in NumberPlate.cells(_text, _department):
		var area: Rect2 = cell[0]
		var place := Rect2(corner + Vector2(area.position.x, NumberPlate.SIZE.y - area.end.y) * scale_up, area.size * scale_up)
		var part: Rect2 = cell[1]
		draw_texture_rect_region(_picture, place, Rect2(part.position * _picture.get_size(), part.size * _picture.get_size()))
		characters.append(place)
	if typing == self:  # the first two cells are the band and the margin, those of the department are the last two
		var current := characters[_place + 2 if _place < DEPARTMENT else characters.size() - 2 + _place - DEPARTMENT]
		draw_rect(Rect2(current.position.x, corner.y + HEIGHT - 6.0, current.size.x, 5.0), Look.GREEN)
		draw_rect(current.grow(1.0), Look.GREEN, false, 2.0)
