class_name RoadNetwork
## Every drivable road around the route, for the map and for getting back on the road.
##
## road_network.bin (written by the "geometry" step of the workshop): number of roads, number of points, then for each road its count, type
## and half width, then the points (east, altitude, south) and finally one name per line. Road 0 is the main route; a side
## road (branches.gd) comes in a file of its own, which starts with it and holds the streets that the route does not have.
## Type: IGN importance from 0 (route) to 6, + 8 one-way, + 16 roundabout, + 32 private.

const SLOT := 128.0
const ONE_WAY := 8
const PRIVATE := 32

var starts := PackedInt32Array()  ## first point of each road, then the total number of points
var types := PackedInt32Array()
var half_widths := PackedFloat32Array()
var points := PackedVector3Array()
var names := PackedStringArray()
var in_use := Mutex.new()  ## held by a background task that reads all this, and while a side road is added
var _roads := PackedInt32Array()  ## road of each point
var _grid := {}  ## 128 m cell -> numbers of the segments that start there


## Adds the roads of this file to those already known.
func read(file_path: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return
	var road_count := file.get_32()
	var point_count := file.get_32()
	var lengths := file.get_buffer(road_count * 4).to_int32_array()
	in_use.lock()
	var before := types.size()
	var first := points.size()
	types.append_array(file.get_buffer(road_count * 4).to_int32_array())
	half_widths.append_array(file.get_buffer(road_count * 4).to_float32_array())
	points.append_array(file.get_buffer(point_count * 12).to_vector3_array())
	names.append_array(file.get_buffer(file.get_length() - file.get_position()).get_string_from_utf8().split("\n"))
	_roads.resize(points.size())
	starts.resize(before)  # without the total number of points, which ends the list
	for number in range(before, before + road_count):
		starts.append(first)
		var after := first + lengths[number - before]
		for i in range(first, after):
			_roads[i] = number
		for i in range(first, after - 1):
			var c := _slot(points[i])
			if not _grid.has(c):
				_grid[c] = PackedInt32Array()
			_grid[c].append(i)
		first = after
	starts.append(first)
	in_use.unlock()


## Adds a road of the game itself, which no map knows: its points, its name and its importance. Its number.
func add_road(line: PackedVector3Array, title: String, kind: int, half_width: float) -> int:
	in_use.lock()
	var number := types.size()
	types.append(kind)
	half_widths.append(half_width)
	names.append(title)
	for i in range(points.size(), points.size() + line.size() - 1):
		_grid.get_or_add(_slot(line[i - points.size()]), PackedInt32Array()).append(i)
	points.append_array(line)
	for k in line.size():
		_roads.append(number)
	starts.append(points.size())
	in_use.unlock()
	return number


func _slot(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / SLOT), floori(p.z / SLOT))


## Segments (number of their first point) of the cells less than radius away from a point (east, south), once each.
func around(p: Vector2, radius: float) -> Array[int]:
	var seen := {}
	var n := ceili(radius / SLOT)
	var c := Vector2i((p / SLOT).floor())
	for i in range(-n, n + 1):
		for k in range(-n, n + 1):
			for s: int in _grid.get(c + Vector2i(i, k), PackedInt32Array()):
				seen[s] = true
	var l: Array[int] = []
	l.assign(seen.keys())
	return l


## From 0 (the route, or a side road) to 6 (a path).
func importance(number: int) -> int:
	return types[number] & 7


## The route, or a side road: one of World.stretches.
func on_route(number: int) -> bool:
	return importance(number) == 0


func one_way(number: int) -> bool:
	return types[number] & ONE_WAY != 0


func is_private(number: int) -> bool:
	return types[number] & PRIVATE != 0


## Road that a point belongs to.
func road(point: int) -> int:
	return _roads[point]


## Road nearest to a world position, or {}: road, position, heading, half_width, distance.
## by_height: takes altitude into account (bridge or road below). toward: wanted direction of travel.
func nearest(p: Vector3, radius: float, by_height := false, toward := Vector3.ZERO) -> Dictionary:
	var closest := INF
	var out := {}
	var around_it := Vector3(radius + 20.0, 0.0, radius + 20.0)
	var from := _slot(p - around_it)
	var to := _slot(p + around_it)
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			for s: int in _grid.get(Vector2i(i, j), PackedInt32Array()):
				if is_private(_roads[s]):
					continue
				var a := points[s]
				var b := points[s + 1]
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
				var q := a.lerp(b, t)
				var d := Vector2(p.x - q.x, p.z - q.z).length()
				if by_height:
					d += absf(p.y - q.y) * 2.0
				if d < closest and d < radius:
					closest = d
					out = {road = _roads[s], position = q, heading = (b - a).normalized(), half_width = half_widths[_roads[s]], distance = d}
	if not out.is_empty() and toward.dot(out.heading) < 0.0 and not one_way(out.road):
		out.heading = -out.heading
	return out
