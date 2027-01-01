class_name Viewfinder
extends Control
## What is laid over the picture while the family is photographed: the corners of the frame, the self-timer, what is said, the flash and the dark.

const CORNER := 46.0  ## length of their arms (px)
const MARGIN := 0.05  ## of the frame, share of the height of the picture
const SPARE := 78.0  ## below the frame, for the words (px)

var dark := 0.0  ## 0 to 1
var white := 0.0  ## the flash, 0 to 1
var aims := false  ## the frame and the self-timer are shown
var left := 0.0  ## before the picture is taken (s)
var _line := Look.label("", 24, Look.TEXT, true)


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_line.add_theme_color_override("font_shadow_color", Color.BLACK)
	_line.add_theme_constant_override("shadow_offset_y", 2)
	_line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	_line.add_theme_constant_override("outline_size", 6)
	add_child(_line)


func clear() -> void:
	white = 0.0
	aims = false
	_line.modulate.a = 0.0


func say(words: String, opacity: float) -> void:
	_line.text = words
	_line.modulate.a = opacity
	_line.reset_size()
	_line.position = Vector2((size.x - _line.size.x) / 2.0, size.y - SPARE + 14.0)
	queue_redraw()


## What the picture will keep, a little smaller: the whole of it is trimmed in photo_album.gd.
func _inside() -> Rect2:
	var kept := Vector2(minf(size.x, size.y * PhotoAlbum.ASPECT), minf(size.y, size.x / PhotoAlbum.ASPECT))
	var frame := Rect2((size - kept) / 2.0, kept).grow(-size.y * MARGIN)
	frame.size.y = minf(frame.size.y, size.y - SPARE - frame.position.y)
	return frame


func _draw() -> void:
	if aims:
		var frame := _inside()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var p := frame.position + frame.size * corner
			var inwards := (Vector2.ONE - corner * 2.0) * CORNER
			for line: Array in [[7.0, Color(0, 0, 0, 0.35)], [3.0, Look.WHITE]]:
				draw_polyline(PackedVector2Array([p + Vector2(inwards.x, 0), p, p + Vector2(0, inwards.y)]), line[1], line[0], true)
		_draw_timer(frame.position + Vector2(frame.size.x - 46.0, 46.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, white))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark))


## The seconds left, in a ring that closes.
func _draw_timer(centre: Vector2) -> void:
	if left <= 0.0:
		return
	draw_circle(centre, 27.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_arc(centre, 24.0, -PI / 2.0, -PI / 2.0 + TAU * fposmod(left, 1.0), 40, Look.ACCENT, 4.0, true)
	Lettering.write(self, str(ceili(left)), centre + Vector2(0, 9.5), 27, Look.WHITE, 0.5, Look.bold())
