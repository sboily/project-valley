class_name RoadPath
extends RefCounted
## The road as seen by an autopilot: where to pass, and how much it bends. File driving_lines.bin, written by
## the workshop ("workshop driving-lines").
##
## A place on the road is a pair: u, along the route, in points of the centre line (one every 6 m, with decimals); n,
## the offset from the centre line in metres, positive to the right when coming from Grenoble. The direction of travel
## is 1 towards Briançon and -1 towards Grenoble.
##
## The side roads (branches.gd) come after the route: their u goes on from there, and grows as they lead away from it.

enum {CLOSED, OUTBOUND, INBOUND}  ## line that takes the whole road, or that stays in the right-hand lane of each direction
const WIDE := 1.2  ## room to keep between the middle of a car and the edge of the road (m)
const LOST := 45.0  ## this far from the axis, the car may be on another road (m)
const PAST_THE_END := 8.0  ## the same beyond an end (m)
const JUNCTION_PACE := 5.0  ## at which a side road is left for the route (m/s)

var axis: PackedVector3Array  ## in world position
var spacing := 6.0
var _d := PackedFloat32Array()  ## eight floats per point: three offsets, three curvatures, vertical curvature, half width
var _roads: Array[Vector2i] = []  ## first and last point of the route, then of each side road


func _init(spacing_: float) -> void:
	spacing = spacing_


## The route first, then each side road. lines: file driving_lines.bin that goes with these points.
func add(points: PackedVector3Array, lines: String) -> void:
	_roads.append(Vector2i(axis.size(), axis.size() + points.size() - 1))
	axis.append_array(points)
	_d.append_array(FileAccess.get_file_as_bytes(lines).slice(4).to_float32_array())


## Replace a run of the main road, preserving point numbers. A ramp can
## carry every driving line or only the outbound lane of a divided road.
func refit(points: PackedVector3Array, first: int, offsets: PackedFloat32Array, only := -1) -> void:
	var lines := [CLOSED, OUTBOUND, INBOUND] if only < 0 else [only]
	for k in offsets.size():
		var i := first + k
		axis[i] = points[i]
		for line: int in lines:
			_d[i * 8 + line] = offsets[k]
		_d[i * 8 + 7] = maxf(_d[i * 8 + 7], absf(offsets[k]) + WIDE)
	for line: int in lines:
		for i in range(first - 1, first + offsets.size() + 1):
			var p := point_at(i, offset_at(line, i))
			var a := (p - point_at(i - 1, offset_at(line, i - 1))).slide(Vector3.UP)
			var b := (point_at(i + 1, offset_at(line, i + 1)) - p).slide(Vector3.UP)
			_d[i * 8 + 3 + line] = 2.0 * a.normalized().cross(b.normalized()).y / (a + b).length()


## First and last point of the road on which this place is.
func road_at(u: float) -> Vector2i:
	for road in _roads:
		if u < road.y + 1.0:
			return road
	return _roads[-1]


## The point of the axis at or before this place, never the last one of its road.
func _point(u: float) -> int:
	var road := road_at(u)
	return clampi(int(u), road.x, road.y - 1)


## The same place, not too close to the ends of the road.
func kept_inside(u: float, from: float) -> float:
	var road := road_at(from)
	return clampf(u, road.x + 1.0, road.y - 1.0)


func _read(u: float, column: int) -> float:
	var i := _point(u)
	return lerpf(_d[i * 8 + column], _d[i * 8 + 8 + column], clampf(u - i, 0.0, 1.0))


## Offset from the centre line of the line to follow.
func offset_at(line: int, u: float) -> float:
	return _read(u, line)


func half_width(u: float) -> float:
	return _read(u, 7)


## Curvature of a line (1/m), positive to the left when coming from Grenoble.
func curvature(line: int, u: float) -> float:
	return _read(u, 3 + line)


## Direction of the road, when coming from Grenoble.
func forward(u: float) -> Vector3:
	var road := road_at(u)
	var i := _point(u)
	var j := clampi(i + (1 if u - i > 0.5 else -1), road.x, road.y - 1)
	var a := axis[i + 1] - axis[i]
	return a.lerp(axis[j + 1] - axis[j], absf(u - i - 0.5)).normalized()


func right(u: float) -> Vector3:
	return forward(u).cross(Vector3.UP).normalized()


func point_at(u: float, n: float) -> Vector3:
	var i := _point(u)
	return axis[i].lerp(axis[i + 1], clampf(u - i, 0.0, 1.0)) + right(u) * n


## Place of a world position: (u, n). Searched around u, or along all the roads if it is far from it.
func locate(p: Vector3, u: float) -> Vector2:
	var i := _near(p, _point(u), 6, 1)
	var gap := Vector2(axis[i].x - p.x, axis[i].z - p.z).length()
	var road := road_at(i)
	if gap > LOST or gap > PAST_THE_END and _roads.size() > 1 and (i == road.x or i == road.y):
		i = _near(p, _near(p, axis.size() / 2, axis.size(), 8), 16, 1)  # further than one step: some hairpins are that tight
		road = road_at(i)
	var better := Vector2(i, 0.0)
	var min_gap := INF
	for k in range(maxi(i - 1, road.x), mini(i + 1, road.y)):
		var s := axis[k + 1] - axis[k]
		var t := clampf(Vector2(p.x - axis[k].x, p.z - axis[k].z).dot(Vector2(s.x, s.z)) / maxf(Vector2(s.x, s.z).length_squared(), 0.01), 0.0, 1.0)
		var e := p - axis[k] - s * t
		var d := Vector2(e.x, e.z).length()
		if d < min_gap:
			min_gap = d
			better = Vector2(k + t, e.dot(s.cross(Vector3.UP).normalized()))
	return better


func _near(p: Vector3, center: int, reach: int, stride: int) -> int:
	var better := INF
	var out := center
	for i in range(maxi(center - reach, 0), mini(center + reach + 1, axis.size()), stride):
		var d := axis[i].distance_squared_to(p)
		if d < better:
			better = d
			out = i
	return out


## The square of the speed at which a point of the road can be passed (m²/s²): with "sideways" of lateral acceleration in a
## bend, and without taking off over a bump.
func sustained(line: int, point: int, sideways: float) -> float:
	var bend := sideways / maxf(absf(_d[point * 8 + 3 + line]), 0.0004)
	var bump := _d[point * 8 + 6]
	return bend if bump >= -0.002 else minf(bend, 0.55 * RunningGear.GRAVITY / -bump)


## Speed that can be held at this place (m/s): slow enough to take every bend ahead with "sideways" of lateral
## acceleration, braking with "brake_demand" (m/s²) before it, and not to take off over a bump.
func pace(line: int, u: float, direction: float, v: float, sideways: float, brake_demand: float) -> float:
	var better := 1e9
	var reach := ceili((v * v / (2.0 * brake_demand) + v * 0.6 + 12.0) / spacing)
	var i := roundi(u)
	var road := road_at(u)
	for k in range(-1, reach):
		var q := i + k * int(direction)
		if q < road.x + 1 or q > road.y - 1:
			continue
		better = minf(better, sustained(line, q, sideways) + 2.0 * brake_demand * maxf((q - u) * direction * spacing - v * 0.12, 0.0))
	if road.x > 0 and direction < 0.0:  # a side road ends at the route
		better = minf(better, JUNCTION_PACE * JUNCTION_PACE + 2.0 * brake_demand * maxf((u - road.x) * spacing - v * 0.12, 0.0))
	return sqrt(better)
