class_name LaneMarkings
## Join the route to parallel carriageways, slip roads and the roundabout at Vizille.
## Each pair of consecutive sections shares the same outside vertices, even at a tile boundary.

const REPAINT_TO := 6168
const BORDER := 5.05
const SPLIT := 7776
const NOSE := 7932
# First widening, full width, start of the painted gore, tie-in with the ramp.
const SLIPS := [Vector4i(5292, 5346, 5364, 5388), Vector4i(6408, 6468, 6546, 6570), Vector4i(6840, 6900, 6930, 6954)]
const TIE_INS := [Vector3(6.78, 10.34, -0.21), Vector3(6.64, 10.17, -0.25), Vector3(7.38, 11.07, -0.14)]
var _line: SurfaceTool
var _shoulder: SurfaceTool
var _start: Vector3
var _end: Vector3
var _right: Vector3
var _next: Vector3
var _m: int
var _fall := Vector2.ZERO
var _apron := false


func section(axis: PackedVector3Array, i: int, corner: Vector3, m: int) -> void:
	_m = m
	_fall = Vector2.ZERO
	_apron = false
	_start = axis[i] - corner
	_end = axis[i + 1] - corner
	_right = (axis[i + 1] - axis[i - 1]).cross(Vector3.UP).normalized()
	_next = (axis[i + 2] - axis[i]).cross(Vector3.UP).normalized()
	if m < 2862:
		_city(m)
	elif at_jarrie(m):
		_jarrie(m)
	elif m >= 16980:
		_vizille(m)
	if m >= 3828 and m < 3840:
		# Pick up the turning lane beyond the zebra crossing.
		var a := smoothstep(3822, 3840, m)
		var b := smoothstep(3822, 3840, m + 6)
		_stripe(1.76 - a * 3.72, 1.76 - b * 3.72, 0.14, 1.5, 3.0)
	if m == 4002:
		for j in 4:
			_stroke(Vector2(0.97 + j, -3.12), Vector2(1.47 + j, -3.12), 0.39)
	if m >= 4014 and m < 4164 and (m < 4098 or m >= 4104):
		_stripe(-3.13, -3.13)
		_stripe(1.86, 1.86, 0.13, 3.0, 9.0)
		_stripe(5.43, 5.43, 0.13, 3.0, 9.0)
	if m >= 4428 and m < 4548:
		_bridge(m)
	if m == 4506:
		var bridge := StreetBlocks.road_frame(axis, i, corner)
		# The road to Seyssins goes straight on. Follow its surveyed kerbs
		# independently of the turning guide, up to the original pack's paint.
		_border(bridge * PackedVector3Array([
			Vector3(0, 0, 3.49), Vector3(6, -0.05, 3.39), Vector3(12, -0.10, 2.98),
			Vector3(15.5, -0.14, 2.47), Vector3(18.9, -0.18, 1.58),
			Vector3(21.3, -0.22, 0.39), Vector3(24.34, -0.275, -2.05),
		]))
		_border(bridge * PackedVector3Array([
			Vector3(0.5, -0.02, -8.74), Vector3(4.5, -0.07, -8.35), Vector3(8.4, -0.12, -8.1),
			Vector3(11.9, -0.17, -7.5), Vector3(13.45, -0.20, -7.04), Vector3(14.98, -0.24, -7.33),
		]))
	if m >= 4650 and m < Motorway.BEGIN:
		_merge(m)
	if m >= Motorway.BEGIN and m < REPAINT_TO:
		_stripe(-BORDER, -BORDER)
	for j in SLIPS.size():
		var run: Vector4i = SLIPS[j]
		if m >= run.x and m < run.w:
			_slip(m, run, TIE_INS[j])
	if m >= SPLIT and m < NOSE:
		_exit(m)
	if m >= RoadCrossings.UNDER - 30 and m < RoadCrossings.UNDER + 30:
		for side in [-1, 1]:
			_stripe(side * 1.96, side * 1.96)
	match m:
		3720:
			_arrow(1.83, 1)
			_arrow(-1.83, 0)
		3792, 3816:
			_arrow(3.49, 1)
			_arrow(0, 0)
		4062, 4122:
			_arrow(0, 0)
		4452, 4482, 4494:
			_arrow(-1.75, -1)
			_arrow(1.75, 0)
		7530, 7692, 7752:
			_arrow(3.35, 1)
			_arrow(0, 0)


