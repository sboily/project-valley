class_name HorizonGauges
extends Gauges
## Wide screen without dials: the speed in the middle, engine speed as a ribbon on either side.

const BARS := 44  ## on each side
const EMPTY := Color(0.085, 0.09, 0.10)


func _draw() -> void:
	_draw_ribbon()
	_write(_speed(), _at(0.0, 0.36), 0.46, WHITE)
	_write("km/h", _at(0.0, 0.63), 0.085, GREY)
	_write(_gear(), _at(0.0, 0.83), 0.20, _gear_tint(accent.lightened(0.35)))
	Pictograms.fuel(self, _at(-1.55, 0.81), _unit * 0.10, ORANGE if _is_low_on_fuel() else WHITE)
	_draw_bar(-1.05, _full, ORANGE if _is_low_on_fuel() else Color(0.82, 0.85, 0.9))
	_draw_bar(1.05, _water(), Color(0.82, 0.85, 0.9))
	_write("%d °C" % roundi(20.0 + _water() * 135.0), _at(1.62, 0.81), 0.075, GREY)
	_draw_lamps(_at(2.25, 0.81), 0.16, 0.11)
	_draw_arrows(_at(0.0, 0.27), 0.68, 0.17)
	_write(_distance(), _at(-2.25, 0.81), 0.09, GREY)


func _draw_ribbon() -> void:
	var spacing := (size.x * 0.5 - _unit * 0.75) / BARS
	var lit := clampf(_revs / float(car.spec.max_rpm), 0.0, 1.0) * BARS
	for i in BARS:
		var color := RED if i > BARS * 0.90 else accent.lerp(ORANGE, float(i) / BARS)
		var height := _unit * (0.10 + 0.26 * pow(float(i) / BARS, 1.4))
		for side: float in [-1.0, 1.0]:
			var foot := Vector2(_middle.x + side * (_unit * 0.62 + i * spacing), _unit * 0.60)
			draw_line(foot, foot + Vector2(side * height * 0.25, -height), color if lit > i else EMPTY, spacing * 0.55, true)


func _draw_bar(right: float, share: float, color: Color) -> void:
	var corner := _at(right - 0.38, 0.785)
	draw_rect(Rect2(corner, Vector2(0.76, 0.05) * _unit), EMPTY)
	draw_rect(Rect2(corner, Vector2(0.76 * share, 0.05) * _unit), color)
