extends LaneMarkings
## Follow the road samples rather than the centre of a tile. The same six-metre
## section can erase old paint in two tiles, but only its owner draws the replacement.
const JOINS := [
	Vector2i(17940, 18036), Vector2i(18138, 18252), Vector2i(19764, 19842), Vector2i(20886, 20952),
	Vector2i(22914, 23094), Vector2i(24048, 24174), Vector2i(27462, 27612), Vector2i(28986, 29130),
	Vector2i(36984, 37164), Vector2i(38436, 38544), Vector2i(48480, 48582), Vector2i(49896, 49992),
]
## Where the dividing line joins the left shoulder on entering a single lane,
## or leaves it as a new lane starts. Keyed by the beginning of the approach.
const NARROWS := {19764: Vector2i(19764, 19794), 22914: Vector2i(22914, 22950),
	48480: Vector2i(48522, 48558), 49896: Vector2i(49944, 49980)}
const WIDENS := {20886: Vector2i(20916, 20952), 22914: Vector2i(23064, 23094)}
## An abandoned yield across the main road, or the opposite entry drawn a second
## time on the exit side of an island. Keep the actual entry, beyond the island.
const YIELDS := [18165, 19814, 19820, 22973, 27521, 30219, 37035, 48498, 49912, 50064, 108261, 110124, 114339]
const GAPS := [27063, 54360, 63234, 65310, 66876, 67494, 67689, 70554, 77904, 80277]
const CLIMBS := [Vector2i(87438, 87846), Vector2i(88854, 89226)]
var _samples := {}  ## index by 16 m square, in tile coordinates
var _widths: PackedFloat32Array


static func plan(world: World) -> Dictionary:
	var tiles := {}
	var runs := JOINS + CLIMBS
	for tunnel: Array in world.route.tunnels:
		if tunnel[0] > 21.0:
			var start := floori(tunnel[0] * 1000 / 6) - 1
			var end := ceili(tunnel[1] * 1000 / 6) + 1
			runs.append(Vector2i(start, end) * 6)
	for m: int in GAPS:
		runs.append(Vector2i(m, m + 9))
	for m: int in YIELDS:
		runs.append(Vector2i(m - 4, m + 4))
	for run: Vector2i in runs:
		for i in range(floori(run.x / 6.0), ceili(run.y / 6.0)):
			if i + 2 > world.stretches[0].last:
				continue
			var middle := (world.points[i] + world.points[i + 1]) * 0.5
			for cell: Vector2i in TileDresser.cells_near(middle, 12):
				var name: String = world.scenery.names.get(cell, "")
				if name.is_empty():
					continue
				var entry: Dictionary = tiles.get_or_add(name, {
					"corner": Vector3(cell.x * Scenery.TILE, 0, -cell.y * Scenery.TILE), "sections": {},
				})
				# Small cleanups may fall inside a longer replacement.
				entry.sections.get_or_add(i, run)
	return tiles


func draw(tile: Node3D, plan_for_tile: Dictionary, axis: PackedVector3Array, widths: PackedFloat32Array) -> void:
	var corner: Vector3 = plan_for_tile.corner
	_widths = widths
	for i: int in plan_for_tile.sections:
		var run: Vector2i = plan_for_tile.sections[i]
		begin_section(axis, i, corner, i * 6)
		var middle := (_start + _end) * 0.5
		var cell := Vector2(middle.x, middle.z) / 16.0
		for x in range(floori(cell.x - 0.65), floori(cell.x + 0.65) + 1):
			for z in range(floori(cell.y - 0.65), floori(cell.y + 0.65) + 1):
				_samples.get_or_add(Vector2i(x, z), []).append([i, run, middle])
		if middle.x < 0 or middle.x >= Scenery.TILE or middle.z > 0 or middle.z <= -Scenery.TILE:
			continue
		if run in JOINS:
			_join(_m, i, run.x)
		elif run in CLIMBS:
			_climb(_m, i, run)
		elif run.x in GAPS:
			var a := maxf(0, run.x - _m)
			var b := minf(6, run.y - _m)
			_stroke(Vector2(a, 0), Vector2(b, 0), 0.12)
		elif _m == 108258:
			# The side lane at La Salle joins obliquely. Set the blocks back
			# behind the left edge of the road, clear of the pedestrian crossing.
			for x: float in [0.0, 0.9, 1.8, 2.7]:
				_stroke(Vector2(x, -4.55), Vector2(x + 0.45, -4.55), 0.45, 0, 0, 0.015)
		elif run.y - run.x > 9:
			# Continuous guidance to the portals and throughout the bore.
			_two_way(_edge(i), _edge(i + 1))
	for piece: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
		_erase(piece, axis, corner)
	finish_lines(tile)


