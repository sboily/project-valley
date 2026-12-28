class_name Tunnels
extends RefCounted
## Tells whether a place is inside a tunnel of the route, and how far from its exits.

const NOWHERE := -1000.0
const AROUND := 12.0  ## margin of the boxes that contain the tunnels (m)

var _points: PackedVector3Array
var _step: float
var _tubes: Array[Array] = []  ## closed tunnels: start and end as points of the centre line, box that contains them


func _init(points: PackedVector3Array, route: Dictionary) -> void:
	_points = points
	_step = route.step
	for t: Array in route.tunnels:
		if t[2] == "gallery":
			continue
		var start := t[0] * 1000.0 / _step as float
		var end := t[1] * 1000.0 / _step as float
		var box := AABB(points[maxi(floori(start) - 6, 0)], Vector3.ZERO)
		for i in range(maxi(floori(start) - 6, 0), mini(ceili(end) + 8, points.size())):
			box = box.expand(points[i])
		_tubes.append([start, end, box.grow(AROUND)])


## Distance to the nearest exit (m) if the point is in a tunnel; negative in front of the entrance; NOWHERE elsewhere.
func depth(p: Vector3) -> float:
	var deepest := NOWHERE
	for t in _tubes:
		if (t[2] as AABB).has_point(p):
			deepest = maxf(deepest, _depth_in(t[0], t[1], p))
	return deepest


func _depth_in(start: float, end: float, p: Vector3) -> float:
	var deepest := NOWHERE
	for i in range(maxi(floori(start) - 6, 0), mini(ceili(end) + 7, _points.size() - 1)):
		var q := _points[i]
		if absf(q.x - p.x) > 9.0 or absf(q.z - p.z) > 9.0 or p.y < q.y - 2.0 or p.y > q.y + 6.0:
			continue
		var segment := _points[i + 1] - q
		var u := clampf((p - q).dot(segment) / segment.length_squared(), 0.0, 1.0)
		if Vector2(q.x + segment.x * u - p.x, q.z + segment.z * u - p.z).length() < 6.0:
			deepest = maxf(deepest, minf(i + u - start, end - i - u) * _step)
	return deepest
