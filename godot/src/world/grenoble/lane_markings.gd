class_name LaneMarkings
## Join the route to parallel carriageways, slip roads and the roundabout at Vizille.
## Each pair of consecutive sections shares the same outside vertices, even at a tile boundary.

const REPAINT_TO := 6168
const BORDER := 5.05
const SPLIT := 7776
const NOSE := 7932
# First widening, full width, start of the painted gore, tie-in with the ramp.
const SLIPS := [Vector4i(5262, 5322, 5364, 5388), Vector4i(6408, 6468, 6546, 6570), Vector4i(6834, 6894, 6930, 6954)]
const TIE_INS := [Vector3(6.78, 10.34, -0.21), Vector3(6.64, 10.17, -0.25), Vector3(7.38, 11.07, -0.14)]
# Start, end, left and right limits of each replacement. Keep the paint on
# parallel roads and on any other level of the same interchange.
const ACCESS := [
	Vector4i(3348, 3408, 2, 10), Vector4i(3870, 4248, -4, 8),
	Vector4i(4350, 4428, -3, 3), Vector4i(7446, 7590, 0, 12),
	Vector4i(8412, 8622, -4, 4), Vector4i(9066, 9180, -4, 4),
	Vector4i(10002, 10110, 2, 4), Vector4i(11040, 11154, -4, 4),
	Vector4i(11544, 12078, -4, 4), Vector4i(12504, 13014, -4, 4),
	Vector4i(13014, 13152, 2, 4), Vector4i(13200, 13392, 2, 4),
	Vector4i(13440, 13644, -4, 4), Vector4i(13812, 13986, -4, 4),
	Vector4i(14886, 15012, -4, 4), Vector4i(16902, 17004, -4, 4),
]
# Outer edge of the lane rising from the N87, every six metres from km 3.900.
const RONDEAU_EDGE := [-7.70, -6.45, -5.97, -5.72, -5.26, -4.50, -3.54, -2.52, -1.96]
const INSERT := Vector4i(7446, 7488, 7530, 7590)
var _line: SurfaceTool
var _shoulder: SurfaceTool
var _start: Vector3
var _end: Vector3
var _right: Vector3
var _next: Vector3
var _m: int
var _fall := Vector2.ZERO
var _apron := false
var _hinge := 5.37


func begin_section(axis: PackedVector3Array, i: int, corner: Vector3, m: int) -> void:
	_m = m
	_fall = Vector2.ZERO
	_apron = false
	_hinge = 5.37
	_start = axis[i] - corner
	_end = axis[i + 1] - corner
	_right = (axis[i + 1] - axis[i - 1]).cross(Vector3.UP).normalized()
	_next = (axis[i + 2] - axis[i]).cross(Vector3.UP).normalized()


func section(axis: PackedVector3Array, i: int, corner: Vector3, m: int) -> void:
	begin_section(axis, i, corner, m)
	if m < 2862:
		_city(m)
	elif m >= 17004:
		_vizille(m)
	elif m >= 15390 and m < 15918:
		_jarrie(m)
	else:
		for zone: Vector4i in ACCESS:
			if m >= zone.x and m < zone.y:
				_access(m, zone.x)
				break
	if m == Rondeau.Junction.STATION:
		Rondeau.Junction.paint(StreetBlocks.road_frame(axis, i, corner), _border)
	if m == 3900:
		# Match the last pair of vertices of the imported ramp lines.
		var road := StreetBlocks.road_frame(axis, i, corner)
		_border(road * PackedVector3Array([Vector3(-1.03, 0.08, -7.91), Vector3(0, 0.07, -7.70)]))
		_border(road * PackedVector3Array([Vector3(-1.78, 0.05, -4.45), Vector3(0, 0.02, -4.06)]))
	if m == 4008:
		_service_road(StreetBlocks.road_frame(axis, i, corner))
	if m == 4158:
		_service_exit(StreetBlocks.road_frame(axis, i, corner))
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
			_arrow(-3.49, 0)
		4062, 4122, 4302:
			_arrow(0, 0)
		4452, 4482, 4494:
			_arrow(-1.75, -1)
			_arrow(1.75, 0)
		7620, 7692, 7752:
			_arrow(3.35, 1)
			_arrow(0, 0)


