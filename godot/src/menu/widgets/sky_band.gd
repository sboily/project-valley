class_name SkyBand
extends Control
## The twenty-four hours of a day, in the colours of the sky. A click, a drag or the arrow keys choose the time.

signal chosen(h: float)

var hour := 12.0:
	set(v):
		hour = v
		queue_redraw()
var _day_cycle: DayCycle
var _background := GradientTexture1D.new()


func _init(day_cycle: DayCycle) -> void:
	_day_cycle = day_cycle
	custom_minimum_size = Vector2(200, 50)
	focus_mode = Control.FOCUS_ALL
	_background.width = 512
	paint_sky()
	Settings.change.connect(paint_sky)


## Colours of the sky from the sunrise and sunset of the season.
func paint_sky() -> void:
	var markers := _day_cycle.markers()
	var g := Gradient.new()
	var tints := [[-1.7, "0b1230"], [-0.7, "27407c"], [-0.15, "d98a5a"], [0.5, "f0c583"], [1.8, "8fbbe0"]]
	var slots := PackedFloat32Array([0.0])
	var colors := PackedColorArray([Color("0b1230")])
	for t: Array in tints:
		slots.append((markers.x + t[0]) / 24.0)
		colors.append(Color(t[1]))
	tints.reverse()
	for t: Array in tints:
		slots.append((markers.y - t[0]) / 24.0)
		colors.append(Color(t[1]))
	g.offsets = slots
	g.colors = colors
	_background.gradient = g
	queue_redraw()


func _draw() -> void:
	var r := Rect2(0, 6, size.x, size.y - 24)
	draw_texture_rect(_background, r, false)
	draw_rect(r, Look.BLACK, false, 2.0)
	var font := get_theme_default_font()
	for h in range(0, 25, 3):
		var x := h / 24.0 * size.x
		draw_line(Vector2(x, r.end.y), Vector2(x, r.end.y + 4), Look.MUTED, 2.0)
		var t := tr("%d:00") % h
		var l := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(clampf(x - l / 2.0, 0.0, size.x - l), size.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Look.MUTED)
	var c := hour / 24.0 * size.x
	draw_rect(Rect2(c - 5, 1, 10, r.size.y + 10), Look.BLACK)
	draw_rect(Rect2(c - 3, 3, 6, r.size.y + 6), Look.YELLOW if has_focus() else Look.WHITE)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT or e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		grab_focus()
		chosen.emit(snappedf(clampf(e.position.x / size.x, 0.0, 1.0) * 24.0, 1.0 / 12.0))
		accept_event()
	elif e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
		chosen.emit(snappedf(hour, 0.25) + (-0.25 if e.is_action_pressed("ui_left", true) else 0.25))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()