func _city(m: int) -> void:
	if PedestrianCrossings.near(m + 3, 5):
		return
	if m >= 150 and m < 480:
		# Berriat is two distinct meshes. Paint on the route side of the seam.
		if m >= 450 or m < 162:
			_stripe(-1.86, -1.86, 0.13)
		else:
			_stripe(-1.86, -1.86, 0.13, 3.0, 9.0)
		if m in [210, 342, 450]:
			_arrow(0.03, 0)
	# Straight ahead in the one-way carriageway, clear of the service roads.
	if m in [576, 810, 936, 1134, 1302, 1500, 1632, 1788, 2010, 2190, 2406, 2526, 2748, 2820]:
		_arrow(0, 0)


func _vizille(m: int) -> void:
	if m < 17004:
		return
	# Split the two approaches before the crossing. The right branch bypasses the yield line.
	if m < 17040 or m >= 17046 and m < 17058:
		var a := smoothstep(17022, 17064, m)
		var b := smoothstep(17022, 17064, m + 6)
		_stripe(3.86 * a, 3.86 * b, 0.15, 2.0 if m < 17034 else 0.0, 4.0 if m < 17034 else 0.0)
		if m >= 17028:
			_stripe(-3.55, -3.55)
	if m < 17028:
		_stripe(3.53, 3.53)
	if m >= 17028 and m < 17040 or m >= 17046 and m < 17094:
		var i := (m - 17028) / 6
		_stripe(Vizille.OUTSIDE[i], Vizille.OUTSIDE[i + 1], 0.16, 0.0, 0.0, 0.026)
	if m == 17028 or m == 17094:
		_arrow(-1.72, 0)
		_arrow(1.72, 0)
	if m == 17052:
		# The priority line goes only as far as the splitter. Keep the bypass open.
		for k in 6:
			_stroke(Vector2(2.94, k - 2.80), Vector2(2.94, k - 2.30), 0.48)
	if m == 17058:
		_stripe(3.64, 3.95)
	if m == 17070:
		_stripe(3.95, 2.82)
	if m >= 17076 and m < 17094:
		var a := 1.0 - smoothstep(17076, 17094, m)
		var b := 1.0 - smoothstep(17076, 17094, m + 6)
		_stripe(2.82 * a, 2.82 * b, 0.16, 1.5, 3.0)
	if m >= 17082 and m < 17094:
		_stripe(-3.55, -3.55)


func _bridge(m: int) -> void:
	if m < 4506:
		# The two approach lanes fan out into a left turn and a through lane.
		var a := smoothstep(4428.0, 4446.0, m)
		var b := smoothstep(4428.0, 4446.0, m + 6)
		_stripe(1.96 + 1.53 * a, 1.96 + 1.53 * b)
		_stripe(-1.96 - 1.53 * a, -1.96 - 1.53 * b)
		if m >= 4440:
			_stripe(0, 0, 0.14, 3.0, 4.5)
		if m >= 4446 and m < 4494:
			var left := -6.22 + (m - 4446) * 0.021
			_stripe(left, left + 0.126)
			_hatch(left + 0.21, -3.63)
		if m == 4500:
			for j in 9:
				_stroke(Vector2(5.1, j * 0.80 - 3.44), Vector2(5.1, j * 0.80 - 3.05), 0.25)
	else:
		# Guide the left lane across the junction. The through lane stays open.
		var a := smoothstep(4506, 4524, m)
		var b := smoothstep(4506, 4524, m + 6)
		if m < 4530:
			_stripe(1.96 * a, 1.96 * b, 0.15, 1.5, 3.0)
		else:
			_stripe(1.96, 1.96)
		if m >= 4530:
			_stripe(-1.96, -1.96)
		if m == 4530 or m == 4536:
			var outer := 4.86 if m == 4530 else 4.0
			var next := 4.0 if m == 4530 else 1.96
			if m == 4530:
				_stroke(Vector2(0, 1.96), Vector2(0, outer), 0.16)
			_stripe(outer, next)
			_diagonals(2.07, 2.07, outer - 0.10, next - 0.10)