## The same opening must be made in the imported paint as in the new
## markings. All boundaries are six metre samples shared by adjoining tiles.
func _access(m: int, start: int) -> void:
	match start:
		3348, 10002:
			var centre := 3378 if start == 3348 else 10056
			var distance := absi(m + 3 - centre)
			var open := distance > 6 and distance < 26
			_stripe(3.55, 3.55, 0.16, 1.5 if open else 0.0, 3.0 if open else 0.0)
			if centre == 3378 and distance < 24:
				_fall = Vector2(-0.02, -0.02)
				_stripe(8.67, 8.67, 0.14, 1.5 if open else 0.0, 3.0 if open else 0.0, 0.035)
		3870:
			_rocade(m)
		4350:
			_stripe(-1.96, -1.96)
			if m < 4404:
				_stripe(1.96, 1.96)
			else:
				_stripe(1.96, 1.96, 0.21, 1.5, 3.0)
			if m >= 4416:
				_stripe(5.12 - 0.26 * (m - 4416), 5.12 - 0.26 * (m - 4410))
		7446:
			_insertion(m)
		8412, 11544, 12504:
			_valley_junction(m)
		13440:
			_industrial_exit(m)
		13014, 13200:
			if m != 13248 and m != 13344:
				var access := m >= 13044 and m < 13062 or m >= 13104 and m < 13122 or m >= 13254 and m < 13266 or m >= 13338 and m < 13344
				_stripe(3.55, 3.55, 0.18, 1.5 if access else 0.0, 3.0 if access else 0.0)
		11040:
			if m < 11088 or m >= 11106:
				_stripe(-3.55, -3.55)
			else:
				_stripe(-3.55, -3.55, 0.21, 1.5, 3)
			_stripe(0, 0, 0.14)
			_stripe(3.55, 3.55)
		9066, 13812:
			# The roundabout and its branches are under this deck.
			_two_way(3.55, 3.55)
		14886, 16902:
			_side_road(m, start == 14886)


func _two_way(a: float, b: float) -> void:
	_stripe(-a, -b)
	_stripe(0, 0, 0.14)
	_stripe(a, b)


func _give_way(x: float, z: float, count: int) -> void:
	for j in count:
		_stroke(Vector2(x, z + j), Vector2(x, z + 0.50 + j), 0.42)


## The slip road reaches the upper road on its left. Carry the solid edges
## up to the nose and keep a dashed guide through the usable merging length.
func _rondeau_merge(m: int) -> void:
	var j := roundi((m - 3900) / 6.0)
	var left: float = RONDEAU_EDGE[j]
	var next_left: float = RONDEAU_EDGE[j + 1]
	if m == 3900:
		# Fill just the triangular gap between the two approach surfaces.
		_pave(-4.04, -2.85, -2.26, -2.26)
		_stripe(-4.06, -2.85, 0.16, 0, 0, 0.022)
		_stroke(Vector2(1.42, -3.66), Vector2(2.94, -2.12), 0.30)
		_stroke(Vector2(4.16, -3.13), Vector2(5.18, -2.12), 0.30)
		_border(PackedVector3Array([_point(Vector2(0, left)) + Vector3.UP * 0.07, _point(Vector2(6, next_left)) + Vector3.UP * 0.045]))
	else:
		_pave(left - 0.32, next_left - 0.32, -2.26, -2.26)
		_stripe(left, next_left, 0.16, 0, 0, 0.035 if m == 3906 else 0.015)
	_stripe(1.96, 1.96)
	if m < 3912:
		_stripe(-1.96, -1.96)
		if m == 3906:
			_stripe(-2.85, -1.96, 0.16, 0, 0, 0.015)
			_stroke(Vector2(1.17, -2.57), Vector2(1.67, -2.11), 0.25)
	elif m < 3936:
		_stripe(-1.96, -1.96, 0.23, 1.5, 3.0)
	if m == 3918:
		_arrow(-3.64, 1)
		_arrow(0, 0)


