class_name Caption
extends CanvasLayer
## A line of text at the bottom of a player's picture, which fades by itself once there has been time to read it: name of
## the view, controls of the drone.

const FADING := 1.0  ## (s)

var _label := Label.new()
var _time_left := 0.0


func _init() -> void:
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -64
	_label.offset_bottom = -20
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", Lettering.FONT)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_label.add_theme_constant_override("outline_size", 6)
	_label.hide()
	add_child(_label)


func announce(text: String) -> void:
	_label.text = text
	_label.modulate.a = 1.0
	_label.show()
	_time_left = FADING + 0.8 + 0.04 * text.length()


func clear() -> void:
	_label.hide()


func _process(delta: float) -> void:
	if _label.visible:
		_time_left -= delta
		_label.modulate.a = clampf(_time_left / FADING, 0.0, 1.0)
		_label.visible = _time_left > 0.0
