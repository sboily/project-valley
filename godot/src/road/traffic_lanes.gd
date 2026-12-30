class_name TrafficLanes
extends RefCounted
## The two lanes that the traffic follows, outbound (0) and return (1), then the two of each side road (turn_offs.gd): a
## point every SPACING metres, the pace there and the traffic lights. Read from traffic.bin, which the workshop writes
## ("workshop geometry").

const FILE := "res://assets/traffic.bin"
const SPACING := 3.0  ## between two points (m)

var points: Array[PackedVector3Array] = []  ## in the world, see World.offset
var stop_lines: Array[PackedVector2Array] = []  ## of the lights: place along the lane (m), offset of the cycle
var _paces: Array[PackedFloat32Array] = []


func _init() -> void:
	read(FILE)


## Adds the two lanes of this file; returns the number of the first one.
func read(file: String) -> int:
	var first := points.size()
	var bytes := FileAccess.get_file_as_bytes(file)
	var at := 8
	for lane in range(first, first + 2):
		points.append(PackedVector3Array())
		_paces.append(PackedFloat32Array())
		stop_lines.append(PackedVector2Array())
		var count := bytes.decode_s32((lane - first) * 4)
		var values := bytes.slice(at, at + count * 16).to_float32_array()
		at += count * 16
		for i in count:
			points[lane].append(Vector3(values[i * 4], values[i * 4 + 1], values[i * 4 + 2]))
			_paces[lane].append(values[i * 4 + 3])
	var light_counts := [bytes.decode_s32(at), bytes.decode_s32(at + 4)]
	at += 8
	for lane in range(first, first + 2):
		for i in light_counts[lane - first]:
			stop_lines[lane].append(Vector2(bytes.decode_float(at), bytes.decode_float(at + 4)))
			at += 8
	return first


## More points before a lane, driven at this pace (m/s).
func extend_start(lane: int, line: PackedVector3Array, pace: float) -> void:
	points[lane] = line + points[lane]
	_paces[lane] = _steady(pace, line.size()) + _paces[lane]
	for k in stop_lines[lane].size():
		stop_lines[lane][k].x += line.size() * SPACING


## The same after it; the cars brake before (m/s²).
func extend_end(lane: int, line: PackedVector3Array, pace: float, braking: float) -> void:
	points[lane].append_array(line)
	var paces := _paces[lane] + _steady(pace, line.size())
	for i in range(paces.size() - 2, -1, -1):
		paces[i] = minf(paces[i], sqrt(paces[i + 1] * paces[i + 1] + 2.0 * braking * SPACING))
	_paces[lane] = paces


static func _steady(pace: float, count: int) -> PackedFloat32Array:
	var all := PackedFloat32Array()
	all.resize(count)
	all.fill(pace)
	return all


## Direction of a lane from this point to the next.
func heading(lane: int, i: int) -> Vector3:
	i = clampi(i, 0, points[lane].size() - 2)
	return (points[lane][i + 1] - points[lane][i]).normalized()


func heading_at(lane: int, s: float) -> Vector3:
	return heading(lane, int(s / SPACING))


## Place at s metres along a lane, in the world.
func position_at(lane: int, s: float) -> Vector3:
	var x := clampf(s / SPACING, 0.0, points[lane].size() - 1.001)
	var i := int(x)
	return points[lane][i].lerp(points[lane][i + 1], x - i)


## Speed at which the road is usually driven there (m/s).
func pace_at(lane: int, s: float) -> float:
	var x := s / SPACING
	var i := clampi(int(x), 0, _paces[lane].size() - 2)
	return lerpf(_paces[lane][i], _paces[lane][i + 1], clampf(x - i, 0.0, 1.0))


## Index of the point nearest to p, at most "reach" points away from the one with index "center".
func nearest(lane: int, center: int, p: Vector3, reach: int) -> int:
	var lane_points := points[lane]
	var shortest := INF
	var found := center
	for i in range(maxi(center - reach, 0), mini(center + reach + 1, lane_points.size())):
		var distance := lane_points[i].distance_squared_to(p)
		if distance < shortest:
			shortest = distance
			found = i
	return found


## The same from the point found last time. search: after a jump, or far from the route, look along the whole lane; not
## at every step, it takes a while.
func follow(lane: int, previous: int, p: Vector3, search: bool) -> int:
	var lane_points := points[lane]
	var start := previous
	if search and lane_points[start].distance_to(p) > 90.0:
		var shortest := INF
		for i in range(0, lane_points.size(), 12):
			var distance := lane_points[i].distance_squared_to(p)
			if distance < shortest:
				shortest = distance
				start = i
	return nearest(lane, start, p, 14)