## At the Rondeau the feeder is a separate, lower strip of asphalt. Carry
## its outside edge around the bend and stop the lines at the pedestrian crossing.
func _rocade(m: int) -> void:
	if m == 4098:
		return
	if m >= 3900 and m < 3948:
		_rondeau_merge(m)
		return
	if m < 3996 or m >= 4206:
		_stripe(-1.96, -1.96)
		_stripe(1.96, 1.96)
		if m == 3972:
			_give_way(1.6, -1.75, 4)
		return
	if m < 4014:
		if m == 3996:
			_stripe(1.96, 2.26)
		if m == 4008:
			_stripe(-2.51, -2.72)
			_stripe(2.46, 2.69)
		return
	var a := smoothstep(4158, 4194, m)
	var b := smoothstep(4158, 4194, m + 6)
	if m < 4188:
		_stripe(-2.72 + a * 0.76, -2.72 + b * 0.76)
		if m >= 4032 and m < 4164:
			_stripe(-3.19, -3.19, 0.11)
	if m < 4026:
		_stripe(2.69 - (m - 4014) * 0.072, 2.69 - (m - 4008) * 0.072)
	elif m < 4170:
		_stripe(1.83, 1.83, 0.17, 3.0, 6.0)
	elif m < 4200:
		_stripe(1.83 + a * 0.13, 1.83 + b * 0.13)
	else:
		_stripe(1.96, 1.96, 0.16, 1.5, 3.0)
	if m >= 4026 and m < 4158:
		_hinge = 3.54
		_fall = Vector2(_feeder_slope(m), _feeder_slope(m + 6))
		var edge := 7.61 - 0.61 * smoothstep(4026, 4158, m)
		var next := 7.61 - 0.61 * smoothstep(4026, 4158, m + 6)
		_stripe(edge, next, 0.16, 0, 0, 0.032)
		if m == 4062 or m == 4140:
			_arrow(4.65, 1 if m == 4140 else 0)


## Away from the main axis the access road doubles back. Follow the
## surveyed kerbs in a fixed frame through its bend and the steep crossfall.
func _service_road(road: Transform3D) -> void:
	_border(road * PackedVector3Array([
		Vector3(-86, -0.85, 11.84), Vector3(-62, -0.68, 16.91), Vector3(-36, -0.44, 22.35),
		Vector3(-24, -0.37, 24.09), Vector3(-14, -0.34, 24.74), Vector3(-9.0, -0.36, 24.59),
		Vector3(-5.84, -0.32, 20.86), Vector3(-5.11, -0.25, 16.9), Vector3(-5.11, -0.16, 7.6),
		Vector3(-5.85, -0.02, 4.1), Vector3(-7.93, 0, 2.7),
	]))
	_border(road * PackedVector3Array([
		Vector3(-86, -0.85, 15.29), Vector3(-62, -0.68, 20.43), Vector3(-36, -0.44, 25.77),
		Vector3(-24, -0.37, 27.53), Vector3(-14, -0.34, 28.12), Vector3(-8.1, -0.36, 28.0),
	]))
	_border(road * PackedVector3Array([
		Vector3(-2.9, -0.42, 24.1), Vector3(-1.6, -0.35, 20.9), Vector3(-0.4, -0.28, 17.1),
		Vector3(-1.37, -0.24, 13), Vector3(-1.37, -0.14, 7.5), Vector3(-1.11, -0.02, 4.2),
		Vector3(0.03, 0.01, 2.47),
	]))
	# Street opening opposite, and the two edges of the slip from the right.
	_border(road * PackedVector3Array([
		Vector3(-8.6, 0.07, -25), Vector3(-9.19, 0.09, -17), Vector3(-8.0, 0.07, -8),
		Vector3(-7.2, 0, -4.59), Vector3(-10.22, -0.11, -2.39),
	]))
	_border(road * PackedVector3Array([
		Vector3(-3.58, 0.05, -25), Vector3(-3.54, 0.07, -17), Vector3(-2.79, 0.06, -9),
		Vector3(-1.44, 0.03, -5.46), Vector3(1.42, 0.01, -3.34), Vector3(4.5, 0, -2.66),
	]))
	_border(road * PackedVector3Array([
		Vector3(1.9, -0.40, 10.77), Vector3(5.43, -0.36, 7.8), Vector3(9.25, -0.21, 5.94),
		Vector3(13.13, -0.10, 4.85), Vector3(17.2, -0.08, 4.34),
	]))
	_border(road * PackedVector3Array([
		Vector3(7.36, -0.40, 11.09), Vector3(10.43, -0.36, 9.57), Vector3(13.76, -0.34, 8.61),
		Vector3(18.21, -0.30, 7.40),
	]))