func _merge(m: int) -> void:
	# Two ramps join under the curved flyover, then the combined lane joins the A480.
	if m < 4752:
		_stripe(-1.96, -1.96)
		var a := smoothstep(4692.0, 4752.0, m)
		var b := smoothstep(4692.0, 4752.0, m + 6)
		if m >= 4662:
			_stripe(5.70 - a * 3.74, 5.70 - b * 3.74)
		if m < 4710:
			_stripe(1.95, 1.95, 0.20, 2.0, 4.0)
	if m >= 4824:
		var a := _join_offset(m)
		var b := _join_offset(m + 6)
		var half := 1.96 - 0.275 * smoothstep(4950, 5004, m)
		var after := 1.96 - 0.275 * smoothstep(4950, 5004, m + 6)
		_stripe(a - half, b - after, 0.23, 3.0, 5.0)
		var left := _inner_edge(m)
		var next := _inner_edge(m + 6)
		_stripe((a - half + left) * 0.5, (b - after + next) * 0.5, 0.15, 3.0, 13.0)
		_stripe(a + half, b + after)
		_stripe(left, next)


func _inner_edge(m: int) -> float:
	return -12.02 + 2.12 * smoothstep(4824, 4896, m) + 4.85 * smoothstep(4932, 4998, m)


func _join_offset(m: int) -> float:
	return 3.365 * smoothstep(4950.0, 5004.0, m)


## Comboire and the two following branches. The separate street mesh used to
## start in the middle of a traffic lane. Give the diverging lane its own asphalt
## and keep the three through lanes in the same place across the split.
func _slip(m: int, run: Vector4i, end: Vector3) -> void:
	var a := _slip_edges(m, run, end)
	var b := _slip_edges(m + 6, run, end)
	_fall = Vector2(a.z, b.z)
	if not _shoulder:
		_shoulder = SurfaceTool.new()
		_shoulder.begin(Mesh.PRIMITIVE_TRIANGLES)
		_shoulder.set_material(Materials.named("roadway"))
		_shoulder.set_color(Color.BLACK)
	var corners := [Vector2(0, 5.30), Vector2(6, 5.30), Vector2(0, a.y + 0.35), Vector2(6, b.y + 0.35)]
	for k in [0, 1, 2, 2, 1, 3]:
		var p: Vector2 = corners[k]
		_shoulder.set_uv(Vector2(p.y, m + p.x))
		_shoulder.add_vertex(_point(p) + Vector3.UP * 0.012)
	_apron = true
	_stripe(1.68, 1.68, 0.13, 3.0, 13.0)
	_stripe(a.y, b.y, 0.18)
	if m >= run.z:
		_stripe(BORDER, BORDER, 0.19)
		_stripe(a.x, b.x, 0.19)
		if a.x > BORDER + 0.36:
			_diagonals(BORDER + 0.1, BORDER + 0.1, a.x - 0.1, b.x - 0.1)
	elif m >= run.x + 12:
		_stripe(BORDER, BORDER, 0.25, 3.0, 4.5)
	if m == run.z - 12 or m == run.z - 54 and m > run.y:
		_arrow(3.35, 0)
		_arrow(6.7, 1)


func _slip_edges(m: int, run: Vector4i, end: Vector3) -> Vector3:
	var apart := clampf(inverse_lerp(run.z, run.w, m), 0.0, 1.0)
	var inner := lerpf(BORDER, end.x, apart * apart)
	var width := lerpf(3.35, end.y - end.x, apart) * smoothstep(run.x, run.y, m)
	return Vector3(inner, inner + width, end.z / (end.y - 5.37) * apart * apart)


static func at_jarrie(m: float) -> bool:
	return m >= 12564 and m < 12636 or m >= 12942 and m < 13002 or m >= 15390 and m < 15918


