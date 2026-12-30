class_name Gauges
extends Control
## Instrument cluster in front of the steering wheel, placed on the dashboard by cockpit.gd. Each kind of car has its
## own: sport_gauges.gd, road_gauges.gd, track_gauges.gd, old_gauges.gd, horizon_gauges.gd.
##
## The background (scales, figures) is drawn once; needles and numbers are redrawn twenty to thirty times a second, as
## long as you are in the cockpit.

const WHITE := Color(0.96, 0.97, 1.0)
const GREY := Color(0.50, 0.53, 0.57)
const RED := Dial.RED
const ORANGE := Color(1.0, 0.60, 0.12)
const BLUE := Color(0.25, 0.55, 1.0)
const GREEN := Color(0.2, 0.9, 0.35)
const DARK := Color(0.010, 0.011, 0.013)
const OFF := Color(0.16, 0.165, 0.175)  ## warning lamp that is off: it can barely be made out

var car: Car
var accent := Color.WHITE

var _unit := 1.0  ## height of the cluster (px): everything is drawn in proportion
var _middle: Vector2
var _revs := 0.0  ## displayed values, slightly damped
var _kmh := 0.0
var _full := 1.0
var _temperature := 0.0
var _wait := 0.0
var _glow: GradientTexture2D  ## white gradient from the centre to the edge, tinted when used
var _backdrop := Control.new()


## style: see Garage.
static func create(style: String) -> Gauges:
	match style:
		"sport":
			return SportGauges.new()
		"track":
			return TrackGauges.new()
		"old":
			return OldGauges.new()
		"horizon":
			return HorizonGauges.new()
	return RoadGauges.new()


func _ready() -> void:
	_unit = size.y
	_middle = size * 0.5
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	_glow = GradientTexture2D.new()
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 256
	_glow.height = 256
	_place_dials()
	_backdrop.set_anchors_preset(PRESET_FULL_RECT)
	_backdrop.show_behind_parent = true
	_backdrop.draw.connect(func() -> void: _draw_background(_backdrop))
	add_child(_backdrop)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_backdrop.queue_redraw()


func _place_dials() -> void:
	pass


## What never changes: drawn on a layer of its own.
func _draw_background(on: CanvasItem) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, size), DARK)


## Follows the car; returns true when the picture must be redrawn.
func advance(delta: float, period: float) -> bool:
	var kmh := car.linear_velocity.length() * 3.6
	_revs = lerpf(_revs, car.drivetrain.rpm, 1.0 - exp(-22.0 * delta))
	_kmh = lerpf(_kmh, 0.0 if kmh < 0.6 else kmh, 1.0 - exp(-14.0 * delta))
	_temperature = minf(_temperature + delta / 90.0, 1.0)
	var fuel := car.player.fuel if car.player else null
	_full = lerpf(_full, fuel.share() if fuel and fuel.factor() > 0.0 else 1.0, 1.0 - exp(-3.0 * delta))
	_wait -= delta
	if _wait > 0.0:
		return false
	_wait = period
	queue_redraw()
	return true


# ----------------------------------------------------------------- readings

func _speed() -> String:
	return "%d" % roundi(_kmh)


func _distance() -> String:
	return L10n.number(_km(), 1) + " km"


func _km() -> float:
	return car.player.road_km() if car.player else 0.0


## Coolant: 0 cold, 1 far too hot.
func _water() -> float:
	return 0.12 + 0.40 * _temperature


func _is_low_on_fuel() -> bool:
	return _full < Fuel.RESERVE


func _gear() -> String:
	return "R" if car.drivetrain.gear < 0 else ("" if car.drivetrain.manual else "D") + str(car.drivetrain.gear)


## Colour of the gear, which turns red when the engine turns too fast.
func _gear_tint(usual: Color) -> Color:
	return RED if car.drivetrain.rpm > float(car.spec.max_rpm) * 0.94 else usual


## End of the scale of the engine speeds.
func _highest_revs() -> float:
	return ceilf(float(car.spec.max_rpm) * 1.06 / 1000.0) * 1000.0


# ------------------------------------------------------------- parts to draw. Places and sizes are in heights of the cluster

func _write(text: String, place: Vector2, font_size: float, color: Color, alignment := 0.5) -> void:
	Lettering.write_centered(self, text, place, int(_unit * font_size), color, alignment)


## Place on the cluster: heights to the right of the middle, heights from the top.
func _at(right: float, down: float) -> Vector2:
	return Vector2(_middle.x + _unit * right, _unit * down)


func _draw_glow(on: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	on.draw_texture_rect(_glow, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## Turn signal lamps: two green arrows, "gap" away on either side of a point.
func _draw_arrows(center: Vector2, gap: float, arrow_size: float) -> void:
	for side: int in [1, -1]:
		var place := center - Vector2(gap * side, 0.0) * _unit
		_draw_arrow_socket(place, arrow_size * _unit)
		Pictograms.arrow(self, place, arrow_size * _unit, side, GREEN if car.signals.is_lit(side) else Color(0.11, 0.115, 0.125))


func _draw_arrow_socket(_place: Vector2, _size: float) -> void:
	pass


## Warning lamps: lights, full beam, handbrake, reserve, engine.
func _draw_lamps(center: Vector2, spacing: float, lamp_size: float) -> void:
	var places: Array[Vector2] = []
	for i in 5:
		places.append(center + Vector2((i - 2) * spacing * _unit, 0.0))
	var height := lamp_size * _unit
	var lights := car.headlights
	Pictograms.headlight(self, places[0], height, false, GREEN if lights.lit else OFF)
	Pictograms.headlight(self, places[1], height, true, BLUE if lights.full_beam and lights.lit else OFF)
	Pictograms.handbrake(self, places[2], height, RED if car.handbrake > 0.5 else OFF)
	Pictograms.fuel(self, places[3], height * 0.85, ORANGE if _is_low_on_fuel() else OFF)
	Pictograms.engine(self, places[4], height * 0.9, RED if car.damage.broken_down() else ORANGE if car.damage.wear > Damage.WEAKENING else OFF)


## Fuel and temperature at the edge of a dial, with a red part at the risky end.
func _draw_small_gauge(on: CanvasItem, dial: Dial, color: Color, is_water: bool, edge: float, font_size: float) -> void:
	dial.draw_arc(on, edge, 0.0, 1.0, 30, Color(color, 0.55), 0.012)
	if is_water:
		dial.draw_arc(on, edge, 0.86, 1.0, 12, RED, 0.035)
	else:
		dial.draw_arc(on, edge, 0.0, 0.13, 12, RED, 0.035)
	for i in 5:
		var outwards := dial.direction_at(i * 0.25) * dial.radius
		on.draw_line(dial.center + outwards * edge, dial.center + outwards * (edge - (0.10 if i % 2 == 0 else 0.06)), color, dial.radius * 0.014, true)
	Lettering.write_centered(on, "C" if is_water else "E", dial.center + dial.direction_at(0.03) * dial.radius * 0.74, int(dial.radius * font_size), color)
	Lettering.write_centered(on, "H" if is_water else "F", dial.center + dial.direction_at(0.97) * dial.radius * 0.74, int(dial.radius * font_size), color)
