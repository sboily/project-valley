class_name CarCard
extends Button
## A car of the garage: its picture, its name and its figures.

const WIDTH := 340
const PICTURE := 131  ## its height, when there is room (pixels)
const FIGURES := 94  ## height of what is written under it

var chosen := false:
	set(yes):
		chosen = yes
		_band.add_theme_stylebox_override("panel", Look.surface(Look.ACCENT if yes else Color.TRANSPARENT, 8, 0))
		for label: Label in _labels:
			label.add_theme_color_override("font_color", Look.BLACK if yes else Look.TEXT)
var _band := PanelContainer.new()
var _labels: Array[Label] = []


## model: an entry of Garage.MODELS; lower: by how much the picture is cut to leave room on the page (pixels).
func _init(model: Dictionary, lower := 0) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name = "car_" + model.key
	custom_minimum_size = Vector2(WIDTH, PICTURE - lower + FIGURES)
	Look.style(self, 18, 3)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var picture := TextureRect.new()
	picture.texture = load("res://assets/garage/%s.jpg" % model.key)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = PICTURE - lower
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(picture)
	_band.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_band)
	_add_figures(model)


func _add_figures(model: Dictionary) -> void:
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.add_child(lines)
	var top_speed: float = model.measures[0]
	var to_100: float = model.measures[1]  # zero for the truck, which takes far too long
	var liveliness := tr("0 to 100 in %s s") % L10n.number(to_100, 1) if to_100 > 0.0 else tr("4.8 tonnes")
	_labels = [
		Look.label(model.name, 20, Look.TEXT, true),
		Look.label(model.kind, 14, Look.TEXT),
		Look.label("%d km/h  ·  %s" % [top_speed, liveliness], 16, Look.TEXT, true),
	]
	for label in _labels:
		lines.add_child(label)