func _edge(i: int) -> float:
	return _widths[i] * 0.5 - 0.4


func _join(m: int, i: int, start: int) -> void:
	var a := _edge(i)
	var b := _edge(i + 1)
	var left := _divider(m, start, a)
	var next := _divider(m + 6, start, b)
	var opening := (m >= 18144 and m < 18174 or m >= 20904 and m < 20934
		or m >= 24078 and m < 24114 or m >= 49914 and m < 49944)
	var divided := m >= 22944 and m < 24150 or m >= 27492 and m < 29094 or m >= 37008 and m < 38514
	if left > -a + 0.08 or next > -b + 0.08:
		if divided and absf(left) < 0.1 and absf(next) < 0.1:
			_stripe(left, next, 0.12, 3.0, 13.0)
		else:
			_stripe(left, next, 0.14)
	if m < 20904 or m >= 20934:
		_stripe(-a, -b, 0.16, 1.5 if opening else 0.0, 3.0 if opening else 0.0)
	_stripe(a, b, 0.16, 1.5 if opening else 0.0, 3.0 if opening else 0.0)


func _divider(m: int, start: int, edge: float) -> float:
	var single := 0.0
	if NARROWS.has(start):
		var change: Vector2i = NARROWS[start]
		single = smoothstep(change.x, change.y, m)
	if WIDENS.has(start):
		var change: Vector2i = WIDENS[start]
		if not NARROWS.has(start) or m >= change.x:
			single = 1.0 - smoothstep(change.x, change.y, m)
	return -edge * single


func _climb(m: int, i: int, run: Vector2i) -> void:
	var way := 1 if run == CLIMBS[0] else -1
	var a := _edge(i)
	var b := _edge(i + 1)
	_stripe(-a, -b, 0.16, 3, 6.5)
	_stripe(a, b, 0.16, 3, 6.5)
	# The extra lane opens out of the centre line. The climbing traffic stays
	# on the right, with two successive arrows clearing the overtaking lane.
	var first := smoothstep(0, 78, mini(m - run.x, run.y - m))
	var last := smoothstep(0, 78, mini(m + 6 - run.x, run.y - m - 6))
	_stripe(-way * first * 1.75, -way * last * 1.75, 0.14)
	if minf(first, last) > 0.05:
		_stripe(way * first * 1.75, way * last * 1.75, 0.12, 3, 13)
	var remaining := run.y - m if way > 0 else m + 6 - run.x
	if remaining in [96, 150]:
		_arrow(0.0, 1, way < 0)


func _erase(part: MeshInstance3D, axis: PackedVector3Array, corner: Vector3) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_name(0) != "paint":
		return
	var arrays := TileShapes.arrays(mesh, 0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for j in range(0, indices.size(), 3):
		var a := indices[j]
		var b := indices[j + 1]
		var c := indices[j + 2]
		var p := (vertices[a] + vertices[b] + vertices[c]) / 3.0
		var key := Vector2i(floori(p.x / 16), floori(p.z / 16))
		if _samples.has(key) and _replace(p, colors[a], _samples[key], axis, corner):
			continue
		kept.append(a)
		kept.append(b)
		kept.append(c)
	if kept.size() < indices.size():
		arrays[Mesh.ARRAY_INDEX] = kept
		RoadCrossings.replace_surface(part, arrays)


func _replace(p: Vector3, color: Color, nearby: Array, axis: PackedVector3Array, corner: Vector3) -> bool:
	var yield_line := absf(color.r - 0.5) < 0.01 and absf(color.b - 0.05) < 0.005
	if not yield_line and (color.r < 0.11 or color.r > 0.17):
		return false
	var nearest := 100.0
	var station := 0.0
	var offset := 0.0
	var run := Vector2i.ZERO
	for sample: Array in nearby:
		var distance := p.distance_squared_to(sample[2])
		if distance >= nearest:
			continue
		var i: int = sample[0]
		var chord := axis[i + 1] - axis[i]
		var d := (p + corner) - axis[i]
		var f := d.dot(chord) / chord.length_squared()
		if absf(d.y - chord.y * f) > 0.6:
			continue
		nearest = distance
		station = (i + f) * 6
		offset = d.dot(chord.cross(Vector3.UP).normalized())
		run = sample[1]
	if yield_line:
		for m: int in YIELDS:
			if absf(station - m) < 2.4 and absf(offset) < 6.2:
				return true
		return false
	if run.y - run.x <= 9 or station < run.x or station >= run.y:
		return false
	var width := 5.85 if run in CLIMBS else 4.05
	return absf(offset) < width
