class_name Navigation
extends Control
## Navigation screen of the dashboard: the roads around the car, the route in blue, the next village, the altitude,
## the time, and what the radio plays.

const SIZE := Vector2i(960, 540)
const BACKGROUND := Color(0.050, 0.060, 0.072)
const BLUE := Color(0.16, 0.50, 1.0)
const WHITE := Color(0.95, 0.97, 1.0)
const GREY := Color(0.55, 0.60, 0.66)
const SIGN := Color(0.024, 0.030, 0.038, 0.95)
const LINE := Color(0.13, 0.15, 0.18)
const CENTER := Vector2(0.69, 0.66)  ## place of the car on the screen

var car: Car
var _plan := RoadPlan.new()
var _wait := 0.0
var _zoom := 0.8  ## pixels per metre
var _place := {}
var _heading := 0.0


func _ready() -> void:
	clip_contents = true
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_preset(PRESET_FULL_RECT)
	background.show_behind_parent = true
	add_child(background)
	_plan.show_behind_parent = true
	add_child(_plan)


func advance(delta: float, period: float) -> bool:
	_wait -= delta
	if _wait > 0.0 or car.player == null:
		return false
	_wait = period
	_place = car.player.place()
	_plan.network = car.player.network()
	_plan.guide = car.player.directions.line
	var position_3d := car.player.world_position()
	var here := Vector2(position_3d.x, position_3d.z)
	_plan.recenter(here)
	var forwards := car.global_basis.z
	_heading = atan2(-forwards.x, -forwards.z)  # north is towards -z
	var pace := clampf(car.linear_velocity.length() / 36.0, 0.0, 1.0)
	_zoom = lerpf(_zoom, lerpf(0.95, 0.52, pace), 0.06)
	var turned := Transform2D(_heading, Vector2.ZERO).scaled(Vector2(_zoom, _zoom))
	turned.origin = Vector2(SIZE) * CENTER + turned.basis_xform(_plan.center - here)
	_plan.transform = turned
	queue_redraw()
	return true


func _write(text: String, place: Vector2, font_size: int, color: Color) -> void:
	Lettering.write_centered(self, text, place, font_size, color, 0.0)


func _draw() -> void:
	if _place.is_empty():
		return
	_draw_car(Vector2(SIZE) * CENTER)
	_draw_next_village()
	_draw_road_name(_place.road_name)
	_draw_compass(Vector2(898, 62))
	_draw_radio(car.player.radio().lines())


func _draw_car(here: Vector2) -> void:
	draw_circle(here, 40.0, Color(BLUE, 0.25), true, -1.0, true)
	_draw_pointer(here, Vector2(24, 33), 25.0, 14.0, Color(0.02, 0.04, 0.08))
	_draw_pointer(here, Vector2(18, 26), 19.0, 10.0, WHITE)


## Arrow head pointing upwards. size: half width, height above the place; tail, notch: how far below it the ends and the middle go.
func _draw_pointer(place: Vector2, size: Vector2, tail: float, notch: float, tint: Color) -> void:
	var corners: Array[Vector2] = [Vector2(0, -size.y), Vector2(size.x, tail), Vector2(0, notch), Vector2(-size.x, tail)]
	draw_colored_polygon(PackedVector2Array(corners.map(func(corner: Vector2) -> Vector2: return place + corner)), tint)


## The panel on the left: little information, but readable from the seat.
func _draw_next_village() -> void:
	draw_rect(Rect2(0, 0, 366, SIZE.y), SIGN)
	draw_rect(Rect2(366, 0, 3, SIZE.y), LINE)
	var guide := car.player.directions
	var name_here := String(_place.next_village)
	if guide.active():
		name_here = guide.title
		_write(_distance(guide.metres / 1000) if guide.metres > 0 else "…", Vector2(28, 82), 68, WHITE)
	elif _place.district != "":
		name_here = _place.district
		_write("Briançon", Vector2(28, 82), 54, WHITE)
	else:
		_draw_arrow(Vector2(56, 82))
		_write(_distance(_place.remaining), Vector2(98, 82), 68, WHITE)
	var y := 156.0
	for line in _cut(name_here, 40, 318.0):
		_write(line, Vector2(28, y), 40, GREY.lightened(0.4))
		y += 46.0
	draw_rect(Rect2(28, 282, 310, 3), LINE)
	_write("%d m" % _place.altitude, Vector2(28, 334), 52, WHITE)
	draw_rect(Rect2(28, 384, 310, 12), LINE)
	draw_rect(Rect2(28, 384, 310.0 * clampf(_place.km / _place.total, 0.0, 1.0), 12), BLUE)
	_write(_place.hour, Vector2(28, 466), 58, WHITE)


## The current road, at the bottom. A long name is written smaller.
func _draw_road_name(road_name: String) -> void:
	if road_name == "":
		return
	var font_size := 40
	var wide := Lettering.width(road_name, font_size)
	if wide > 500.0:
		font_size = maxi(int(font_size * 500.0 / wide), 24)
		wide = Lettering.width(road_name, font_size)
	var x := SIZE.x * CENTER.x - wide * 0.5
	draw_rect(Rect2(x - 22, 462, wide + 44, 62), SIGN)
	_write(road_name, Vector2(x, 493), font_size, WHITE)


## Above the map, as long as the radio is on: the station, and what it plays.
func _draw_radio(lines: PackedStringArray) -> void:
	if lines.is_empty():
		return
	draw_rect(Rect2(385, 16, 460, 104), SIGN)
	Pictograms.notes(self, Vector2(425, 66), 54.0, BLUE)
	_write(Lettering.shortened(lines[0], 40, 370.0), Vector2(464, 45), 40, WHITE)
	_write(Lettering.shortened(lines[1], 32, 370.0), Vector2(464, 91), 32, GREY.lightened(0.4))


func _draw_compass(center: Vector2) -> void:
	draw_circle(center, 40.0, SIGN, true, -1.0, true)
	var north := Vector2.UP.rotated(_heading)
	var side := north.orthogonal() * 11.0
	draw_colored_polygon(PackedVector2Array([center + north * 30.0, center + side, center - side]), Color(1.0, 0.22, 0.16))
	draw_colored_polygon(PackedVector2Array([center - north * 30.0, center + side, center - side]), Color(0.75, 0.78, 0.82))


## Splits a name that is too long between two words, over two lines at most.
func _cut(text: String, font_size: int, wide: float) -> PackedStringArray:
	var lines := PackedStringArray([""])
	for word in text.replace("-", "- ").split(" ", false):
		var longer := lines[-1] + ("" if lines[-1].ends_with("-") or lines[-1] == "" else " ") + word
		if Lettering.width(longer, font_size) <= wide or lines[-1] == "":
			lines[-1] = longer
		elif lines.size() < 2:
			lines.append(word)
		else:
			break
	return lines


func _draw_arrow(p: Vector2) -> void:
	draw_line(p + Vector2(0, 26), p + Vector2(0, -12), BLUE, 11.0, true)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -32), p + Vector2(23, -4), p + Vector2(-23, -4)]), BLUE)


func _distance(km: float) -> String:
	return "%d m" % (roundi(km * 100.0) * 10) if km < 0.995 else L10n.number(km, 1) + " km"
