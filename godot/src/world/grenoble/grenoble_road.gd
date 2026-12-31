class_name GrenobleRoad
extends RefCounted
## Distances along the route in metres. In each cross section x points along the road and z to the right.
## Gaps in the rows of trees, kerbs and bollards leave the side streets and crossings open.

const IRON := StreetBlocks.IRON
const IVORY := StreetBlocks.IVORY
const KERB := Color("b9b3a5")
const FLAGSTONE := Color("a99f91")
const SEATS := [Color("93563c"), Color("aa7149")]
const BOULEVARD := [[546, 702], [738, 846], [924, 1068], [1122, 1242], [1314, 1330], [1482, 1674], [1704, 2016], [2082, 2556], [2700, 2820]]
# Islands between the lanes and the parallel service roads. Source distances are from the installed street meshes.
const RIGHT_BANK := [[1710, 1950], [1974, 2010], [2394, 2460], [2514, 2556], [2742, 2838]]
# Centres of the traffic light refuges, offset from each section midpoint to keep the crossings clear.
const SIGNALS := {
	888: Vector2(-0.3, 3.20), 954: Vector2(0.5, 7.54), 2022: Vector2(2.8, 3.20),
	3972: Vector2(2.8, 3.12), 12792: Vector2(2.8, 3.19), 20160: Vector2(2.9, -3.25),
}
## Distance, lateral offset and height at the opposite kerb of Cours Berriat. Its two lanes
## diverge by almost two metres. The far pavement meets the last band of each crossing.
const BERRIAT := [
	Vector3(156, -5.24, 0.03), Vector3(180, -5.92, 0.06), Vector3(210, -6.47, 0.07),
	Vector3(240, -7.04, 0.18), Vector3(264, -7.06, 0.19), Vector3(294, -7.05, 0.09),
	Vector3(306, -7.12, 0.08), Vector3(336, -7.41, 0.12), Vector3(348, -7.39, 0.12),
	Vector3(372, -7.22, 0.0), Vector3(402, -7.06, 0.07), Vector3(474, -6.68, 0.05),
]
var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


func draw(tile: Node3D, axis: PackedVector3Array, widths: PackedFloat32Array, step: float, corner: Vector3, nearby: PackedInt32Array) -> void:
	var motorway := Motorway.new()
	var lines := LaneMarkings.new()
	var rondeau := Rondeau.new(_b)
	var gantries := DirectionSigns.new(_b)
	for start in nearby:
		for i in range(maxi(start, 1), start + 5):
			var mid := (axis[i] + axis[i + 1]) / 2 - corner
			if mid.x < 0 or mid.x >= Scenery.TILE or mid.z > 0 or mid.z <= -Scenery.TILE:
				continue
			var forward := (axis[i + 1] - axis[i]).normalized()
			var right := forward.cross(Vector3.UP).normalized()
			_b.frame = Transform3D(Basis(forward, right.cross(forward), right), mid)
			var m := roundi(i * step)
			_section(m, (widths[i] + widths[i + 1]) * 0.5)
			if m == Rondeau.Junction.STATION:
				_chardonnet(tile, StreetBlocks.road_frame(axis, i, corner))
			if m == Rondeau.Cutting.STATION:
				rondeau.underpass(StreetBlocks.road_frame(axis, i, corner))
			if m == 4008:
				var crossing := StreetBlocks.road_frame(axis, i, corner)
				RoadCrossings.service_road(tile, crossing)
				rondeau.cutting(crossing)
			if m == 4506:
				var road := _b.frame
				var bridge := StreetBlocks.road_frame(axis, i, corner)
				RoadCrossings.sisteron(tile, bridge)
				# The sign and chevrons face the bridge, independently of the turn.
				_b.frame = bridge.translated_local(Vector3(20, -0.22, 0))
				_board("A 480", "SISTERON", 6.05, -1)
				rondeau.chevrons(bridge)
				_b.frame = road
			if m == Vizille.STATION:
				Vizille.new().draw(_b, StreetBlocks.road_frame(axis, i, corner))
			if m >= 2916 and m < 8916:
				rondeau.section(m, axis[i].distance_to(axis[i + 1]))
				gantries.draw(m)
			if m >= Motorway.MERGE[0].x and m < Motorway.FORK[-1].x:
				motorway.section(_b, m, axis, i, corner)
			elif m >= RoadCrossings.UNDER - 30 and m < RoadCrossings.UNDER + 30:
				for side in [-1, 1]:
					_wing(m, side)
			if m < 2862 or m >= 3348 and m < 17160:
				lines.section(axis, i, corner, m)
	Jarrie.clear_signal(tile, StreetBlocks.road_frame(axis, roundi(Jarrie.MERGE / step), corner))
	lines.finish(tile, corner, axis, step, nearby)
	RoadCrossings.new().repair(tile, corner, axis, step)