func _service_exit(road: Transform3D) -> void:
	# Leave the driveway at 23-27 m open. Both lines run to the next fork.
	_border(road * PackedVector3Array([
		Vector3(0, -0.41, 7.0), Vector3(11, -0.42, 7.0), Vector3(22.7, -0.39, 7.0),
	]))
	_border(road * PackedVector3Array([
		Vector3(27.5, -0.39, 7), Vector3(36, -0.38, 6.94), Vector3(58, -0.34, 6.96),
		Vector3(64.8, -0.31, 7.81), Vector3(68.3, -0.30, 8.94), Vector3(71.3, -0.29, 10.61),
		Vector3(73.7, -0.29, 12.90), Vector3(75.64, -0.29, 15.82), Vector3(76.83, -0.29, 19.13),
		Vector3(77.39, -0.27, 22.8), Vector3(77.55, -0.26, 26.4), Vector3(77.17, -0.21, 30.1),
	]))
	_border(road * PackedVector3Array([
		Vector3(8, 0.02, 3.72), Vector3(15, 0.07, 3.63), Vector3(21, 0.08, 3.18),
		Vector3(23, 0.04, 3.17), Vector3(25, -0.04, 3.16), Vector3(27, -0.19, 3.14),
		Vector3(29, -0.30, 3.12), Vector3(33, -0.38, 3.11), Vector3(55, -0.35, 3.09),
		Vector3(61, -0.35, 3.39), Vector3(65, -0.33, 3.93), Vector3(69, -0.32, 5.11),
		Vector3(73.4, -0.32, 7.47), Vector3(76.6, -0.31, 10.77), Vector3(79, -0.31, 14),
		Vector3(80.52, -0.3, 18.3), Vector3(81.14, -0.29, 22.5), Vector3(81.84, -0.29, 27),
		Vector3(83.62, -0.29, 28.91), Vector3(91.4, -0.40, 30.72), Vector3(97.6, -0.64, 31.7),
	]))


func _feeder_slope(m: int) -> float:
	return -0.063 - 0.019 * sin((m - 4038) * 0.038) - 0.079 * smoothstep(4134, 4176, m)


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
	if m >= 17142 or m == 17040:
		return
	# Keep both edges of the direct lane parallel. The two sides of the
	# splitter follow the kerb independently between its two rounded noses.
	var outside := Vizille.edge(m)
	var next := Vizille.edge(m + 6)
	var a := outside - 3.55
	var b := next - 3.55
	_stripe(outside, next, 0.16, 0, 0, 0.021)
	if m < 17052 or m >= 17076:
		var broken := m < 17034 or m >= 17082
		_stripe(a, b, 0.16, 2.0 if broken else 0.0, 4.0 if broken else 0.0)
	elif m == 17052:
		_stripe(a, 3.83)
		_stripe(a, 4.83, 0.15, 0, 0, 0.022)
		_give_way(2.94, -3.09, 7)
	elif m == 17058:
		_stripe(3.83, 4.06)
		_stripe(4.83, 5.94, 0.16, 0, 0, 0.022)
	elif m == 17064:
		_stripe(4.06, 3.96)
		_stripe(5.94, 5.22, 0.16, 0, 0, 0.022)
	else:
		_stripe(3.96, b)
		_stripe(5.22, b, 0.16, 0, 0, 0.022)
	if m == 17076:
		# The bypass has its own priority sign, beyond the island.
		_give_way(0.75, 3.56, 3)
	if m < 17052 or m >= 17082:
		_stripe(-3.55, -3.55)
	if m in [17016, 17094, 17124]:
		_arrow(-1.72, 0)
		_arrow(1.72, 0)
	if m == 17028:
		_arrow(-1.68, -1)
		_arrow(2.0, 0)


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
		var a := _feeder_edges(m)
		var b := _feeder_edges(m + 6)
		_hinge = 2.35
		_fall = Vector2(a.z, b.z)
		_stripe(a.y, b.y)
		if m < 4686:
			_stripe(a.x, b.x)
			_stripe(1.96, 1.96)
		elif m < 4734:
			_stripe(1.96, 1.96, 0.20, 2.0, 4.0)
		if m == 4692:
			_arrow(3.83, -1)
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


