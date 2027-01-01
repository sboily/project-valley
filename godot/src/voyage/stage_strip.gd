class_name StageStrip
extends Control
## The journey to the chalet in one line: a dot for each stage, at its distance from the others, what is behind in yellow, and the car.

const LINE := 4.0  ## (px)
const DOT := 6.0
const AHEAD := Color(1, 1, 1, 0.30)
const MARGIN := 9.0  ## at both ends (px)

var journey: VoyageLog


func _init(shown: VoyageLog) -> void:
	journey = shown
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(240, 22)


func _draw() -> void:
	var y := size.y / 2.0
	var end: float = Stages.LIST[-1].km
	var place := func(km: float) -> Vector2:
		return Vector2(remap(clampf(km, journey.start_km, end), journey.start_km, end, MARGIN, size.x - MARGIN), y)
	var car: Vector2 = place.call(journey.km)
	draw_line(place.call(journey.start_km), place.call(end), AHEAD, LINE)
	draw_line(place.call(journey.start_km), car, Look.ACCENT, LINE)
	draw_circle(place.call(journey.start_km), DOT - 1.0, Look.ACCENT, true, -1.0, true)
	for i in range(Stages.after(journey.start_km), Stages.LIST.size()):
		var behind := i < journey.next
		var p: Vector2 = place.call(Stages.LIST[i].km)
		draw_circle(p, DOT, Look.ACCENT if behind else Look.NIGHT, true, -1.0, true)
		if not behind:
			draw_circle(p, DOT - 1.0, Look.TEXT if i == journey.next else AHEAD.lerp(Look.NIGHT, 0.2), false, 2.0, true)
	draw_circle(car, DOT + 2.5, Look.NIGHT, true, -1.0, true)
	var tip := PackedVector2Array([car + Vector2(7.0, 0.0), car + Vector2(-5.0, 6.0), car + Vector2(-2.5, 0.0), car + Vector2(-5.0, -6.0)])
	draw_colored_polygon(tip, Look.TEXT)