## The dual carriageway crosses at an angle. Each retaining wall ends at its own abutment.
func _wing(m: int, side: int) -> void:
	var along := m + 3 - (RoadCrossings.UNDER + side * 6)
	var distance := absi(along)
	if distance > 21:
		return
	var slope := -signf(along) * 0.35 if distance > 12 else 0.0
	var h := 4.53 - maxf(0, distance - 12) * absf(slope)
	var stone := Color("958f81").darkened(absf(sin(m)) * 0.09)
	_b.solid(Vector3(0, h * 0.5, side * 3.13), Vector3(6.11, h, 0.91), slope)
	var level := _b.frame
	_b.frame.basis.x += level.basis.y * slope
	_b.box(0, h * 0.5 - 0.60, side * 3.13, 6.13, h + 1.20, 0.91, stone, "stone")
	_b.box(0, h, side * 3.10, 6.11, 0.13, 1.03, KERB, "coping")
	_b.frame = level
	for x: float in [-1.5, 1.5]:
		var height := h + slope * x
		_b.box(x, height * 0.5, side * 2.67, 0.03, height, 0.025, Color("4a4741"))
	_b.box(0, 0.17, side * 2.61, 6.10, 0.49, 0.30, Color("716e66"), "stone")
	_b.box(0, 0.55, side * 2.65, 0.25, 0.22, 0.075, IRON)
	_b.box(0, 0.58, side * 2.60, 0.15, 0.09, 0.05, IVORY)


func _section(m: int, edge: float) -> void:
	if m >= 60 and m < 120:
		_lafontaine(m)
	elif m >= 156 and m < 474:
		_berriat(m)
	elif m > 525 and m < 2844:
		_boulevard(m)
	if m >= 1560 and m < 3800 and m % 36 == 0:
		_drain(edge - 0.19)
	if SIGNALS.has(m):
		_refuge(SIGNALS[m])
	if m >= 2916 and m < 20000:
		_valley(m, edge)
	if m >= 19980 and m < 20940:
		_peage(m, edge)
	match m:
		3672:
			_board("A 480", "SISTERON", edge + 2.58, 1)
		3936:
			_board("A 480", "SISTERON", 4.67, 0)
		7998:
			_board("N 85", "BRIANÇON", 5.75, 0)
		7296:
			_board("N 85", "VIZILLE", edge + 2.75, 0)
		16800:
			_board("N 85", "VIZILLE", edge + 2.65, 0)
		18840:
			_board("D 1091", "BRIANÇON", edge + 2.6, 0)


