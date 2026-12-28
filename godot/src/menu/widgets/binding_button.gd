class_name BindingButton
extends Button
## The key, button or axis assigned to an action. A click, then the next key or button pressed takes its place: Esc gives
## up, Delete leaves the action without a control.

const AXIS_THRESHOLD := 0.65  ## how far a stick or a trigger must go to be chosen

static var listening: BindingButton  ## the one waiting for a key; the menu leaves the controls to it meanwhile

var _action: String
var _slot: int  ## see Controls
var _font_size: int


func _init(action: String, slot: int, font_size: int, margin: int) -> void:
	_action = action
	_slot = slot
	_font_size = font_size
	name = "%s_%d" % [action, slot]
	Look.style(self, font_size, margin)
	_show_control()
	pressed.connect(_listen)
	Settings.change.connect(_show_control)


func _exit_tree() -> void:
	if listening == self:
		listening = null


func _show_control() -> void:
	if listening != self:
		text = Settings.controls.label(_action, _slot)
		add_theme_font_size_override("font_size", _font_size)


func _listen() -> void:
	if listening:
		return
	listening = self
	text = tr("Press a key…") if _slot < Controls.GAMEPAD else tr("Press a button…")
	add_theme_font_size_override("font_size", 13)


func _stop() -> void:
	listening = null
	_show_control()


func _input(e: InputEvent) -> void:
	if listening != self:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		_take_key(e.physical_keycode)
	elif e is InputEventMouseButton and e.pressed:
		get_viewport().set_input_as_handled()
		_stop()
	else:
		var code := _code_of(e)
		if code != "":
			get_viewport().set_input_as_handled()
			_assign(code)


func _take_key(key: Key) -> void:
	var opens_menu := _action == "pause"  # which must keep at least one key
	if key == KEY_ESCAPE and not opens_menu:
		_stop()
	elif key in [KEY_BACKSPACE, KEY_DELETE]:
		if opens_menu and _slot != Controls.KEY_2:
			_stop()
		else:
			_assign(null)
	elif _slot < Controls.GAMEPAD:
		_assign(key)


## What a gamepad or the steering wheel sends, as written in Controls; empty if it does not suit this slot.
func _code_of(e: InputEvent) -> String:
	if e.device == SteeringWheel.DEVICE:
		if e is InputEventJoypadButton and e.pressed and _slot == Controls.WHEEL:
			return "b%d" % (e.button_index % SteeringWheel.DRIVING + SteeringWheel.DRIVING)
	elif _slot == Controls.GAMEPAD:
		if e is InputEventJoypadButton and e.pressed:
			return "b%d" % e.button_index
		if e is InputEventJoypadMotion and absf(e.axis_value) > AXIS_THRESHOLD:
			return "a%d%s" % [e.axis, "+" if e.axis_value > 0.0 else "-"]
	return ""


func _assign(control: Variant) -> void:
	listening = null
	Settings.bind(_action, _slot, control)
