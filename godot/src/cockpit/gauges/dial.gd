class_name Dial
extends RefCounted
## A round gauge: its scale and its needle.

const RED := Color(1.0, 0.13, 0.08)

var center: Vector2
var radius: float
var highest: float  ## value at the end of the scale
var _from: float  ## angles of the two ends (rad, clockwise, 0 on the right)
var _to: float


## from, to: in degrees.
func _init(middle: Vector2, size: float, from: float, to: float, highest_value: float) -> void:
	center = middle
	radius = size
	highest = highest_value
	_from = deg_to_rad(from)
	_to = deg_to_rad(to)


func direction_at(value: float) -> Vector2:
	return Vector2.from_angle(_angle_at(clampf(value / highest, -0.02, 1.02)))


func _angle_at(share: float) -> float:
	return lerpf(_from, _to, share)


## Part of the edge of the dial, from one share of the scale to another.
func draw_arc(on: CanvasItem, distance: float, from_share: float, to_share: float, steps: int, color: Color, thickness: float) -> void:
	on.draw_arc(center, radius * distance, _angle_at(from_share), _angle_at(to_share), steps, color, radius * thickness, true)


## Look of a scale.
class Scale:
	var numbered := 1000.0  ## step of the figures
	var small := 200.0  ## step of the marks
	var font_size := 0  ## 0: no figures
	var color := Color.WHITE
	var red := INF  ## start of the red zone
	var divider := 1.0  ## of the figures
	var figures := 0.70  ## where they are, as a share of the radius
	var mark_length := 0.10

	static func every(step: float, small_step: float, size: int, tint: Color) -> Scale:
		var scale := Scale.new()
		scale.numbered = step
		scale.small = small_step
		scale.font_size = size
		scale.color = tint
		return scale


func draw_scale(on: CanvasItem, scale: Scale) -> void:
	for i in roundi(highest / scale.small) + 1:
		var value := i * scale.small
		var outwards := direction_at(value)
		var strong := absf(fposmod(value + scale.numbered * 0.001, scale.numbered)) < scale.numbered * 0.01
		var tint := RED if value >= scale.red else scale.color
		var inner := 0.965 - scale.mark_length * (1.0 if strong else 0.55)
		var thickness := radius * (0.020 if strong else 0.011)
		on.draw_line(center + outwards * radius * 0.965, center + outwards * radius * inner, tint if strong else Color(tint, 0.75), thickness, true)
		if strong and scale.font_size > 0:
			Lettering.write_centered(on, str(roundi(value / scale.divider)), center + outwards * radius * scale.figures, scale.font_size, tint)
	if scale.red < highest:
		draw_arc(on, 0.985, scale.red / highest, 1.0, 40, RED, 0.03)


## heel, tip: where the needle starts and ends, as shares of the radius. A negative heel: only the tip sticks out from a
## cover. hub: radius of the disc in the middle.
func draw_needle(on: CanvasItem, value: float, color: Color, heel := 0.16, tip := 0.90, wide := 0.032, hub := 0.13) -> void:
	var outwards := direction_at(value)
	var half := Vector2(-outwards.y, outwards.x) * radius * wide
	var point := center + outwards * radius * tip
	var foot := center - outwards * radius * heel
	on.draw_line(center + outwards * radius * maxf(0.2, -heel), point, Color(color, 0.16), radius * wide * 5.0, true)
	on.draw_colored_polygon(PackedVector2Array([foot - half * 1.2, foot + half * 1.2, point + half * 0.28, point - half * 0.28]), color)
	if hub <= 0.0:
		return
	on.draw_circle(center, radius * hub, Color(0.035, 0.036, 0.04), true, -1.0, true)
	on.draw_arc(center, radius * hub, 0.0, TAU, 40, Color(0.22, 0.23, 0.25), radius * 0.014, true)