func _lafontaine(m: int) -> void:
	# Two carriageways at different angles, with a narrow strip between them.
	_paving(2.42, 8.44)
	_paving(-14.35, -10.0)
	if m == 114:
		_paving(-10.0, -6.94, false)
	else:
		_b.box(0, -0.05, -8.80, 6.02, 0.135, 2.4, Color("545455"), "slab")
		_b.box(2.94, 0.022, -8.91, 0.1, 0.015, 2.0, IVORY)
	if m in [66, 72, 90, 102, 108]:
		_parked(m)
	_b.box(0, 0.018, -2.52, 6.01, 0.07, 0.21, KERB, "stone")
	if m < 108:
		_b.box(0, 0.01, -2.90, 6.02, 0.04, 0.55, Color("716b60"), "slab")
	if m not in [96, 102, 114]:
		for x: float in [-1.5, 1.5]:
			_bollard(x, 2.85)
	if m in [60, 84, 108]:
		_tree(-10.85, 11.6, m)
	if m in [60, 108]:
		_tree(3.55, 8.6, m)
	if m in [66, 78, 90]:
		_planter(3.62)
	if m in [60, 84, 108]:
		_drain(2.11)
	if m in [66, 90]:
		_bench(-11.0, -1.0)
	if m in [72, 84]:
		_terrace()
	if m == 96:
		_directions()


func _parked(m: int) -> void:
	var model := (m / 6) % 4
	var spec: Dictionary = TrafficModels.LIST[model]
	var colour: Color = spec.paint[(m / 3) % spec.paint.size()]
	var t := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0, 0.034, -8.82))
	_b.place("car%d" % model, t, colour)
	_b.solid(Vector3(0, spec.height * 0.5, -8.82), Vector3(spec.length * 0.95, spec.height, spec.half_width * 1.85))


func _far_pavement(m: int) -> void:
	if m in [180, 186, 294, 300]:
		return
	for i in range(1, BERRIAT.size()):
		var end: Vector3 = BERRIAT[i]
		if m >= end.x:
			continue
		var start: Vector3 = BERRIAT[i - 1]
		var slope := (end - start) / (end.x - start.x)
		var kerb := start + slope * (m + 3 - start.x)
		var road := _b.frame
		_b.frame = road.translated_local(Vector3.UP * kerb.z)
		_b.frame.basis.x += road.basis.z * slope.y + road.basis.y * slope.z
		_paving(-9.85, kerb.y, false)
		_b.frame = road.translated_local(Vector3.UP * kerb.z)
		if m in [216, 228, 240, 252, 330, 360, 378, 390, 420, 444]:
			_tree(-8.39, 9.4, m)
		_b.frame = road
		return


func _berriat(m: int) -> void:
	_far_pavement(m)
	if m in [186, 192, 270, 276, 300, 306, 342, 348, 402, 408, 450]:
		return
	_paving(3.95, 6.60, false)
	if m % 12 == 0 and not PedestrianCrossings.near(m + 0.8, 2.0):
		_bollard(-2.2, 2.93)
	if m % 36 == 0 and not PedestrianCrossings.near(m + 3, 3.0):
		_planter(4.56)
		_drain(2.10)
	if m in [168, 210, 246, 288, 318, 372, 432, 462]:
		_tree(4.28, 8.2, m)
	if m in [204, 258, 324, 366, 426]:
		_bench(4.25, 1.0)


func _boulevard(m: int) -> void:
	if PedestrianCrossings.near(m + 3, 4.5):
		return
	for span: Array in BOULEVARD:
		if m >= span[0] and m < span[1]:
			if m % 12 == 0:
				_tree(-6.3, 10.4 + (m % 5), m)
			if m % 24 == 0:
				_drain(-2.20)
			break
	for span: Array in RIGHT_BANK:
		if m >= span[0] and m < span[1]:
			if m % 18 == 0:
				_tree(4.52, 8.3 + sin(m) * 1.7, m)
			else:
				_grove(m, 4.52)
			break


func _refuge(at: Vector2) -> void:
	var x := at.x
	var z := at.y
	_b.box(x, 0.018, z, 3.95, 0.19, 1.14, KERB, "island")
	_b.box(x, 0.114, z, 3.51, 0.028, 0.86, Color("958676"), "island")
	_b.solid(Vector3(x, 0.003, z), Vector3(3.2, 0.22, 0.93))


