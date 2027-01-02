extends RefCounted
## Rue Centrale. Use the same graded asphalt endpoints as the parked vehicles.

const IRON := StreetBlocks.IRON
const WHITE := Color("e4dfd1")
const WOOD := Color("8a5336")
const LANTERNS := [0, 3, 7, 11]
const LIGHT := Vector3(0, 4.12, 1.65)


static func frame(bay: Array) -> Transform3D:
	var a := Vector3(bay[0][0], bay[0][1], bay[0][2])
	var b := Vector3(bay[1][0], bay[1][1], bay[1][2])
	var along := (b - a).slide(Vector3.UP).normalized()
	return Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (a + b) / 2)


static func mark_bay(b: StreetBlocks, rise: float, last: bool) -> void:
	var road := b.frame
	b.frame *= Transform3D(Basis(Vector3.BACK, atan2(rise, 6)), Vector3.ZERO)
	# Broken edge and short returns. The through lane is on the left.
	for i in 6:
		b.box(i - 2.5, 0.021, -1.06, 0.56, 0.009, 0.09, WHITE)
	b.box(-2.99, 0.021, -0.78, 0.09, 0.009, 0.64, WHITE)
	b.box(-2.99, 0.021, 0.87, 0.09, 0.009, 0.44, WHITE)
	if last:
		b.box(2.99, 0.021, 0, 0.09, 0.009, 2.2, WHITE)
	b.frame = road


static func draw(b: StreetBlocks, index: int, rise: float, last: bool) -> void:
	mark_bay(b, rise, last)
	var road := b.frame
	if index in LANTERNS:
		_lantern(b)
	elif index in [2, 6, 9]:
		_planter(b, 1.72)
	elif index in [4, 10]:
		_bench(b)
	if index == 0:
		b.frame = road * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0, 1.65))
		b.box(0, 2.54, 0.073, 0.6, 0.6, 0.05, WHITE)
		b.box(0, 2.54, 0.102, 0.55, 0.55, 0.026, Color("1e5092"))
		b.sign("P", 0, 2.54, 0.12, 0.41, 0.41)
		b.frame = road
	if index in [1, 5, 8, 11]:
		_planter(b, -5.23)
	else:
		for x in [-1.5, 1.5]:
			b.bollard(x, -5.14)


static func _lantern(b: StreetBlocks) -> void:
	var z := LIGHT.z
	b.post(0, 0.27, z, 0.31, 0.44, IRON)
	b.post(0, 0.7, z, 0.21, 0.82, IRON)
	b.post(0, 2.37, z, 0.108, 2.95, IRON)
	for h in [1.09, 3.59, 3.78]:
		b.post(0, h, z, 0.245, 0.056, IRON)
	b.post(0, 3.88, z, 0.4, 0.097, IRON)
	b.box(0, LIGHT.y, z, 0.32, 0.41, 0.32, WHITE)
	for x in [-0.16, 0.16]:
		for side in [-0.16, 0.16]:
			b.box(x, LIGHT.y, z + side, 0.032, 0.43, 0.032, IRON)
	b.post(0, 4.36, z, 0.65, 0.08, IRON)
	b.post(0, 4.45, z, 0.45, 0.11, IRON)
	b.post(0, 4.56, z, 0.18, 0.15, IRON)


static func _planter(b: StreetBlocks, z: float) -> void:
	b.box(0, 0.31, z, 1.63, 0.51, 0.62, IRON)
	for i in 3:
		b.box(0, 0.225 + 0.13 * i, z, 1.68, 0.112, 0.67, WOOD)
	for x in [-0.64, 0.64]:
		b.box(x, 0.32, z, 0.073, 0.52, 0.69, IRON)
	for i in 3:
		var tint := Color(0.61, 0.68, 0.33, 0.48) if i != 1 else Color(0.9, 0.43, 0.34, 0.57)
		var size := Vector3(0.74, 0.57 + 0.12 * i, 0.68)
		b.place("bush", Transform3D(Basis.IDENTITY.scaled(size), Vector3((i - 1) * 0.53, 0.48, z)), tint)


static func _bench(b: StreetBlocks) -> void:
	for x in [-0.66, 0.66]:
		b.box(x, 0.31, 1.73, 0.098, 0.49, 0.44, IRON)
		b.post(x, 0.76, 1.96, 0.05, 0.71, IRON)
	for i in 4:
		b.box(0, 0.59, 1.53 + 0.12 * i, 1.87, 0.066, 0.099, WOOD)
		b.box(0, 0.75 + 0.10 * i, 1.92, 1.87, 0.084, 0.06, WOOD)