func _feeder_edges(m: int) -> Vector3:
	var t := maxf(0, (4686.0 - m) / 36.0)
	var inner := 1.96 + 3.86 * t * t
	var width := 3.72 * (1.0 - smoothstep(4698, 4752, m))
	return Vector3(inner, inner + width, -0.039 * (1.0 - smoothstep(4650, 4716, m)))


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
	_widen(a, b)
	_stripe(1.68, 1.68, 0.13, 3.0, 13.0)
	_stripe(a.y, b.y, 0.18)
	if m >= run.z:
		_stripe(BORDER, BORDER, 0.19)
		_stripe(a.x, b.x, 0.19)
		if a.x > BORDER + 0.36:
			_diagonals(BORDER + 0.1, BORDER + 0.1, a.x - 0.1, b.x - 0.1)
	elif m >= run.x + 18:
		_stripe(BORDER, BORDER, 0.25, 3.0, 4.5)
	if m == run.z - 12 or m == run.z - 54 and m >= run.y:
		_arrow(3.35, 0)
		_arrow(6.7, 1)


## Pont-de-Claix on-ramp. The former right edge cut across a through
## lane at the end of the ramp. Merge from a lane of its own instead.
func _insertion(m: int) -> void:
	var a := _insertion_edges(m)
	var b := _insertion_edges(m + 6)
	_fall = Vector2(a.z, b.z)
	_widen(a, b)
	_stripe(1.68, 1.68, 0.13, 3.0, 13.0)
	_stripe(a.y, b.y, 0.18)
	if m < INSERT.y:
		_stripe(BORDER, BORDER, 0.19)
		_stripe(a.x, b.x, 0.19)
		if b.x > BORDER + 0.35:
			_diagonals(BORDER + 0.1, BORDER + 0.1, a.x - 0.1, b.x - 0.1)
	elif m < INSERT.w - 18:
		_stripe(BORDER, BORDER, 0.25, 3, 4.5)
	if m in [7494, 7530]:
		_arrow(6.79, -1)
		_arrow(3.35, 0)


func _insertion_edges(m: int) -> Vector3:
	var t := 1.0 - smoothstep(INSERT.x, INSERT.y, m)
	var inner := BORDER + 2.15 * t
	var outer := 10.77 - 2.30 * smoothstep(INSERT.x, 7512, m) - 3.42 * smoothstep(INSERT.z, INSERT.w, m)
	return Vector3(inner, outer, -0.025 * t)


func _widen(a: Vector3, b: Vector3) -> void:
	_pave(5.30, 5.30, a.y + 0.35, b.y + 0.35)
	_apron = true


func _pave(left: float, left_end: float, right: float, right_end: float) -> void:
	if not _shoulder:
		_shoulder = SurfaceTool.new()
		_shoulder.begin(Mesh.PRIMITIVE_TRIANGLES)
		_shoulder.set_material(Materials.named("roadway"))
		_shoulder.set_color(Color.BLACK)
	var corners := [Vector2(0, left), Vector2(6, left_end), Vector2(0, right), Vector2(6, right_end)]
	for k in [0, 1, 2, 2, 1, 3]:
		var p: Vector2 = corners[k]
		_shoulder.set_uv(Vector2(p.y, _m + p.x))
		_shoulder.add_vertex(_point(p) + Vector3.UP * 0.012)


func _slip_edges(m: int, run: Vector4i, end: Vector3) -> Vector3:
	var apart := clampf(inverse_lerp(run.z, run.w, m), 0.0, 1.0)
	var inner := lerpf(BORDER, end.x, apart * apart)
	var width := lerpf(3.35, end.y - end.x, apart) * smoothstep(run.x, run.y, m)
	return Vector3(inner, inner + width, end.z / (end.y - 5.37) * apart * apart)