## Broken groups leave open views of the river, mountains and adjoining streets.
func _grove(m: int, z: float) -> void:
	for j in 4:
		var seed := m * 0.51 + j * 2.43
		var h := 0.75 + 0.19 * cos(seed) + 0.34 * sin(m * 0.1)
		var place := Vector3(j * 1.35 - 2.02, -0.21, z + sin(seed) * 0.19)
		var size := Vector3(1.81, h + 0.47, 1.42)
		var tint := Color(0.59 + 0.1 * cos(seed), 0.69, 0.53, 0.22 + 0.12 * sin(seed))
		_b.place("bush", Transform3D(Basis(Vector3.UP, seed).scaled(size), place), tint)


func _valley(m: int, edge: float) -> void:
	if m >= 2916 and m < 3156 and m % 18 == 0:
		_tree(5.4, 8.3 + 1.4 * cos(m), m)
	if m >= 2952 and m < 3570 and m % 18 == 0 and not PedestrianCrossings.near(m, 12.0) and (m < 3174 or m > 3276):
		_tree(-14.97, 9.6 + 1.2 * sin(m), m)
	if m >= 3462 and m < 3576 and m % 18 == 0:
		_tree(5.18, 7.7 + 1.2 * cos(m), m)
	if m >= 4014 and m < 4164 and m % 18 == 0:
		_tree(-8.1, 7.6 + cos(m), m)
	if m >= 4260 and m < 4374 and m % 12 == 0:
		_tree(6.7, 7.7 + 1.5 * cos(m), m)
	if m >= 4548 and m < 4626:
		_grove(m, 5.6)
		if m % 12 == 0:
			_tree(8.9, 6.1 + sin(m), m)
	if m >= 4752 and m < 5262 and m % 18 == 0 and cos(m * 0.04) > -0.25:
		_tree(11.9, 8.6 + 1.8 * cos(m), m)
	if m >= 5712 and m < 6396 and m % 18 == 0 and sin(m * 0.038) > 0.14:
		_tree(10.85, 7.9 + sin(m), m)
	if (m >= 6612 and m < 6762 or m >= 7020 and m < 7422) and m % 12 == 0 and cos(m * 0.071) > -0.45:
		_tree(10.62, 9.7 + 1.8 * sin(m), m)
	if m in [3636, 3690, 3708]:
		_tree(6.6, 9.4, m)
	if m >= 3870 and m < 3966 and m % 18 == 0 and m != 3924:
		_tree(5.45, 9.1 + sin(m), m)
	if m >= 4830 and m < 6396 and not (m >= 5262 and m < 5412) and not (m >= 5538 and m <= 5580):
		if sin(m * 0.037) > -0.21:
			_grove(m, 8.0)
	if m >= 11994 and m < 12600 and cos(m * 0.064) > -0.42:
		_grove(m, -5.2)
	if m >= 12684 and m < 12786:
		_paving(edge + 0.10, 4.05)
		if m % 18 == 0:
			_drain(edge - 0.2)
	if (m >= 16530 and m < 16932 or m >= 17100 and m < 17454 or m >= 18876 and m < 18966) and sin(m * 0.081) > 0.0:
		_grove(m, 6.0)


func _peage(m: int, edge: float) -> void:
	if m % 42 == 0 and not (m >= 20148 and m < 20274):
		_drain(edge - 0.18)
	if m in [20028, 20058, 20088, 20118, 20292, 20322, 20412, 20454, 20514, 20754, 20796]:
		_tree(6.0, 7.0 + cos(m) * 1.6, m)


