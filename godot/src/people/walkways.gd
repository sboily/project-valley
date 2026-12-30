class_name Walkways
extends RefCounted
## Where people walk in the towns and villages: ways that meet at nodes. File written by the workshop: see
## tools/workshop/walkways/build.py.

enum {ALONG_PAVEMENT, ACROSS_STREET, ZEBRA}
enum {QUIET, ORDINARY, LIVELY, OLD_TOWN}  ## how many people there usually are
const FILE := "res://assets/walkways.bin"
const CELL := 64.0  ## m


class Way:
	var number: int
	var start: int  ## node
	var end: int
	var kind: int
	var liveliness: int
	var length: float  ## m
	var points: PackedVector3Array  ## evenly spaced, in the world
	var room := PackedFloat32Array()  ## on each side of the line (m)
	var road := PackedFloat32Array()  ## 1: the road is on the left, -1: on the right, 0: everywhere or nowhere

	func place(s: float) -> Vector3:
		var x := clampf(s / length, 0.0, 0.99999) * (points.size() - 1)
		return points[int(x)].lerp(points[int(x) + 1], x - int(x))

	## Direction there, from the start to the end; level.
	func forward(s: float) -> Vector3:
		var i := int(clampf(s / length, 0.0, 0.99999) * (points.size() - 1))
		var step := points[i + 1] - points[i]
		step.y = 0.0
		return step.normalized()

	func room_at(s: float) -> float:
		return room[roundi(clampf(s / length, 0.0, 1.0) * (points.size() - 1))]

	func road_at(s: float) -> float:
		return road[roundi(clampf(s / length, 0.0, 1.0) * (points.size() - 1))]


var ways: Array[Way] = []
var _at_node: Array[PackedInt32Array] = []
var _grid := {}  ## 64 m cell -> numbers of the ways that go through it


## Nothing in a scenery older than the passers-by.
func read() -> void:
	if not FileAccess.file_exists(FILE):
		return
	var bytes := FileAccess.get_file_as_bytes(FILE)
	var count := bytes.decode_s32(4)
	for node in bytes.decode_s32(0):
		_at_node.append(PackedInt32Array())
	var numbers := bytes.slice(12, 12 + count * 20).to_int32_array()
	var values := bytes.slice(12 + count * 20).to_float32_array()
	var first := 0
	for n in count:
		var way := Way.new()
		way.number = n
		way.start = numbers[n * 5]
		way.end = numbers[n * 5 + 1]
		way.kind = numbers[n * 5 + 3] % 8
		way.liveliness = numbers[n * 5 + 3] / 8
		way.length = maxf(numbers[n * 5 + 4] / 100.0, 0.1)
		for k in range(first, first + numbers[n * 5 + 2]):
			way.points.append(Vector3(values[k * 5], values[k * 5 + 1], values[k * 5 + 2]))
			way.room.append(values[k * 5 + 3])
			way.road.append(values[k * 5 + 4])
		first += numbers[n * 5 + 2]
		ways.append(way)
		_at_node[way.start].append(n)
		if way.end != way.start:
			_at_node[way.end].append(n)
		_put_on_grid(way)


## The café and school pavements added to the first block of the installed scenery.
func cours_lafontaine(axis: PackedVector3Array) -> void:
	for offset: float in [4.72, -12.56]:
		var way := Way.new()
		way.number = ways.size()
		way.start = _at_node.size()
		way.end = way.start + 1
		way.kind = ALONG_PAVEMENT
		way.liveliness = LIVELY
		for i in range(10, 20):
			var right := (axis[i + 1] - axis[i - 1]).cross(Vector3.UP).normalized()
			way.points.append(axis[i] + right * offset + Vector3.UP * 0.11)
			way.room.append(0.53 if offset > 0 else 0.87)
			way.road.append(signf(offset))
		way.length = way.points[0].distance_to(way.points[-1])
		ways.append(way)
		for j in 2:
			_at_node.append(PackedInt32Array([way.number]))
		_put_on_grid(way)


func _put_on_grid(way: Way) -> void:
	var last := Vector2i.MAX
	for p in way.points:
		var cell := _cell(p)
		if cell != last:
			last = cell
			if not _grid.has(cell):
				_grid[cell] = PackedInt32Array()
			if _grid[cell].is_empty() or _grid[cell][-1] != way.number:
				_grid[cell].append(way.number)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## The ways that come less than about so many metres from a place, once each.
func around(p: Vector3, reach: float) -> Array[Way]:
	var found: Array[Way] = []
	var seen := {}
	var centre := _cell(p)
	var n := ceili(reach / CELL)
	for i in range(-n, n + 1):
		for k in range(-n, n + 1):
			for number: int in _grid.get(centre + Vector2i(i, k), PackedInt32Array()):
				if not seen.has(number):
					seen[number] = true
					found.append(ways[number])
	return found


## The ways that leave a node, the one that led there last: it is a dead end if there is no other.
func leaving(node: int, by: Way) -> Array[Way]:
	var found: Array[Way] = []
	for number in _at_node[node]:
		if number != by.number:
			found.append(ways[number])
	return found