func _jarrie(m: int) -> void:
	if m < 13002:
		# Two carriageways separate around the junction and meet again beyond it.
		var a := 1.0 - smoothstep(12570, 12630, m) + smoothstep(12942, 13002, m)
		var b := 1.0 - smoothstep(12570, 12630, m + 6) + smoothstep(12942, 13002, m + 6)
		_stripe(1.96 + 1.57 * a, 1.96 + 1.57 * b)
		_stripe(-1.96 - 1.57 * a, -1.96 - 1.57 * b)
		if m < 12594 or m >= 12972:
			_stripe(0, 0, 0.13)
		return
	# On the Romanche the road passes over a side street. Its edge and
	# the give-way of the following merge must not cross the through lanes.
	var a := _valley_edges(m)
	var b := _valley_edges(m + 6)
	_stripe(-a.x, -b.x)
	if a.y > 0 or b.y > 0:
		_stripe(-a.y, -b.y)
		_stripe(a.y, b.y)
		if a.y > 0.29 and b.y > 0.29:
			_diagonals(-a.y, -b.y, a.y, b.y)
	else:
		_stripe(0, 0, 0.14)
	if m < 15510 or m >= 15888:
		_stripe(a.x, b.x)
		return
	# The joining road slopes towards the water. Follow that crossfall as
	# the two paved surfaces become level, then taper down to one lane.
	_fall = Vector2(_bank_slope(m), _bank_slope(m + 6))
	_stripe(a.z, b.z, 0.17)
	if m < 15690:
		_stripe(a.x, b.x)
		var left := _splitter(m)
		var right := _splitter(m + 6)
		_stripe(left, right)
		if left > 4.0 and right > 4.0:
			_diagonals(a.x + 0.10, b.x + 0.10, left - 0.10, right - 0.10)
	elif m < 15798:
		_stripe(a.x, b.x, 0.23, 3.0, 4.5)
	else:
		_stripe(a.x, b.x)
		if m < 15876:
			_diagonals(a.x + 0.1, b.x + 0.1, a.z - 0.1, b.z - 0.1)
	if m == 15816:
		# The signal controls the through lane, clear of the median and shoulder.
		for j in 3:
			_stroke(Vector2(2.4, 0.65 + j), Vector2(2.4, 1.15 + j), 0.16)
	if m == 15696 or m == 15750:
		_arrow(5.18, -1)
		_arrow(1.85, 0)


func _splitter(m: int) -> float:
	return 3.53 + 2.46 * smoothstep(15510, 15552, m) * (1.0 - smoothstep(15624, 15690, m))


func _bank_slope(m: int) -> float:
	return -(0.046 + 0.014 * (1.0 - smoothstep(15510, 15570, m))) * (1.0 - smoothstep(15624, 15750, m))


## Offset of each edge, half width of the painted median, edge of the merging lane.
func _valley_edges(m: int) -> Vector3:
	var edge := 3.53 - 0.56 * smoothstep(15870, 15918, m)
	var median := 0.45 * smoothstep(15498, 15564, m) * (1.0 - smoothstep(15804, 15876, m))
	var outer := 9.52 - 2.96 * smoothstep(15612, 15780, m) - 3.03 * pow(smoothstep(15804, 15888, m), 2)
	return Vector3(edge, median, outer)


func _diagonals(left: float, left_end: float, right: float, right_end: float) -> void:
	for x: float in [0.35, 3.35]:
		var start := lerpf(left, left_end, x / 6.0)
		var end := lerpf(right, right_end, (x + 1.85) / 6.0)
		_stroke(Vector2(x, start), Vector2(x + 1.85, end), 0.26)


func _exit(m: int) -> void:
	# The route follows the right-hand branch. The two through lanes continue on a different bearing.
	var a := _fork_offset(m)
	var b := _fork_offset(m + 6)
	if m < 7836:
		_stripe(a - 6.76, b - 6.76)
		_stripe(a - 3.38, b - 3.38, 0.15, 3.0, 13.0)
		_stripe(a + 3.38, b + 3.38)
	if m < 7884:
		_stripe(a, b, 0.27, 3.0, 5.0)
	else:
		var left := -1.96 - 0.011 * (m - 7884) - 0.00090 * pow(m - 7884, 2)
		var next := -1.96 - 0.011 * (m - 7878) - 0.00090 * pow(m - 7878, 2)
		_stripe(-1.96, -1.96, 0.20)
		_stripe(left, next, 0.20)
		if m >= 7902:
			_hatch(left + 0.13, -2.13)


func _fork_offset(m: int) -> float:
	return 1.69 - 2.94 * smoothstep(7788.0, 7836.0, m) - 0.71 * smoothstep(7836.0, 7884.0, m)