## Walk from the boulevard to the ramp across the planted island. Both landings
## are on the tangent, leaving the rounded nose free of posts and signs.
func _chardonnet(tile: Node3D, road: Transform3D) -> void:
	var section := _b.frame
	_b.frame = road
	_b.box(19.40, 0.22, 8.29, 2.92, 0.30, 5.24, FLAGSTONE, "slab", 0.021)
	_b.solid(Vector3(19.40, 0.22, 8.29), Vector3(2.92, 0.30, 5.24))
	_b.box(21.80, 0.18, 11.6, 7.72, 0.34, 2.88, FLAGSTONE, "landing", 0.028)
	_b.solid(Vector3(21.80, 0.18, 11.6), Vector3(7.60, 0.34, 2.70))
	_b.box(19.4, 0.427, 6.29, 2.7, 0.034, 0.42, KERB, "slab", 0.021)
	_b.box(25.1, 0.35, 11.6, 0.42, 0.034, 2.48, KERB, "slab", 0.028)
	for side in [-1, 1]:
		_b.frame = road.translated_local(Vector3.UP * 0.40)
		_bollard(19.4 + side * 1.24, 6.62)
		_b.frame = road.translated_local(Vector3.UP * 0.34)
		_bollard(24.77, 11.6 + side * 1.21)
		_bollard(33.54, 11.6 + side * 1.21)
	_b.frame = road
	for at: Vector3 in [Vector3(14, 0.16, 8.7), Vector3(15.2, 0.12, 9.5), Vector3(16.1, 0.08, 10.6),
			Vector3(14.5, 0.07, 10.2), Vector3(21.8, 0.13, 14.2), Vector3(23.1, 0.16, 14.5)]:
		var shape := Basis(Vector3.UP, at.x).scaled(Vector3(2.1, 1.06, 1.76))
		_b.place("bush", Transform3D(shape, at), Color(0.73, 0.76, 0.56, 0.18))

	# Close the triangle between the ramp and the through lanes up to the
	# rounded corner. Keep its asphalt below the original crossing bands.
	RoadCrossings.pave(tile, road, PackedVector3Array([
		Vector3(31.58, 0.24, 5.67), Vector3(34.26, 0.17, 5.67),
		Vector3(32.24, 0.22, 8.07), Vector3(33.55, 0.21, 8.07),
		Vector3(32.44, 0.18, 10.02), Vector3(33.55, 0.17, 10.02),
	]), "Chardonnet")
	_b.box(34.15, 0.10, 9.68, 3.25, 0.48, 7.82, FLAGSTONE, "landing", 0.012)
	_b.solid(Vector3(34.15, 0.10, 9.68), Vector3(3.25, 0.48, 5.36))
	_b.solid(Vector3(34.15, 0.10, 9.68), Vector3(2.20, 0.48, 7.82))
	_b.box(33.2, 0.32, 11.6, 0.42, 0.034, 2.7, KERB, "slab", 0.012)
	_bridge_return(road)
	_bridge_median(road)
	_b.frame = road * Transform3D(Basis(Vector3.UP, -0.46).scaled(Vector3.ONE * 0.8), Vector3(35.16, 0.34, 9.8))
	_board("A 480", "SISTERON", 0, 1)
	_b.frame = section


## Follow the fall of the deck. Turn the handrail in to meet the bridge post.
func _bridge_return(road: Transform3D) -> void:
	_b.solid(Vector3(37.0, -0.13, 6.69), Vector3(3.55, 0.56, 1.85), -0.10)
	_b.frame = road.translated_local(Vector3(37, 0.15, 6.69))
	_b.frame.basis.x -= Vector3.UP * 0.10
	_b.box(0, -0.28, 0, 3.56, 0.56, 1.85, FLAGSTONE, "slab")
	_b.frame = road.translated_local(Vector3(37.36, 0.115, 6.87))
	_b.frame = _b.frame.rotated_local(Vector3.UP, atan(0.54))
	_b.solid(Vector3(0, 0.36, 0), Vector3(3.20, 1.08, 0.12), -0.09)
	_b.frame.basis = road.basis
	_b.frame.basis.x -= Vector3.UP * 0.10 + road.basis.z * 0.54
	_b.box(0, 0.07, 0, 2.86, 0.16, 0.16, KERB, "coping")
	for x in [-1.4, 0]:
		_b.post(x, 0.43, 0, 0.084, 0.86, Rondeau.STEEL)
	for h in [0.25, 0.53, 0.83]:
		_b.box(0, h, 0, 2.86, 0.066, 0.085, Rondeau.STEEL)


