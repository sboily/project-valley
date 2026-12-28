class_name SportGauges
extends Gauges
## Sports car: the big rev counter in the middle, with the speed in figures, between two smaller dials.

var _rev_counter: Dial
var _speedometer: Dial
var _fuel: Dial
var _heat: Dial


func _place_dials() -> void:
	var radius := _unit * 0.355
	_rev_counter = Dial.new(_middle, _unit * 0.465, 135.0, 405.0, _highest_revs())
	_speedometer = Dial.new(_at(-0.873, 0.5), radius, 130.0, 410.0, 320.0)
	_fuel = Dial.new(_at(0.873, 0.5), radius, 225.0, 135.0, 1.0)
	_heat = Dial.new(_at(0.873, 0.5), radius, 315.0, 405.0, 1.0)


func _draw_background(on: CanvasItem) -> void:
	super(on)
	for dial: Dial in [_speedometer, _fuel, _rev_counter]:
		on.draw_circle(dial.center, dial.radius * 1.06, Color(0.045, 0.047, 0.052), true, -1.0, true)
		on.draw_circle(dial.center, dial.radius, Color(0.017, 0.018, 0.021), true, -1.0, true)
		_draw_glow(on, dial.center, dial.radius * 0.95, Color(accent.lightened(0.2), 0.10))
		var rim := Color(accent.lightened(0.15), 0.9) if dial == _rev_counter else Color(0.32, 0.34, 0.37)
		on.draw_arc(dial.center, dial.radius * 1.03, 0.0, TAU, 96, rim, dial.radius * 0.018, true)
	var revs := Dial.Scale.every(1000.0, 200.0, int(_unit * 0.082), WHITE)
	revs.red = car.spec.max_rpm
	revs.divider = 1000.0
	revs.figures = 0.74
	_rev_counter.draw_scale(on, revs)
	_speedometer.draw_scale(on, Dial.Scale.every(40.0, 10.0, int(_unit * 0.050), WHITE))
	_draw_small_gauge(on, _fuel, WHITE, false, 0.95, 0.17)
	_draw_small_gauge(on, _heat, WHITE, true, 0.95, 0.17)
	Lettering.write_centered(on, tr("×1000 rpm"), _rev_counter.center + Vector2(0, -_unit * 0.215), int(_unit * 0.032), GREY)
	Lettering.write_centered(on, "km/h", _speedometer.center + Vector2(0, _unit * 0.15), int(_unit * 0.045), GREY)


func _draw() -> void:
	_speedometer.draw_needle(self, _kmh, RED)
	_fuel.draw_needle(self, _full, RED, 0.0, 0.80, 0.035, 0.0)
	_heat.draw_needle(self, _water(), RED, 0.0, 0.80, 0.035, 0.16)
	_rev_counter.draw_needle(self, _revs, RED, 0.0, 0.93, 0.024, 0.0)
	draw_circle(_middle, _unit * 0.175, Color(0.024, 0.025, 0.029), true, -1.0, true)
	draw_arc(_middle, _unit * 0.175, 0.0, TAU, 64, Color(0.25, 0.26, 0.28), _unit * 0.006, true)
	_write(_speed(), _at(0.0, 0.488), 0.155, WHITE)
	_write("km/h", _at(0.0, 0.598), 0.038, GREY)
	draw_rect(Rect2(_at(-0.075, 0.725), Vector2(0.15, 0.145) * _unit), Color(0.03, 0.032, 0.037))
	_write(_gear(), _at(0.0, 0.802), 0.125, _gear_tint(accent.lightened(0.55)))
	_draw_lamps(_at(0.873, 0.945), 0.10, 0.062)
	_draw_arrows(_at(0.0, 0.925), 0.50, 0.10)
	_write(_distance(), _at(-0.873, 0.945), 0.048, GREY)
