class_name PackRow
extends Button
## A pack of scenery, or several that go together: title, place on the route, state and progress. A press downloads it,
## or gives up.

const TINTS := {Packs.READY: Look.GREEN, Packs.BUSY: Color("8a5a00"), Packs.WAITING: Look.GREY, Packs.ABSENT: Look.BLACK, Packs.OUTDATED: Color("8a5a00")}

var _keys: Array
var _state := Look.label("", 17, Look.BLACK, true)
var _gauge := Look.gauge()


## key: only names the button; keys: the packs it stands for; where: "km 0 to 20".
func _init(key: String, title: String, where: String, keys: Array) -> void:
	_keys = keys
	name = "pack_" + key
	custom_minimum_size.y = 46
	Look.style(self, 18, 8)
	pressed.connect(_toggle)
	var row := Look.fill_with_row(self, 16)
	row.add_theme_constant_override("separation", 12)
	var title_label := Look.label(title, 18, Look.BLACK, true)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state.custom_minimum_size.x = 210
	_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in [title_label, Look.label(where, 15, Look.GREY), _state]:
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(label)
	_gauge.custom_minimum_size.y = 5
	_gauge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_gauge.offset_left = 3
	_gauge.offset_right = -3
	_gauge.offset_top = -8
	_gauge.offset_bottom = -3
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gauge)


## The least advanced of the packs.
func _worst_state() -> int:
	var states := _keys.map(func(key: String) -> int: return Packs.state_of(key))
	for state: int in [Packs.BUSY, Packs.WAITING, Packs.ABSENT, Packs.OUTDATED]:
		if state in states:
			return state
	return Packs.READY


func show_state() -> void:
	var state := _worst_state()
	var left := Packs.remaining(_keys)
	var total := 0
	for key: String in _keys:
		total += int(Packs.find(key).get("size", 0))
	var done := 100.0 * (1.0 - float(left) / maxf(total, 1.0))
	match state:
		Packs.READY:
			_state.text = tr("Installed")
		Packs.ABSENT:
			_state.text = tr("Download, %s") % bytes(left)
		Packs.OUTDATED:
			_state.text = tr("Update, %s") % bytes(left)
		Packs.WAITING:
			_state.text = tr("Waiting, %s") % bytes(left)
		_:
			_state.text = tr("Installing…") if left == 0 else "%d %%" % floori(done)
	_state.add_theme_color_override("font_color", TINTS[state])
	_gauge.visible = state == Packs.BUSY or state in [Packs.ABSENT, Packs.WAITING] and left < total
	_gauge.value = done


func _toggle() -> void:
	if _worst_state() in [Packs.BUSY, Packs.WAITING]:
		Packs.cancel(_keys)
	else:
		Packs.fetch(_keys)


static func bytes(n: int) -> String:
	return L10n.text("%s GB") % L10n.number(n / 1e9, 1) if n >= 995000000 else L10n.text("%d MB") % ceili(n / 1e6)