## A rounded splitter closes the gap between the two independent decks.
## Their guardrails start at different stations and drop at different rates.
func _bridge_median(road: Transform3D) -> void:
	_b.frame = road.translated_local(Vector3(36.53, 0.26, -6.73))
	_b.solid(Vector3(0, -0.36, 0), Vector3(4.53, 0.72, 2.77), -0.115)
	_b.frame.basis.x -= Vector3.UP * 0.115
	_b.box(0, -0.4, 0, 4.82, 0.8, 3.02, KERB, "landing")
	_b.box(0, 0.003, 0, 4.52, 0.02, 2.66, FLAGSTONE, "landing")
	for side in [-1, 1]:
		var length := 3.4 if side > 0 else 5.4
		var slope := -0.11 if side > 0 else -0.202
		var z := -5.46 if side > 0 else -8.13
		_b.frame = road.translated_local(Vector3(35.45, 0.39, z))
		_b.solid(Vector3(length / 2, 0.28 + slope * length / 2, 0), Vector3(length, 1.04, 0.12), slope)
		_b.frame.basis.x += Vector3.UP * slope
		_b.box(length / 2, -0.19, 0, length, 0.42, 0.30, KERB, "slab")
		var count := 3 if side > 0 else 5
		for i in count:
			_b.post(i * length / count, 0.41, 0, 0.10, 0.82, Rondeau.STEEL)
		for y in [0.23, 0.52, 0.80]:
			_b.box(length / 2, y, 0, length, 0.07, 0.09, Rondeau.STEEL)


func _board(number: String, destination: String, z: float, direction: int) -> void:
	var road := _b.frame
	_b.frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0, z))
	for x in [-1, 1]:
		_b.post(x, 1.15, 0, 0.116, 4.1, Color("878684"))
	var enamel := Color("244a75") if number == "A 480" else Color("24604e")
	_b.box(0, 2.64, 0.08, 3.84, 0.96, 0.11, IVORY, "coping")
	_b.box(0, 2.64, 0.141, 3.75, 0.87, 0.046, enamel)
	var side := 1.0 if direction == 1 else -1.0
	_b.sign(destination, -side * 0.29, 2.64, 0.176, 2.72, 0.39)
	var plaque := Color("b23628") if number != "D 1091" else Color("f6c746")
	_b.box(0, 3.36, 0.10, 1.46, 0.45, 0.092, plaque)
	_b.sign(number, 0, 3.36, 0.156, 1.23, 0.27, number == "D 1091")
	var turn := Transform3D(Basis(Vector3.BACK, -0.78 * direction), Vector3(side * 1.39, 2.64, 0.178))
	_b.frame *= turn
	_b.box(0, 0, 0, 0.077, 0.53, 0.02, IVORY)
	var arrow := _b.frame
	for wing in [-1, 1]:
		_b.frame = arrow * Transform3D(Basis(Vector3.BACK, wing * 0.78), Vector3(wing * 0.095, 0.15, 0))
		_b.box(0, 0, 0, 0.08, 0.33, 0.02, IVORY)
	_b.frame = road


func _paving(left: float, right: float, solid := true) -> void:
	var width := right - left
	var centre := (left + right) * 0.5
	_b.box(0, -0.035, centre, 6.10, 0.29, width, FLAGSTONE, "slab")
	if solid:
		_b.solid(Vector3(0, -0.055, centre), Vector3(6.0, 0.33, width))
	var kerb := left + 0.125 if centre > 0 else right - 0.125
	for i in 6:
		_b.box(i - 2.5, 0.035, kerb, 0.995, 0.18, 0.266, KERB, "slab")
	_b.box(0, 0.113, kerb + signf(centre) * 0.32, 6.0, 0.012, 0.11, StreetBlocks.STONE, "stone")


func _bollard(x: float, z: float) -> void:
	_b.post(x, 0.49, z, 0.094, 1.04, IRON)
	_b.post(x, 0.92, z, 0.102, 0.07, IVORY)
	_b.post(x, 1.02, z, 0.127, 0.055, IRON)
	_b.post(x, 0.155, z, 0.16, 0.16, IRON)


