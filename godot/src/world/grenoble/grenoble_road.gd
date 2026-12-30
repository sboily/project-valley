class_name GrenobleRoad
extends RefCounted
## Distances along the route in metres. In each cross section x points along the road and z to the right.
## Gaps in the rows of trees, kerbs and bollards leave the side streets and crossings open.

const IRON := StreetBlocks.IRON
const IVORY := StreetBlocks.IVORY
const KERB := Color("b9b3a5")
const FLAGSTONE := Color("a99f91")
const SEATS := [Color("93563c"), Color("aa7149")]
const BOULEVARD := [[546, 702], [738, 846], [924, 1068], [1122, 1242], [1314, 1374], [1440, 1524]]
var _b: StreetBlocks


func _init(blocks: StreetBlocks) -> void:
	_b = blocks


func draw(axis: PackedVector3Array, step: float, corner: Vector3) -> void:
	for i in range(1, axis.size() - 1):
		var mid := (axis[i] + axis[i + 1]) / 2 - corner
		if mid.x < 0 or mid.x >= Scenery.TILE or mid.z > 0 or mid.z <= -Scenery.TILE:
			continue
		var forward := (axis[i + 1] - axis[i]).normalized()
		var right := forward.cross(Vector3.UP).normalized()
		_b.frame = Transform3D(Basis(forward, right.cross(forward), right), mid)
		var m := roundi(i * step)
		if m >= 60 and m < 120:
			_lafontaine(m)
		if m >= 156 and m < 474:
			_berriat(m)
		if m > 525 and m < 1530:
			_boulevard(m)
		if m >= 1560 and m < 3800 and m % 36 == 0:
			_drain(1.86)


func _lafontaine(m: int) -> void:
	# Two carriageways at different angles, with a narrow strip between them.
	_paving(2.42, 8.44)
	_paving(-14.35, -10.0)
	_b.box(0, -0.05, -8.80, 6.02, 0.135, 2.4, Color("545455"), "slab")
	_b.box(2.94, 0.022, -8.91, 0.1, 0.015, 2.0, IVORY)
	if m in [66, 72, 90, 102, 108]:
		_parked(m)
	_b.box(0, 0.018, -2.52, 6.01, 0.07, 0.21, KERB, "stone")
	if m < 108:
		_b.box(0, 0.01, -2.90, 6.02, 0.04, 0.55, Color("716b60"), "slab")
	if m not in [96, 102]:
		for x: float in [-1.5, 1.5]:
			_bollard(x, 2.85)
	if m in [60, 84, 108]:
		_tree(-10.85, 11.6, m)
	if m in [60, 114]:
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


func _berriat(m: int) -> void:
	if m in [186, 192, 270, 276, 300, 306, 342, 348, 402, 408, 450]:
		return
	_paving(3.95, 6.60)
	if m % 12 == 0:
		_bollard(-2.2, 2.93)
	if m % 36 == 0:
		_planter(4.56)
		_drain(2.10)
	if m in [168, 210, 246, 288, 318, 372, 432, 462]:
		_tree(4.28, 8.2, m)
	if m in [216, 228, 240, 252, 330, 366, 378, 390, 420, 444]:
		_tree(-8.39, 9.4, m)
	if m in [204, 258, 324, 366, 426]:
		_bench(4.25, 1.0)


func _boulevard(m: int) -> void:
	for span: Array in BOULEVARD:
		if m >= span[0] and m < span[1]:
			if m % 12 == 0:
				_tree(-6.3, 10.4 + (m % 5), m)
			if m % 24 == 0:
				_drain(-2.11)
			return


func _paving(left: float, right: float) -> void:
	var width := right - left
	var centre := (left + right) * 0.5
	_b.box(0, -0.035, centre, 6.01, 0.29, width, FLAGSTONE, "slab")
	if right > 8.0 or left < -10.0:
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
	var place := Vector3(0, 0, z)
	var size := Vector3(height * 0.69, height, height * 0.69)
	_b.place("tree", Transform3D(Basis(Vector3.UP, metre * 0.63).scaled(size), place), Color(0.73, 0.76, 0.69, 0.69))
	_b.box(0, 0.1, z, 1.25, 0.062, 1.25, Color("534b3a"), "slab")
	for i in [-1, 1]:
		_b.box(0, 0.145, z + i * 0.63, 1.4, 0.07, 0.11, IRON)
		_b.box(i * 0.64, 0.145, z, 0.11, 0.07, 1.2, IRON)


func _planter(z: float) -> void:
	_b.box(0, 0.38, z, 1.9, 0.55, 0.77, Color("6b5550"), "stone")
	_b.box(0, 0.64, z, 2.02, 0.1, 0.85, Color("bb9779"), "stone")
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