func _hatch(left: float, right: float) -> void:
	for x: float in [1.1, 4.1]:
		var mid := 0.5 * (left + right)
		_stroke(Vector2(x, mid), Vector2(x + 1.47, left), 0.38)
		_stroke(Vector2(x, mid), Vector2(x + 1.47, right), 0.38)


## Coordinates within the six metre section. Interpolating both edges follows the grade and the turn.
func _point(p: Vector2) -> Vector3:
	var t := p.x / 6.0
	var a := _start + _right * p.y
	var b := _end + _next * p.y
	var point := a.lerp(b, t)
	if _m >= 4506 and _m < 4548:
		# Follow the tangents of the ramp rather than drawing a chord across it.
		var handle := a.distance_to(b) / 3.0
		var arc := a.bezier_interpolate(a + Vector3.UP.cross(_right) * handle, b - Vector3.UP.cross(_next) * handle, b, t)
		point.x = arc.x
		point.z = arc.z
		# The crown and the inner apron are slightly higher than the ramp axis.
		var m := _m + p.x
		point.y += 0.041 * smoothstep(4518, 4527, m) * (1.0 - smoothstep(4536, 4548, m))
	point.y += lerpf(_fall.x, _fall.y, t) * maxf(0, p.y - (3.95 if _m >= 15000 else 5.37))
	if _apron:
		point.y += 0.021 * smoothstep(5.05, 5.35, p.y)
	return point


func _begin() -> void:
	if not _line:
		_line = SurfaceTool.new()
		_line.begin(Mesh.PRIMITIVE_TRIANGLES)
		_line.set_material(Materials.named("paint"))
		_line.set_normal(Vector3.UP)


func _stripe(a: float, b: float, width := 0.16, dash := 0.0, repeat := 0.0, lift := 0.0) -> void:
	_stroke(Vector2(0, a), Vector2(6, b), width, dash, repeat, lift)


func _border(points: PackedVector3Array) -> void:
	_begin()
	_line.set_color(Color(0.16, 0, 0))
	for i in points.size() - 1:
		for k: int in [0, 1, 3, 0, 3, 2]:
			var j := i + k % 2
			var along := points[mini(j + 1, points.size() - 1)] - points[maxi(0, j - 1)]
			var offset := 0.135 if k > 1 else -0.135
			_line.set_uv(Vector2(offset, j))
			_line.add_vertex(points[j] + along.cross(Vector3.UP).normalized() * offset)


func _stroke(a: Vector2, b: Vector2, width: float, dash := 0.0, repeat := 0.0, lift := 0.0) -> void:
	_begin()
	_line.set_color(Color(width, dash / 20.0, repeat / 20.0))
	var normal := (b - a).normalized().rotated(PI * 0.5) if absf(b.x - a.x) < 3.0 else Vector2.DOWN
	var pieces := 4 if _m >= 4506 and _m < 4548 else 1
	for j in pieces:
		for k in [0, 1, 3, 0, 3, 2]:
			var p := a.lerp(b, float(j + k % 2) / pieces)
			var offset := (width * 0.5 + 0.055) * (1 if k > 1 else -1)
			_line.set_uv(Vector2(offset, _m + p.x))
			_line.add_vertex(_point(p + normal * offset) + Vector3.UP * lift)


func _arrow(centre: float, turn: int) -> void:
	_begin()
	_line.set_color(Color(1.0, 0.0, 0.0))
	_line.set_uv(Vector2.ZERO)
	var path := PackedVector2Array([
		Vector2(0.35, -0.13), Vector2(3.5, -0.13), Vector2(3.15, -0.64), Vector2(5.7, 0),
		Vector2(3.15, 0.64), Vector2(3.5, 0.13), Vector2(0.35, 0.13)])
	if turn != 0:
		path = PackedVector2Array([
			Vector2(0.35, -0.59), Vector2(3.16, -0.59), Vector2(4.08, -0.30), Vector2(4.63, 0.16),
			Vector2(5.51, 0.04), Vector2(4.4, 1.06), Vector2(3.22, 0.04), Vector2(4.07, 0.17),
			Vector2(3.01, -0.31), Vector2(0.35, -0.31)])
		for j in path.size():
			path[j].y *= turn
	for k in Geometry2D.triangulate_polygon(path):
		_line.add_vertex(_point(path[k] + Vector2(0, centre)))


