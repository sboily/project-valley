class_name Motorway
## The route joins from the right and leaves again on the right. Follow the A480 median
## through both changes of axis, including its change in height relative to the ramp.

const BEGIN := 5004
const END := 7770
const GAP := 5.81
# Chainage, distance to the left, height. Sampled between the two inner edge lines.
const MERGE := [
	Vector3(4632, 16.8, -0.07), Vector3(4644, 14.06, -0.07), Vector3(4656, 13.12, -0.10),
	Vector3(4680, 12.62, -0.17), Vector3(4704, 12.44, -0.18), Vector3(4716, 12.65, -0.15),
	Vector3(4752, 14.05, -0.07), Vector3(4776, 13.74, -0.07), Vector3(4800, 13.85, -0.09),
	Vector3(4812, 13.68, -0.11), Vector3(4824, 13.05, -0.12), Vector3(4848, 11.83, -0.12),
	Vector3(4872, 11.27, -0.09), Vector3(4896, 10.77, -0.04), Vector3(4932, 10.75, 0.02),
	Vector3(4944, 10.41, 0.05), Vector3(4956, 9.35, 0.08), Vector3(4968, 7.79, 0.09),
	Vector3(4980, 6.46, 0.06), Vector3(4992, 5.85, 0.03), Vector3(BEGIN, GAP, 0),
]
const FORK := [
	Vector3(END, GAP, 0), Vector3(7794, GAP, 0), Vector3(7806, 6.11, 0.03), Vector3(7824, 8.22, 0.06),
	Vector3(7836, 9.45, 0.07), Vector3(7860, 10.34, 0.18), Vector3(7884, 11.62, 0.23),
	Vector3(7908, 13.47, 0.35), Vector3(7920, 14.65, 0.4), Vector3(7932, 16.35, 0.45), Vector3(7956, 20.48, 0.49),
]


func _offset(m: int) -> Vector3:
	var curve := MERGE if m < BEGIN else FORK
	for i in range(1, curve.size()):
		var b: Vector3 = curve[i]
		if m <= b.x:
			var a: Vector3 = curve[i - 1]
			var v := a.lerp(b, inverse_lerp(a.x, b.x, m))
			return Vector3(0, v.z, -v.y)
	return Vector3(0, 0, -GAP)


func section(blocks: StreetBlocks, m: int, axis: PackedVector3Array, i: int, corner: Vector3) -> void:
	var road := blocks.frame
	var length := axis[i].distance_to(axis[i + 1])
	if m < BEGIN or m >= END:
		var ends: Array[Vector3] = []
		for k in 2:
			var offset := _offset(m + k * 6)
			var right := (axis[i + k + 1] - axis[i + k - 1]).cross(Vector3.UP).normalized()
			ends.append(axis[i + k] - corner + right * offset.z + Vector3.UP * offset.y)
		var forward := (ends[1] - ends[0]).normalized()
		var z := forward.cross(Vector3.UP).normalized()
		length = ends[0].distance_to(ends[1])
		blocks.frame = Transform3D(Basis(forward, z.cross(forward), z), (ends[0] + ends[1]) * 0.5)
	else:
		blocks.frame = road.translated_local(Vector3(0, 0, -GAP))
	var high := 0.81 * clampf(mini(m - 4629, 7953 - m) / 18.0, 0.0, 1.0)
	var tint := Color("a39f95").darkened(0.06 * absf(sin(m * 0.17)))
	blocks.box(0, high * 0.18 - 0.14, 0, length + 0.08, high * 0.36 + 0.28, 0.61, tint.darkened(0.23), "stone")
	blocks.box(0, high * 0.53, 0, length + 0.08, high * 0.59, 0.42, tint, "stone")
	blocks.box(0, high * 0.90, 0, length + 0.08, high * 0.20, 0.32, tint.lightened(0.14), "stone")
	blocks.solid(Vector3(0, high / 2, 0), Vector3(length + 0.08, high, 0.49))
	if high > 0.7 and m % 36 == 0:
		blocks.box(0, 0.76, 0.19, 0.23, 0.26, 0.08, StreetBlocks.IRON)
		blocks.box(-0.02, 0.77, 0.24, 0.15, 0.10, 0.04, Color("f5cb6b"))
	blocks.frame = road
