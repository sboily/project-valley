class_name RoadPath
extends RefCounted
## The road as seen by an autopilot: where to pass, and how much it bends. File driving_lines.bin, written by
## the workshop ("workshop driving-lines").
##
## A place on the road is a pair: u, along the route, in points of the centre line (one every 6 m, with decimals); n,
## the offset from the centre line in metres, positive to the right when coming from Grenoble. The direction of travel
## is 1 towards Briançon and -1 towards Grenoble.

enum {CLOSED, OUTBOUND, INBOUND}  ## line that takes the whole road, or that stays in the right-hand lane of each direction
const WIDE := 1.2  ## room to keep between the middle of a car and the edge of the road (m)

var axis: PackedVector3Array  ## in world position
var spacing := 6.0
var _d := PackedFloat32Array()  ## eight floats per point: three offsets, three curvatures, vertical curvature, half width


func _init(points: PackedVector3Array, spacing_: float) -> void:
	axis = points
	spacing = spacing_
	_d = FileAccess.get_file_as_bytes("res://assets/driving_lines.bin").slice(4).to_float32_array()


func end() -> float:
	return axis.size() - 2.0


func _read(u: float, column: int) -> float:
	var i := clampi(int(u), 0, axis.size() - 2)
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
	var i := clampi(int(u), 0, axis.size() - 2)
	var j := clampi(i + (1 if u - i > 0.5 else -1), 0, axis.size() - 2)
	var a := axis[i + 1] - axis[i]
	return a.lerp(axis[j + 1] - axis[j], absf(u - i - 0.5)).normalized()


func right(u: float) -> Vector3:
	return forward(u).cross(Vector3.UP).normalized()


func point_at(u: float, n: float) -> Vector3:
	var i := clampi(int(u), 0, axis.size() - 2)
	return axis[i].lerp(axis[i + 1], clampf(u - i, 0.0, 1.0)) + right(u) * n


## Place of a world position: (u, n). Searched around u, or along the whole route if it is far from it.
func locate(p: Vector3, u: float) -> Vector2:
	var i := _near(p, clampi(int(u), 0, axis.size() - 2), 6, 1)
	if Vector2(axis[i].x - p.x, axis[i].z - p.z).length() > 45.0:
		i = _near(p, _near(p, axis.size() / 2, axis.size(), 8), 8, 1)
	var better := Vector2(i, 0.0)
	var min_gap := INF
	for k in range(maxi(i - 1, 0), mini(i + 1, axis.size() - 1)):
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


## Speed that can be held at this place (m/s): slow enough to take every bend ahead with "sideways" of lateral
## acceleration, braking with "brake_demand" (m/s²) before it, and not to take off over a bump.
func pace(line: int, u: float, direction: float, v: float, sideways: float, brake_demand: float) -> float:
	var better := 1e9
	var reach := ceili((v * v / (2.0 * brake_demand) + v * 0.6 + 12.0) / spacing)
	var i := roundi(u)
	for k in range(-1, reach):
		var q := i + k * int(direction)
		if q < 1 or q > axis.size() - 2:
			continue
		var c := absf(_d[q * 8 + 3 + line])
		var sustained_pace := sideways / maxf(c, 0.0004)
		var bump := _d[q * 8 + 6]
		if bump < -0.002:
			sustained_pace = minf(sustained_pace, 0.55 * RunningGear.GRAVITY / -bump)
		better = minf(better, sustained_pace + 2.0 * brake_demand * maxf((q - u) * direction * spacing - v * 0.12, 0.0))
	return sqrt(better)