func finish(tile: Node3D, corner: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> void:
	if _shoulder:
		_shoulder.generate_normals()
		var road := MeshInstance3D.new()
		road.name = "SlipRoad"
		road.mesh = _shoulder.commit()
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(road)
		road.create_trimesh_collision()
	if not nearby.is_empty():
		var first := nearby[0] * step
		var last := (nearby[-1] + 5) * step
		if first <= NOSE and last >= 3996 or first <= 15918 and last >= 12564 or first <= 17094 and last >= 17004:
			for part: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
				_remove_overlap(part, corner, axis, step, nearby)
	if _line:
		var marking := MeshInstance3D.new()
		marking.name = "LaneMarkings"
		marking.mesh = _line.commit()
		marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marking.visibility_range_end = 1100.0
		tile.add_child(marking)


## Work on the instance only. Other meshes in the scenery pack, including side streets, stay intact.
func _remove_overlap(part: MeshInstance3D, corner: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_name(0) != "paint":
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var p := corner + (vertices[a] + vertices[b] + vertices[c]) / 3.0
		if _overlaps(p, axis, step, nearby):
			continue
		kept.append(a)
		kept.append(b)
		kept.append(c)
	if kept.size() == indices.size():
		return
	arrays[Mesh.ARRAY_INDEX] = kept
	RoadCrossings.replace_surface(part, arrays)


func _overlaps(p: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> bool:
	for i in nearby:
		if p.distance_squared_to(axis[i]) > 1200.0:
			continue
		if i * step == 4500:
			# The old hairpin doubles back. A projection along its chord misses
			# paint on the outside of the bend and can hit the motorway below.
			var q := StreetBlocks.road_frame(axis, i + 1).inverse() * p
			if q.x >= 0 and q.x < 25.8 and q.z < 4 and q.z > -17.5 and absf(q.y) < 0.9:
				return true
		var direction := axis[i + 5] - axis[i]
		var f := (p - axis[i]).dot(direction) / direction.length_squared()
		if f < 0.0 or f > 1.0:
			continue
		var m := (i + 5.0 * f) * step
		var z := (p - axis[i]).dot(direction.cross(Vector3.UP).normalized())
		if absf(p.y - axis[i].lerp(axis[i + 5], f).y) > 1.10:
			continue
		if m >= 16990 and m < 17110:
			# Use the actual six-metre chord here. A 30 m chord cuts through the curved splitter.
			for j in range(maxi(i - 1, 0), i + 6):
				var road := axis[j + 1] - axis[j]
				var u := (p - axis[j]).dot(road) / road.length_squared()
				if u < 0 or u >= 1:
					continue
				var at := (j + u) * step
				var side := (p - axis[j]).dot(road.cross(Vector3.UP).normalized())
				if at >= 17004 and at < 17094 and side > -4.18 and side < 4.18:
					return true
				if at >= 17025 and at < 17030 and side >= -7.5 and side <= -4.18:
					return true
				if at >= 17074 and at < 17082 and side >= 4.18 and side < 7.7:
					return true
		if m >= 4000 and m < 4009 and z > 1.65 and z < 2.45:
			return true
		if m >= 4428 and m < 4548 and z >= -6.73 and z < 4.93:
			return true
		if m >= 4650 and m < 4752 and z > -2.43 and z < 7.75:
			return true
		if m >= 4824 and m < Motorway.BEGIN and z > _inner_edge(roundi(m)) - 0.85 and z < 5.6:
			return true
		if m >= Motorway.BEGIN - 4.0 and m <= REPAINT_TO and z < -2.48 and z > -5.73:
			return true
		for run: Vector4i in SLIPS:
			if m >= run.x and m < run.w and z > 0 and z < 11.6:
				return true
		if at_jarrie(m):
			if m < 13002 and z > -3.76 and z < 3.90:
				return true
			if m >= 15390 and z > -4.17 and z < (10.4 if m >= 15510 else 4.5):
				return true
		if m >= SPLIT and m < 7836 and z > -7.87 and z < 5.54:
			return true
		if m >= 7836 and m < NOSE and z > -3.75 and z < 1.77:
			return true
	return false
