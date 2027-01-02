class_name RoadPlan
extends Node2D
## The roads around a point, drawn in metres; after that the drawing only has to be moved and turned. Used by the
## navigation screen and by the round map. A town has hundreds of them: the next drawing is prepared by a background task
## while the car drives on over the present one.

const RADIUS := 900.0  ## roads drawn around the car (m)
const WIDTHS: Array[float] = [15.0, 13.0, 11.0, 9.0, 7.0, 5.5, 4.5]  ## depending on the importance of the road (m)
const EDGE := Color(0.015, 0.02, 0.026)
const ROUTE_EDGE := Color(0.70, 0.84, 1.0)
const ROUTE := Color(0.16, 0.50, 1.0)
const GUIDE := Color("45f1bf")
const AGAIN := 0.3  ## share of the reach after which the drawing is made again
const SHARPEST := 0.5  ## the corner of a bend sticks out by twice the half width at most

var guide := PackedVector2Array():
	set(value):
		if not is_same(guide, value):
			guide = value
			queue_redraw()
var network: RoadNetwork
var center := Vector2.INF
var reach := RADIUS
var thickness := 1.0  ## for a smaller drawing, the roads are wider than they really are, and lighter
var tints: Array[Color] = [Color(0.40, 0.45, 0.52), Color(0.235, 0.27, 0.32)]  ## main roads, small ones
var _drawn := Drawing.new()
var _next: Drawing  ## under way
var _task := -1


class Line:
	var points: PackedVector2Array
	var importance := 0
	var on_route := false


## Everything as a single list of triangles, from the bottom to the top.
class Drawing:
	var center := Vector2.INF
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var corners := PackedInt32Array()

	func add(line: PackedVector2Array, color: Color, width: float) -> void:
		var last := line.size() - 1
		var before := Vector2.ZERO
		for i in last + 1:
			var after := line[i].direction_to(line[i + 1]) if i < last else before
			if i == 0:
				before = after
			var side := (before + after).normalized().orthogonal()
			side *= width / 2.0 / maxf(side.dot(after.orthogonal()), SHARPEST)
			if i < last:
				var n := points.size()
				corners.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
			points.append(line[i] + side)
			points.append(line[i] - side)
			colors.append(color)
			colors.append(color)
			before = after


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func recenter(place: Vector2) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show(_next)
	var far := center.distance_to(place)
	if far < reach * AGAIN:
		return
	_next = Drawing.new()
	_next.center = place
	if far > reach:  # the first time, or put back somewhere else: nothing to show meanwhile
		_prepare(_next, network)
		_show(_next)
	else:
		_task = WorkerThreadPool.add_task(_prepare.bind(_next, network), false, "map")


func _show(drawing: Drawing) -> void:
	_drawn = drawing
	center = drawing.center
	queue_redraw()


func _prepare(drawing: Drawing, roads: RoadNetwork) -> void:
	roads.in_use.lock()
	var lines := _lines(roads, drawing.center)
	roads.in_use.unlock()
	for line in lines:
		drawing.add(line.points, EDGE, (WIDTHS[line.importance] + 5.0) * thickness)
	for line in lines:
		if not line.on_route:
			drawing.add(line.points, tints[int(line.importance >= 3)], WIDTHS[line.importance] * thickness)
	for line in lines:
		if line.on_route:
			drawing.add(line.points, ROUTE_EDGE, 19.0 * thickness)
			drawing.add(line.points, ROUTE, 14.0 * thickness)


## The small ones first: the others pass over them.
func _lines(roads: RoadNetwork, middle: Vector2) -> Array[Line]:
	var lines: Array[Line] = []
	var segments := roads.around(middle, reach)
	segments.sort()
	var i := 0
	while i < segments.size():
		var road := roads.road(segments[i])
		var line := Line.new()
		line.on_route = roads.on_route(road)
		line.importance = roads.importance(road)
		line.points = PackedVector2Array([_flat(roads.points[segments[i]]) - middle])
		while true:
			line.points.append(_flat(roads.points[segments[i] + 1]) - middle)
			i += 1
			if i >= segments.size() or segments[i] != segments[i - 1] + 1 or roads.road(segments[i]) != road:
				break
		lines.append(line)
	lines.sort_custom(func(a: Line, b: Line) -> bool: return a.importance > b.importance)
	return lines


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _draw() -> void:
	if not _drawn.corners.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _drawn.corners, _drawn.points, _drawn.colors)
	if guide.size() >= 2:
		var path := PackedVector2Array()
		for p in guide:
			path.append(p - center)
		draw_polyline(path, EDGE, 13 * thickness, true)
		draw_polyline(path, GUIDE, 8 * thickness, true)
		draw_circle(path[-1], 10 * thickness, EDGE)
		draw_circle(path[-1], 7 * thickness, GUIDE)
