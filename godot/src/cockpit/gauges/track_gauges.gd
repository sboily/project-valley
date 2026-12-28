class_name TrackGauges
extends Gauges
## Racing screen: the engine speed as a coloured arc around the speed, the gear in large on the right.

var _rev_counter: Dial


func _place_dials() -> void:
	_rev_counter = Dial.new(_at(0.0, 0.60), _unit * 0.52, 160.0, 380.0, _highest_revs())


func _draw_background(on: CanvasItem) -> void:
	super(on)
	_draw_glow(on, _rev_counter.center, _rev_counter.radius * 1.3, Color(accent, 0.07))
	var revs := Dial.Scale.every(1000.0, 250.0, int(_unit * 0.075), WHITE)
	revs.red = car.spec.max_rpm
	revs.divider = 1000.0
	revs.figures = 0.74
	revs.mark_length = 0.07
	_rev_counter.draw_scale(on, revs)
	for side: float in [-1.0, 1.0]:
		var bracket := PackedVector2Array()
		for corner: Vector2 in [Vector2(0.62, 0.10), Vector2(1.18, 0.10), Vector2(1.30, 0.30), Vector2(1.30, 0.72), Vector2(1.18, 0.92), Vector2(0.66, 0.92)]:
			bracket.append(_at(side * corner.x, corner.y))
		on.draw_polyline(bracket, Color(accent, 0.55), 3.0, true)


func _draw() -> void:
	var share := clampf(_revs / _rev_counter.highest, 0.0, 1.0)
	_rev_counter.draw_arc(self, 1.03, 0.0, 1.0, 90, Color(0.07, 0.072, 0.08), 0.085)
	_rev_counter.draw_arc(self, 1.03, 0.0, share, maxi(int(90 * share), 2), _gear_tint(accent), 0.085)
	var outwards := _rev_counter.direction_at(_revs) * _rev_counter.radius
	draw_line(_rev_counter.center + outwards * 0.88, _rev_counter.center + outwards * 1.09, WHITE, _rev_counter.radius * 0.022, true)
	_write(_speed(), _at(0.0, 0.55), 0.30, WHITE)
	_write("km/h", _at(0.0, 0.72), 0.055, GREY)
	_write(tr("%d rpm") % (roundi(_revs / 50.0) * 50), _at(0.0, 0.86), 0.050, GREY)
	_write(_gear().trim_prefix("D"), _at(0.80, 0.42), 0.34, _gear_tint(WHITE))
	_write(tr("MANUAL") if car.drivetrain.manual else tr("AUTO"), _at(0.80, 0.62), 0.055, accent)
	_draw_lamps(_at(0.86, 0.80), 0.105, 0.075)
	_draw_arrows(_at(0.0, 0.73), 0.21, 0.095)
	_draw_bar(0.27, tr("FUEL"), _full, RED if _is_low_on_fuel() else accent)
	_draw_bar(0.49, tr("WATER"), _water(), accent)
	_draw_bar(0.71, tr("THROTTLE"), car.gas, accent)
	_write(_distance(), _at(-0.84, 0.875), 0.045, GREY)


func _draw_bar(down: float, label: String, share: float, color: Color) -> void:
	_write(label, _at(-1.02, down), 0.045, GREY, 0.0)
	var corner := _at(-1.02, down + 0.045)
	draw_rect(Rect2(corner, Vector2(0.36, 0.040) * _unit), Color(0.07, 0.072, 0.08))
	draw_rect(Rect2(corner, Vector2(0.36 * clampf(share, 0.0, 1.0), 0.040) * _unit), color)
