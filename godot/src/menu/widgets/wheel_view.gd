class_name WheelView
extends Control
## The wheel and pedals as the game reads them, live, and the last button pressed.

const CENTER := Vector2(78, 75)

var _state: Label  ## where to write what the wheel says


func _init(state: Label) -> void:
	_state = state
	name = "wheel_view"
	custom_minimum_size = Vector2(330, 150)


func _process(_delta: float) -> void:
	var v := Settings.devices.steering_wheel
	_state.text = v.readable() + (tr(" Last button: %s.") % tr(v.last_button) if v.present and v.last_button != "" else "")
	queue_redraw()


func _draw() -> void:
	var v := Settings.devices.steering_wheel
	var c := CENTER
	var tint := Look.BLACK if v.present else Color(Look.GREY, 0.45)
	draw_arc(c, 60, 0, TAU, 64, tint, 13.0, true)
	for a: float in [0.0, PI / 2.0, PI]:
		draw_line(c, c + Vector2.from_angle(a - deg_to_rad(v.angle)) * 56.0, tint, 11.0, true)
	draw_circle(c, 19, tint)
	var top := Vector2.from_angle(-PI / 2.0 - deg_to_rad(v.angle))
	draw_line(c + top * 53.0, c + top * 67.0, Look.YELLOW if v.present else Look.WHITE, 7.0)
	var t := "%d°" % roundi(absf(v.angle))
	Lettering.write(self, t, c + Vector2(0.0, 5.0), 15, Look.WHITE, 0.5, Look.bold())
	var i := 0
	for x: Array in [[tr("Clutch"), v.clutch, Look.GREY], [tr("Brake"), v.brake, Look.RED], [tr("Gas"), v.gas, Look.GREEN]]:
		var r := Rect2(172 + i * 54, 14, 30, 108)
		draw_rect(Rect2(r.position.x, r.end.y - r.size.y * x[1], r.size.x, r.size.y * x[1]), x[2])
		draw_rect(r, tint, false, 2.0)
		draw_string(get_theme_default_font(), Vector2(r.get_center().x - 24, 142), x[0], HORIZONTAL_ALIGNMENT_CENTER, 48, 15, tint)
		i += 1