## Sections of the N85 where the return lane moves on and off the main
## mesh. Columns are distance, far edge, separating line and near edge.
const DIVIDERS := [
	[Vector4(8496, -7.93, -1.96, 1.96), Vector4(8508, -6.31, -1.96, 1.96),
		Vector4(8520, -4.64, -1.27, 2.03), Vector4(8532, -3.04, -0.07, 2.34),
		Vector4(8544, -2.91, 0, 2.91), Vector4(8568, -3.55, 0, 3.55)],
	[Vector4(11598, -3.55, 0, 3.55), Vector4(11616, -3.26, 0, 3.26),
		Vector4(11628, -2.95, 0, 2.91), Vector4(11634, -4.2, -0.68, 2.62),
		Vector4(11640, -6.42, -1.96, 2.35), Vector4(11646, -8.34, -2.06, 2.06)],
	[Vector4(11970, -7, -2.05, 2.05), Vector4(11976, -6.14, -1.90, 2.11),
		Vector4(11988, -3.85, -0.53, 2.53), Vector4(12000, -3.10, 0, 3.10),
		Vector4(12018, -3.55, 0, 3.55)],
	[Vector4(12576, -3.55, 0, 3.55), Vector4(12600, -3.04, 0, 3.04),
		Vector4(12606, -2.88, 0, 2.71), Vector4(12612, -3.53, -0.47, 2.40),
		Vector4(12624, -6.02, -1.83, 2.04), Vector4(12630, -6.90, -1.96, 1.96)],
	[Vector4(12942, -9.1, -1.96, 1.96), Vector4(12954, -7.20, -1.86, 2.17),
		Vector4(12966, -4.6, -0.97, 2.78), Vector4(12972, -3.15, 0, 3.02),
		Vector4(12990, -3.55, 0, 3.55)],
]


func _valley_junction(m: int) -> void:
	for profile: Array in DIVIDERS:
		if m >= profile[0].x and m < profile[-1].x:
			for k in range(1, profile.size()):
				var a: Vector4 = profile[k - 1]
				var b: Vector4 = profile[k]
				if m < b.x:
					var v := a.lerp(b, inverse_lerp(a.x, b.x, m))
					var w := a.lerp(b, inverse_lerp(a.x, b.x, m + 6))
					_stripe(v.y, w.y)
					_stripe(v.z, w.z, 0.15)
					_stripe(v.w, w.w)
					return
	if m >= 8568 and m < 11598 or m >= 12018 and m < 12576 or m >= 12990:
		_two_way(3.55, 3.55)
		return
	if m >= 11730 and m < 11826:
		# The main route traverses the south side of the roundabout.
		# Leave the other exits and both entries onto the ring open.
		if m == 11730:
			_give_way(1.7, -1.75, 4)
		if m >= 11748 and m < 11808:
			_stripe(-_ring(m), -_ring(m + 6), 0.16)
		if m < 11760 or m >= 11766 and m < 11778 or m >= 11790 and m < 11820:
			_stripe(_ring(m), _ring(m + 6))
		if m == 11802:
			_arrow(0.45, 0)
		return
	var edge := 2.06 if m >= 11646 and m < 11970 else 1.96
	# Local traffic crosses the divided highway at the signal in Basse-Jarrie.
	if m < 12810 or m >= 12828:
		_stripe(-edge, -edge)
		var access := m >= 12828 and m < 12840 or m >= 12876 and m < 12894
		_stripe(edge, edge, 0.16, 1.5 if access else 0.0, 3.0 if access else 0.0)
	if m == 12792:
		_give_way(2.61, -1.75, 4)
	if m in [11694, 11862, 12696, 12768, 12888]:
		_arrow(0, 0)


func _ring(m: int) -> float:
	return 2.06 + 1.12 * smoothstep(11730, 11766, m) * (1.0 - smoothstep(11784, 11820, m))


