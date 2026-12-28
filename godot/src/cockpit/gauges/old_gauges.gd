class_name OldGauges
extends Gauges
## Old truck: enamelled dials with black ink and a mechanical odometer.

const INK := Color(0.07, 0.055, 0.04)
const NEEDLE := Color(0.06, 0.045, 0.035)
const ODOMETER := 48210.0  ## its kilometres before this journey

var _speedometer: Dial
var _fuel: Dial
var _heat: Dial


func _place_dials() -> void:
	_speedometer = Dial.new(_middle, _unit * 0.46, 140.0, 400.0, 120.0)
	_fuel = Dial.new(_at(-0.80, 0.48), _unit * 0.27, 150.0, 390.0, 1.0)
	_heat = Dial.new(_at(0.80, 0.48), _unit * 0.27, 150.0, 390.0, 1.0)


func _draw_background(on: CanvasItem) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, size), Color(0.62, 0.56, 0.42))
	for dial: Dial in [_speedometer, _fuel, _heat]:
		on.draw_circle(dial.center, dial.radius * 1.03, Color(0.12, 0.10, 0.075), true, -1.0, true)
		on.draw_circle(dial.center, dial.radius, Color(0.80, 0.74, 0.58), true, -1.0, true)
		_draw_glow(on, dial.center, dial.radius * 1.35, Color(0.90, 0.85, 0.70, 0.8))
	var speeds := Dial.Scale.every(20.0, 5.0, int(_unit * 0.085), INK)
	speeds.figures = 0.68
	speeds.mark_length = 0.12
	_speedometer.draw_scale(on, speeds)
	Lettering.write_centered(on, "km/h", _middle + Vector2(0, -_unit * 0.13), int(_unit * 0.055), INK)
	_draw_enamel(on, _fuel, tr("DIESEL"), "0", "1")
	_draw_enamel(on, _heat, tr("WATER"), "40", "110")


func _draw_enamel(on: CanvasItem, dial: Dial, label: String, lowest: String, highest: String) -> void:
	var marks := Dial.Scale.every(0.5, 0.125, 0, INK)
	marks.mark_length = 0.16
	dial.draw_scale(on, marks)
	var font_size := int(_unit * 0.045)
	Lettering.write_centered(on, label, dial.center + Vector2(0, dial.radius * 0.55), font_size, INK)
	Lettering.write_centered(on, lowest, dial.center + dial.direction_at(0.04) * dial.radius * 0.62, font_size, INK)
	Lettering.write_centered(on, highest, dial.center + dial.direction_at(0.96) * dial.radius * 0.62, font_size, INK)


func _draw() -> void:
	_fuel.draw_needle(self, _full, NEEDLE, 0.2, 0.80, 0.045, 0.14)
	_heat.draw_needle(self, _water(), NEEDLE, 0.2, 0.80, 0.045, 0.14)
	var figures := "%05d" % roundi(ODOMETER + _km())
	for i in 5:
		draw_rect(Rect2(_at((i - 2.5) * 0.062, 0.70), Vector2(0.056, 0.085) * _unit), Color(0.05, 0.045, 0.04))
		_write(figures[i], _at((i - 2.0) * 0.062 - 0.003, 0.742), 0.070, Color(0.9, 0.86, 0.75))
	_speedometer.draw_needle(self, _kmh, NEEDLE, 0.2, 0.86, 0.026, 0.09)
	_draw_lamps(_at(-0.80, 0.92), 0.11, 0.075)
	_draw_arrows(_at(0.0, 0.615), 0.15, 0.075)


func _draw_arrow_socket(place: Vector2, arrow_size: float) -> void:
	draw_circle(place, arrow_size * 0.85, Color(0.06, 0.05, 0.04), true, -1.0, true)
