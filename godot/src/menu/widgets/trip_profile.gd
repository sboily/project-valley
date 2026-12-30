class_name TripProfile
extends Control
## The altitude and the speed all along a trip, one above the other. Under the mouse: the figures of that place.

const LEFT := 46.0  ## room for the graduations (px)
const RIGHT := 14.0
const TITLE := 22.0  ## above each drawing (px)
const FOOT := 20.0  ## for the kilometres (px)
const APART := 10.0
const SHARE := 0.55  ## of the height, for the altitude
const GRID := Color("38434f")
const HEIGHT := Color("7fe2b2")
const SPEED := Color("78beff")
const STEPS: Array[float] = [1.0, 2.0, 5.0]
const TEXT := 13

var _trip: Trip
var _pointed := -1  ## sample under the mouse


func _init(trip: Trip) -> void:
	_trip = trip
	custom_minimum_size.y = 250
	mouse_exited.connect(_point_at.bind(-1))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var share: float = (e.position.x - LEFT) / (size.x - LEFT - RIGHT)
		_point_at(clampi(roundi(share * (_trip.heights.size() - 1)), 0, _trip.heights.size() - 1))


func _point_at(sample: int) -> void:
	if sample != _pointed:
		_pointed = sample
		queue_redraw()


func _draw() -> void:
	if _trip.heights.size() < 2:
		return
	var room := size.y - 2.0 * TITLE - FOOT - APART
	var above := Rect2(LEFT, TITLE, size.x - LEFT - RIGHT, room * SHARE)
	var below := Rect2(LEFT, above.end.y + APART + TITLE, above.size.x, room * (1.0 - SHARE))
	var lowest: float = _trip.heights.min()
	var highest: float = maxf(_trip.heights.max(), lowest + 40.0)
	_draw_curve(above, tr("Altitude (m)"), _trip.heights, Vector2(lowest - (highest - lowest) * 0.08, highest), HEIGHT, true)
	var speeds := _trip.speeds.map(func(v: float) -> float: return v * 3.6)
	_draw_curve(below, tr("Speed (km/h)"), speeds, Vector2(0.0, maxf(speeds.max(), 20.0)), SPEED, false)
	_draw_kilometres(below)
	if _pointed >= 0:
		_draw_pointed(above, below, speeds)


## limits: values at the bottom and at the top of the drawing.
func _draw_curve(area: Rect2, title: String, values: Array, limits: Vector2, colour: Color, filled: bool) -> void:
	_write(Vector2(area.position.x, area.position.y - 7.0), title, Look.MUTED)
	var apart := _round_step((limits.y - limits.x) / 4.0)
	var line := ceilf(limits.x / apart) * apart
	while line <= limits.y:
		var y := remap(line, limits.x, limits.y, area.end.y, area.position.y)
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID, 1.0)
		_write(Vector2(0.0, y + 4.0), L10n.whole(line), Look.MUTED, LEFT - 8.0)
		line += apart
	var curve := PackedVector2Array()
	for i in values.size():
		curve.append(_spot(area, i, values[i], limits))
	if filled:
		var outline := curve.duplicate()
		outline.append_array([area.end, Vector2(area.position.x, area.end.y)])
		draw_colored_polygon(outline, Color(colour, 0.14))
	draw_polyline(curve, colour, 2.0, true)


func _spot(area: Rect2, i: int, value: float, limits: Vector2) -> Vector2:
	return Vector2(area.position.x + area.size.x * i / (_trip.heights.size() - 1), remap(value, limits.x, limits.y, area.end.y, area.position.y))


func _draw_kilometres(area: Rect2) -> void:
	var length := (_trip.heights.size() - 1) * _trip.step / 1000.0
	var apart := _round_step(length / 8.0)
	var km := 0.0
	while km <= length + 0.001:
		var x := area.position.x + area.size.x * km / length
		draw_line(Vector2(x, area.end.y), Vector2(x, area.end.y + 4.0), Look.MUTED, 1.0)
		var text := L10n.number(km, 0 if apart >= 1.0 else 1) + (" km" if km == 0.0 else "")
		_write(Vector2(x - 30.0, area.end.y + 17.0), text, Look.MUTED, 60.0, HORIZONTAL_ALIGNMENT_CENTER)
		km += apart


func _draw_pointed(above: Rect2, below: Rect2, speeds: Array) -> void:
	var x := above.position.x + above.size.x * _pointed / (_trip.heights.size() - 1)
	draw_line(Vector2(x, above.position.y), Vector2(x, below.end.y), Look.MUTED, 1.0)
	var text := "km %s  ·  %s m  ·  %d km/h" % [
		L10n.number(_pointed * _trip.step / 1000.0, 1), L10n.whole(_trip.heights[_pointed]), roundi(speeds[_pointed])]
	var width := Look.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT + 1).x + 16.0
	var box := Rect2(clampf(x - width / 2.0, above.position.x, above.end.x - width), above.position.y - TITLE + 1.0, width, TITLE - 1.0)
	draw_rect(box, Look.BLACK)
	draw_string(Look.FONT, box.position + Vector2(8.0, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT + 1, Look.WHITE)


## 1, 2 or 5, times a power of ten: the first of them that is not smaller.
static func _round_step(least: float) -> float:
	var power := pow(10.0, floorf(log(maxf(least, 0.001)) / log(10.0)))
	for m in STEPS:
		if m * power >= least * 0.999:
			return m * power
	return 10.0 * power


func _write(at: Vector2, text: String, colour: Color, width := -1.0, side := HORIZONTAL_ALIGNMENT_RIGHT) -> void:
	draw_string(Look.FONT, at, text, side if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT, width, TEXT, colour)