## Champ-sur-Drac: both branches descend to the roundabout below the
## viaduct. Keep the centre line fixed and follow the two different tapers.
func _industrial_exit(m: int) -> void:
	_stripe(0, 0, 0.15)
	for side in [-1, 1]:
		var start := 13482 if side < 0 else 13488
		var end := 13524 if side < 0 else 13572
		var z: float = side * 3.55
		if m >= start and m < end:
			_stripe(z, z, 0.21, 3.0, 4.5)
		else:
			_stripe(z, z)
	if m >= 13482 and m < 13524:
		_stripe(-3.55 - 0.115 * (m - 13482), -3.55 - 0.115 * (m - 13476), 0.16, 0, 0, 0.11 * smoothstep(13500, 13524, m))
	if m >= 13488 and m < 13608:
		_hinge = 3.95
		_fall = Vector2(_slope(m), _slope(m + 6))
		_stripe(_branch(m), _branch(m + 6))
		if m >= 13572:
			_stripe(4.32 + (m - 13572) * 0.022, 4.32 + (m - 13566) * 0.022)
		if m == 13548:
			_arrow(5.58, 1)
			_arrow(1.74, 0)


func _branch(m: int) -> float:
	return 3.55 + 1.98 * smoothstep(13488, 13506, m) + 2.56 * smoothstep(13506, 13566, m) + 1.11 * smoothstep(13566, 13608, m)


func _slope(m: int) -> float:
	return -0.045 * smoothstep(13524, 13554, m) * (1.0 - 0.75 * smoothstep(13566, 13608, m))


func _side_road(m: int, both: bool) -> void:
	var a := 3.55 if both else 2.97 + 0.58 * smoothstep(16980, 17004, m)
	var b := 3.55 if both else 2.97 + 0.58 * smoothstep(16980, 17004, m + 6)
	var left := both and m >= 14940 and m < 14958
	var right := m >= 14946 and m < 14970 or m >= 16938 and m < 16950
	_stripe(-a, -b, 0.16, 1.5 if left else 0.0, 3.0 if left else 0.0)
	_stripe(0, 0, 0.14, 1.5 if left or right else 0.0, 3.0 if left or right else 0.0)
	_stripe(a, b, 0.16, 1.5 if right else 0.0, 3.0 if right else 0.0)


func _jarrie(m: int) -> void:
	# On the Romanche the road passes over a side street. Its edge and
	# the give-way of the following merge must not cross the through lanes.
	var a := _valley_edges(m)
	var b := _valley_edges(m + 6)
	# In the opposite direction the left-hand strip in this view is
	# another exit. Leave a broken line for the turn and close its taper.
	if m >= 15720 and m < 15810:
		_stripe(-a.x, -b.x, 0.21, 3.0, 4.5)
	elif m < 15810 or m >= 15834:
		_stripe(-a.x, -b.x)
	if m >= 15810 and m < 15834:
		var left := -5.52 + 1.99 * (m - 15810) / 24.0
		_stripe(left, left + 1.99 / 4.0)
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
	_hinge = 3.95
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
	_stripe(a + 3.38 if m < 7836 else 1.96, b + 3.38 if m + 6 < 7836 else 1.96)
	if m < 7884:
		_stripe(a, b, 0.27, 3.0, 5.0)
	var left := _fork_edge(m)
	var next := _fork_edge(m + 6)
	var far := _trunk_edge(m)
	var after := _trunk_edge(m + 6)
	_stripe(far, after)
	_stripe(far + 3.38, after + 3.38, 0.15, 3.0, 13.0)
	if m >= 7896:
		_stripe(far + 6.76, after + 6.76, 0.15, 3.0, 13.0)
	if m >= 7884:
		_stripe(-1.96, -1.96, 0.20)
		_stripe(left, next, 0.20)
		if m >= 7908:
			_diagonals(left + 0.14, next + 0.14, -2.11, -2.11)


func _fork_edge(m: float) -> float:
	var distance := maxf(0, m - 7884)
	return -1.96 - 0.011 * distance - 0.00090 * distance * distance


func _trunk_edge(m: int) -> float:
	if m < 7836:
		return -5.07 - 2.51 * smoothstep(7794, 7836, m)
	var distance := m - 7836
	return -7.58 - 0.017 * distance - 0.00058 * distance * distance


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
	point.y += lerpf(_fall.x, _fall.y, t) * maxf(0, p.y - _hinge)
	if _m >= 7836 and _m < NOSE and p.y < -2.35:
		point.y += maxf(0, -p.y - 2.35) * 0.045 * smoothstep(7836, 7896, _m + p.x)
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


