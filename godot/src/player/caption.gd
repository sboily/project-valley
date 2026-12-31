class_name Caption
extends CanvasLayer
## A line of text at the bottom of a player's picture, which fades by itself once there has been time to read it: name of
## the view, controls of the drone. When it is long, it takes several lines, upwards.

const FADING := 1.0  ## (s)
const FROM_BOTTOM := 41.0  ## (px)
const ABOVE_THE_MAP := 120.0  ## in a narrow picture, to stay above the name of the road too (px)
const ABOVE_THE_ROAD := 96.0  ## in a low one, where the name of the road and the speed take the whole width (px)

var _label := Label.new()
var _time_left := 0.0


func _init() -> void:
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN  # its height is that of its lines
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", Lettering.FONT)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_label.add_theme_constant_override("outline_size", 6)
	_label.hide()
	add_child(_label)


func announce(text: String) -> void:
	_label.text = text
	_make_room()
	_label.modulate.a = 1.0
	_label.show()
	_time_left = FADING + 0.8 + 0.04 * text.length()


## Beside the small map; above it where there is no room left beside.
func _make_room() -> void:
	var picture := _label.get_viewport_rect().size
	var room := MiniMap.room_beside(picture)
	var bottom := FROM_BOTTOM
	if picture.x < MiniMap.NARROW:
		bottom = room.x + ABOVE_THE_MAP
		room = Vector2(MiniMap.MARGIN, picture.x - MiniMap.MARGIN)
	elif picture.y < MiniMap.LOW:
		bottom += ABOVE_THE_ROAD
	_label.offset_left = room.x
	_label.offset_right = room.y - picture.x
	_label.offset_bottom = -bottom
	_label.offset_top = -bottom


func clear() -> void:
	_label.hide()


func _process(delta: float) -> void:
	if _label.visible:
		_make_room()
		_time_left -= delta
		_label.modulate.a = clampf(_time_left / FADING, 0.0, 1.0)
		_label.visible = _time_left > 0.0
