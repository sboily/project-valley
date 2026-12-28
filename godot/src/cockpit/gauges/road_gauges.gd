class_name RoadGauges
extends Gauges
## Road cars and the all-terrain one ("adventure" style, in warmer colours): two equal dials and a screen between them.

var _rev_counter: Dial
var _speedometer: Dial
var _fuel: Dial
var _heat: Dial


func _is_adventure() -> bool:
	return car.spec.style == "adventure"


func _place_dials() -> void:
	var left := _at(-0.80, 0.52)
	var right := _at(0.80, 0.52)
	var radius := _unit * 0.44
	_rev_counter = Dial.new(left, radius, 135.0, 405.0, _highest_revs())
	_speedometer = Dial.new(right, radius, 135.0, 405.0, car.spec.highest_kmh)
	_fuel = Dial.new(left, radius, 118.0, 62.0, 1.0)
	_heat = Dial.new(right, radius, 118.0, 62.0, 1.0)


func _draw_background(on: CanvasItem) -> void:
	super(on)
	var tint := Color(1.0, 0.94, 0.82) if _is_adventure() else WHITE
	for dial: Dial in [_rev_counter, _speedometer]:
		on.draw_circle(dial.center, dial.radius * 1.05, Color(0.055, 0.057, 0.062), true, -1.0, true)
		on.draw_circle(dial.center, dial.radius, Color(0.014, 0.015, 0.018), true, -1.0, true)
		_draw_glow(on, dial.center, dial.radius * 0.9, Color(ORANGE if _is_adventure() else accent, 0.05))
		on.draw_arc(dial.center, dial.radius * 0.50, 0.0, TAU, 72, Color(0.11, 0.115, 0.125), dial.radius * 0.012, true)
	var revs := Dial.Scale.every(1000.0, 250.0 if car.spec.max_rpm > 5000.0 else 200.0, int(_unit * 0.078), tint)
	revs.red = car.spec.max_rpm
	revs.divider = 1000.0
	revs.figures = 0.72
	_rev_counter.draw_scale(on, revs)
	var speeds := Dial.Scale.every(20.0 if _speedometer.highest < 230.0 else 40.0, 10.0, int(_unit * 0.058), tint)
	speeds.figures = 0.71
	_speedometer.draw_scale(on, speeds)
	_draw_small_gauge(on, _fuel, tint, false, 0.965, 0.105)
	_draw_small_gauge(on, _heat, tint, true, 0.965, 0.105)
	Lettering.write_centered(on, tr("rpm ×1000"), _rev_counter.center + Vector2(0, -_unit * 0.17), int(_unit * 0.032), GREY)
	Lettering.write_centered(on, "km/h", _speedometer.center + Vector2(0, -_unit * 0.17), int(_unit * 0.040), GREY)
	var screen := Rect2(_at(-0.27, 0.09), Vector2(0.54, 0.82) * _unit)
	on.draw_rect(screen, Color(0.022, 0.024, 0.028))
	on.draw_rect(screen, Color(0.09, 0.095, 0.105), false, 2.0)


func _draw() -> void:
	var tint := ORANGE if _is_adventure() else RED
	_fuel.draw_needle(self, _full, tint, -0.74, 0.90, 0.020, 0.0)
	_heat.draw_needle(self, _water(), tint, -0.74, 0.90, 0.020, 0.0)
	_rev_counter.draw_needle(self, _revs, tint)
	_speedometer.draw_needle(self, _kmh, tint)
	_write(_gear(), _at(0.0, 0.25), 0.20, _gear_tint(WHITE))
	_write(_speed(), _at(0.0, 0.49), 0.17, WHITE)
	_write("km/h", _at(0.0, 0.60), 0.045, GREY)
	_write(_distance(), _at(0.0, 0.71), 0.055, Color(0.75, 0.78, 0.82))
	_draw_lamps(_at(0.0, 0.83), 0.115, 0.075)
	_draw_arrows(_at(0.0, 0.165), 0.195, 0.085)