func _border(points: PackedVector3Array, width := 0.16, dash := 0.0, repeat := 0.0) -> void:
	_begin()
	_line.set_color(Color(width, dash / 20.0, repeat / 20.0))
	var distance := 0.0
	for i in points.size() - 1:
		var length := points[i].distance_to(points[i + 1])
		for k: int in [0, 1, 3, 0, 3, 2]:
			var j := i + k % 2
			var along := points[mini(j + 1, points.size() - 1)] - points[maxi(0, j - 1)]
			var offset := (width * 0.5 + 0.055) * (1 if k > 1 else -1)
			_line.set_uv(Vector2(offset, distance + length * (k % 2)))
			_line.add_vertex(points[j] + along.cross(Vector3.UP).normalized() * offset)
		distance += length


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


func _arrow(centre: float, turn: int, reverse := false) -> void:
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
	if reverse:
		for j in path.size():
			path[j] = Vector2(6, 0) - path[j]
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
		if first <= 17160 and last >= 3348:
			for part: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
				_remove_overlap(part, corner, axis, step, nearby)
	finish_lines(tile)


func finish_lines(tile: Node3D) -> void:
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
	var arrays := TileShapes.arrays(mesh, 0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var station := roundi(Rondeau.Junction.STATION / step)
	var junction := nearby.has(station)
	var local := StreetBlocks.road_frame(axis, station, corner).inverse() if junction else Transform3D.IDENTITY
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var p := (vertices[a] + vertices[b] + vertices[c]) / 3.0
		if junction and Rondeau.Junction.replaces(local * p):
			continue
		if _overlaps(corner + p, axis, step, nearby):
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
		if i * step == 3900:
			var ramp := StreetBlocks.road_frame(axis, i).inverse() * p
			if ramp.x >= -2 and ramp.x < 25 and ramp.z > -8.6 and ramp.z < -2.35 and absf(ramp.y) < 0.45:
				return true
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
		if m >= 16990 and m < 17160:
			# Use the actual six-metre chord here. A 30 m chord cuts through the curved splitter.
			for j in range(maxi(i - 1, 0), i + 6):
				var road := axis[j + 1] - axis[j]
				var u := (p - axis[j]).dot(road) / road.length_squared()
				if u < 0 or u >= 1:
					continue
				var at := (j + u) * step
				var side := (p - axis[j]).dot(road.cross(Vector3.UP).normalized())
				if at >= 17004 and at < 17142 and side > -4.18 and side < Vizille.edge(at) + 0.43:
					return true
				if at >= 17025 and at < 17030 and side >= -7.5 and side <= -4.18:
					return true
				if at >= 17074 and at < 17082 and side >= 4.18 and side < 7.7:
					return true
		for zone: Vector4i in ACCESS:
			if m >= zone.x and m < zone.y and z > zone.z and z < zone.w:
				return true
		if m >= 4428 and m < 4548 and z >= -6.73 and z < 4.93:
			return true
		if m >= 4650 and m < 4752 and z > -2.43 and z < 10.2:
			return true
		if m >= 4824 and m < Motorway.BEGIN and z > _inner_edge(roundi(m)) - 0.85 and z < 5.6:
			return true
		if m >= Motorway.BEGIN - 4.0 and m <= REPAINT_TO and z < -2.48 and z > -5.73:
			return true
		for run: Vector4i in SLIPS:
			if m >= run.x and m < run.w and z > 0 and z < 11.6:
				return true
		for profile: Array in DIVIDERS:
			if m >= profile[0].x and m < profile[-1].x and z >= -9.7 and z < -3.9:
				return true
		if m >= 13482 and m < 13524 and z >= -8.75 and z < -3.9:
			return true
		if m >= 13488 and m < 13608 and z > 3.9 and z < 9.55:
			return true
		if m >= 15810 and m < 15834 and z > -5.9 and z <= -4.17:
			return true
		if m >= 15390 and m < 15918 and z > -4.17 and z < (10.4 if m >= 15510 else 4.5):
			return true
		if m >= SPLIT and m < NOSE and z > _trunk_edge(roundi(m)) - 0.80 and z < 5.54:
			return true
	return false
