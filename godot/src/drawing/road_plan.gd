class_name RoadPlan
extends Node2D
## The roads around a point, drawn in metres; after that the drawing only has to be moved and turned. Used by the
## navigation screen and by the round map.

const RADIUS := 900.0  ## roads drawn around the car (m)
const WIDTHS: Array[float] = [15.0, 13.0, 11.0, 9.0, 7.0, 5.5, 4.5]  ## depending on the importance of the road (m)
const EDGE := Color(0.015, 0.02, 0.026)
const ROUTE_EDGE := Color(0.70, 0.84, 1.0)
const ROUTE := Color(0.16, 0.50, 1.0)

var network: RoadNetwork
var center := Vector2.INF
var reach := RADIUS
var thickness := 1.0  ## for a smaller drawing, the roads are wider than they really are, and lighter
var tints: Array[Color] = [Color(0.40, 0.45, 0.52), Color(0.235, 0.27, 0.32)]  ## main roads, small ones
var _lines: Array[Line] = []


class Line:
	var points: PackedVector2Array
	var importance := 0
	var on_route := false


func recenter(place: Vector2) -> void:
	if center.distance_to(place) < reach * 0.3:
		return
	center = place
	_lines.clear()
	var segments := network.around(place, reach)
	segments.sort()
	var i := 0
	while i < segments.size():
		var road := network.road(segments[i])
		var line := Line.new()
		line.on_route = road == 0
		line.importance = 0 if road == 0 else network.importance(road)
		line.points = PackedVector2Array([_on_plan(segments[i])])
		while true:
			line.points.append(_on_plan(segments[i] + 1))
			i += 1
			if i >= segments.size() or segments[i] != segments[i - 1] + 1 or network.road(segments[i]) != road:
				break
		_lines.append(line)
	_lines.sort_custom(func(a: Line, b: Line) -> bool: return a.importance > b.importance)
	queue_redraw()


func _on_plan(i: int) -> Vector2:
	return Vector2(network.points[i].x, network.points[i].z) - center


func _draw() -> void:
	for line in _lines:
		draw_polyline(line.points, EDGE, (WIDTHS[line.importance] + 5.0) * thickness)
	for line in _lines:
		if not line.on_route:
			draw_polyline(line.points, tints[int(line.importance >= 3)], WIDTHS[line.importance] * thickness)
	for line in _lines:
		if line.on_route:
			draw_polyline(line.points, ROUTE_EDGE, 19.0 * thickness)
			draw_polyline(line.points, ROUTE, 14.0 * thickness)
