class_name VoyageProfile
extends Control
## The road to the chalet seen from the side: its altitude from the departure to the end, its stages, and how far the journey has got.

const LEFT := 23.0  ## and right (px)
const NAMES := 62.0  ## room under the drawing, for two rows of names (px)
const ROW := 31.0  ## from one of these rows to the other (px)
const TOP := 20.0  ## room above for the altitudes (px)
const EVERY := 3.0  ## between two points of the curve (px)
const AHEAD := Color("78beff")

var journey: VoyageLog
var _world: World


## journey: under way, over, or one that has not begun yet.
func _init(world: World, shown: VoyageLog) -> void:
	_world = world
	journey = shown
	custom_minimum_size.y = 200
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _end() -> float:
	return Stages.LIST[-1].km


func _x(km: float) -> float:
	return remap(clampf(km, journey.start_km, _end()), journey.start_km, _end(), LEFT, size.x - LEFT)


func _altitude(km: float) -> float:
	var i := roundi(km * 1000.0 / float(_world.route.step))
	return _world.points[clampi(i, 0, _world.points.size() - 1)].y


func _draw() -> void:
	var floor_y := size.y - NAMES
	var heights := PackedFloat32Array()
	var count := ceili((size.x - 2.0 * LEFT) / EVERY)
	for i in count + 1:
		heights.append(_altitude(lerpf(journey.start_km, _end(), float(i) / count)))
	var lowest := _lowest(heights) - 120.0
	var highest := 0.0
	for h in heights:
		highest = maxf(highest, h)
	var curve := PackedVector2Array()
	for i in heights.size():
		curve.append(Vector2(lerpf(LEFT, size.x - LEFT, float(i) / count), remap(heights[i], lowest, highest, floor_y, TOP)))
	var behind := clampi(roundi((_x(journey.km) - LEFT) / (size.x - 2.0 * LEFT) * count), 0, count)
	_fill(curve.slice(0, behind + 1), floor_y, Look.ACCENT)
	_fill(curve.slice(behind), floor_y, AHEAD)
	_draw_stage(journey.start_km, journey.from, {}, 0, curve, true)
	var row := 1
	for i in range(Stages.after(journey.start_km), Stages.LIST.size()):
		_draw_stage(Stages.LIST[i].km, Stages.LIST[i].name, _moment(i), row, curve, i < journey.next)
		row = 1 - row
	if journey.next < Stages.LIST.size():
		var car := curve[behind]
		draw_circle(car, 8.0, Look.NIGHT, true, -1.0, true)
		draw_circle(car, 5.5, Look.TEXT, true, -1.0, true)


static func _lowest(heights: PackedFloat32Array) -> float:
	var found := INF
	for h in heights:
		found = minf(found, h)
	return found


func _fill(curve: PackedVector2Array, floor_y: float, colour: Color) -> void:
	if curve.size() < 2:
		return
	var outline := curve.duplicate()
	outline.append_array([Vector2(curve[-1].x, floor_y), Vector2(curve[0].x, floor_y)])
	draw_colored_polygon(outline, Color(colour, 0.20))
	draw_polyline(curve, colour, 2.5, true)


func _moment(stage: int) -> Dictionary:
	for moment in journey.passed:
		if int(moment.stage) == stage:
			return moment
	return {}


## The line of a stage, its altitude at the top, and under it its name and when one got there, or how far it is.
func _draw_stage(km: float, title: String, moment: Dictionary, row: int, curve: PackedVector2Array, behind: bool) -> void:
	var x := _x(km)
	var top := curve[clampi(roundi((x - LEFT) / EVERY), 0, curve.size() - 1)]
	var foot := size.y - NAMES
	var colour := Look.ACCENT if behind else Look.MUTED
	draw_line(Vector2(x, top.y), Vector2(x, foot + 5.0 + ROW * row), Color(colour, 0.55), 1.0)
	draw_circle(Vector2(x, top.y), 4.0, colour, true, -1.0, true)
	var altitude := ChaletSite.frame().origin.y if km == _end() else _altitude(km)  # the house is above the road
	_write(Vector2(x, top.y - 9.0), "%s m" % L10n.whole(altitude), 13, Look.MUTED)
	var below := tr("km %d") % roundi(km - journey.start_km)
	if not moment.is_empty():
		var minutes := floori(float(moment.hour) * 60.0 + 0.01) % 1440
		below = "%s  ·  %s" % [tr("%d:%02d") % [minutes / 60, minutes % 60], L10n.hours(moment.duration)]
	elif km == journey.start_km:
		below = ""
	_write(Vector2(x, foot + 17.0 + ROW * row), title, 15, Look.TEXT if behind else Color(Look.TEXT, 0.82), Look.bold())
	_write(Vector2(x, foot + 31.0 + ROW * row), below, 12, colour)


## Centred there, or against the edge of the drawing.
func _write(at: Vector2, text: String, font_size: int, colour: Color, font: Font = Look.FONT) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(clampf(at.x - width / 2.0, 0.0, size.x - width), at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