func _drain(z: float) -> void:
	_b.box(0, 0.012, z, 0.62, 0.015, 0.31, IRON)
	for i in 9:
		_b.box(i * 0.06 - 0.24, 0.022, z, 0.026, 0.012, 0.25, Color("656569"))


func _tree(z: float, height: float, metre: int) -> void:
	var place := Vector3(0, -0.26 if metre > 500 else 0.0, z)
	var size := Vector3(height * 0.69, height, height * 0.69)
	_b.place("tree", Transform3D(Basis(Vector3.UP, metre * 0.63).scaled(size), place), Color(0.73, 0.76, 0.69, 0.69))
	if metre > 500:
		return
	_b.box(0, 0.1, z, 1.25, 0.062, 1.25, Color("534b3a"), "slab")
	for i in [-1, 1]:
		_b.box(0, 0.145, z + i * 0.63, 1.4, 0.07, 0.11, IRON)
		_b.box(i * 0.64, 0.145, z, 0.11, 0.07, 1.2, IRON)


func _planter(z: float) -> void:
	_b.box(0, 0.38, z, 1.9, 0.55, 0.77, Color("6b5550"), "coping")
	_b.box(0, 0.64, z, 2.02, 0.1, 0.85, Color("bb9779"), "coping")
	for i in 4:
		var at := Vector3(0.49 * i - 0.74, 0.61, z)
		_b.place("bush", Transform3D(Basis.IDENTITY.scaled(Vector3(0.78, 0.69, 0.78)), at), Color(0.82, 0.8, 0.72, 0.19))


func _bench(z: float, side: float) -> void:
	for i in 4:
		_b.box(0, 0.57, z + i * 0.136, 1.95, 0.07, 0.117, SEATS[i % 2])
	for i in 3:
		_b.box(0, 0.77 + i * 0.135, z + 0.21 + side * 0.25, 1.95, 0.11, 0.065, SEATS[i % 2])
	for x: float in [-0.74, 0.74]:
		_b.box(x, 0.32, z + 0.2, 0.09, 0.53, 0.45, IRON)
		_b.box(x, 0.8, z + 0.22 + side * 0.3, 0.07, 0.62, 0.05, IRON)


func _terrace() -> void:
	for x: float in [-1.25, 1.25]:
		_b.post(x, 0.49, 5.86, 0.074, 0.75, IRON)
		_b.post(x, 0.86, 5.86, 0.74, 0.06, IVORY)
		_b.post(x, 0.155, 5.86, 0.48, 0.06, IRON)
		for side: int in [-1, 1]:
			var chair := x + side * 0.64
			_b.post(chair, 0.56, 5.86, 0.42, 0.064, SEATS[1])
			_b.box(chair + side * 0.19, 0.85, 5.86, 0.055, 0.32, 0.38, SEATS[0])
			for foot: int in [-1, 1]:
				_b.box(chair + side * 0.17, 0.46, 5.86 + foot * 0.14, 0.04, 0.78, 0.04, IRON)
				_b.box(chair - side * 0.17, 0.32, 5.86 + foot * 0.14, 0.04, 0.48, 0.04, IRON)


func _directions() -> void:
	_b.frame *= Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(2.3, 0, 3.72))
	_b.post(0, 1.64, 0, 0.107, 3.28, Color("848686"))
	for i in 2:
		var y := 2.86 - i * 0.52
		_b.box(0, y, 0.08, 2.47, 0.505, 0.09, IVORY)
		_b.box(0, y, 0.135, 2.41, 0.446, 0.032, Color("1f6142"))
		_b.sign(["SISTERON", "BRIANÇON"][i], 0.19, y, 0.16, 1.75, 0.20)
		_b.box(-0.94, y, 0.161, 0.045, 0.27, 0.018, IVORY)
		var front := _b.frame
		for side: int in [-1, 1]:
			_b.frame = front * Transform3D(Basis(Vector3.BACK, side * 0.77), Vector3(-0.94 + side * 0.05, y + 0.077, 0))
			_b.box(0, 0, 0.166, 0.045, 0.163, 0.012, IVORY)
		_b.frame = front
