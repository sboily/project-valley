class_name FilmFrame
extends Control
## What is laid over the picture of a film: two black bars, where and when it takes place, what is said, and the dark.

const BAR := 58.0  ## height of a bar (px)
const LEFT := 64.0  ## of the words (px)
const FADING := 0.6  ## of what is written (s)

var bars := 1.0  ## 0 to 1
var dark := 0.0  ## 0 to 1
var _location := Look.label("", 23, Look.ACCENT, true)
var _line := Look.label("", 24, Look.TEXT, true)


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for label: Label in [_location, _line]:
		label.add_theme_color_override("font_shadow_color", Color.BLACK)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.modulate.a = 0.0
		add_child(label)


## parts: the place, the time; those that are empty are left out.
func locate(parts: Array[String]) -> void:
	_location.text = "     /     ".join(parts.filter(func(x: String) -> bool: return x != ""))


## lines: what is said: text, from, to (s); place_shown: when the place is written (s).
func say(lines: Array[Array], place_shown: Vector2, time: float) -> void:
	_location.position = Vector2(LEFT, size.y - 153)
	_location.modulate.a = fade(place_shown, time)
	_line.position = Vector2(LEFT, size.y - 116)
	_line.modulate.a = 0.0
	for line in lines:
		if time >= line[1] and time < line[2]:
			_line.text = line[0]
			_line.modulate.a = fade(Vector2(line[1], line[2]), time)
	queue_redraw()


static func fade(shown: Vector2, time: float) -> float:
	return smoothstep(shown.x, shown.x + FADING, time) * (1.0 - smoothstep(shown.y - FADING, shown.y, time))


func _draw() -> void:
	var h := BAR * bars
	draw_rect(Rect2(0, 0, size.x, h), Color.BLACK)
	draw_rect(Rect2(0, size.y - h, size.x, h), Color.BLACK)
	_draw_behind_words(h)
	var shade := maxf(_line.modulate.a, _location.modulate.a)
	for i in 48:
		var opacity := pow(1.0 - i / 48.0, 2.0)
		draw_rect(Rect2(0, size.y - h - 5 * (i + 1), size.x, 5), Color(0, 0, 0, 0.78 * shade * opacity))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark))


## For a film that writes more than that. bar: height of the bars (px).
func _draw_behind_words(_bar: float) -> void:
	pass
