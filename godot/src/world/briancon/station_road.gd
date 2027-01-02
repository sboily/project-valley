extends RefCounted
## Avenue du Général de Gaulle. The wall is sampled on the same surveyed axis as the
## parking bays. Local X runs towards the station, positive Z points towards the tracks.

const Central := preload("res://src/world/briancon/central.gd")
const CAP := Color("c5bba8")
const LIMESTONE := [Color("c2b6a2"), Color("c9beab"), Color("bfb6a9"), Color("c2b7a9")]
const IRON := Color("3b4747")
const LIGHT := Vector3(0, 6.28, -2.04)


static func masonry() -> ArrayMesh:
	# A wall section is roughly 5 m long. Keep the stone courses at their
	# natural size and align the foot of the weathering with the ground.
	var box := BoxMesh.new()
	var arrays := box.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		var p := points[i]
		uv[i] = Vector2(p.x * 5 + p.z * 0.42, 1.0 - p.y * 1.88)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Materials.named("v_stone"))
	return mesh


static func _has_lamp(section: int, i: int) -> bool:
	return i % 7 == (4 if section == 1 else 2)


static func lights(road: Dictionary, buffer: PackedFloat32Array) -> void:
	var walls: Array = road.get("walls", [])
	for section in walls.size():
		var line: Array = walls[section]
		for i in line.size() - 1:
			if _has_lamp(section, i):
				var p := Central.frame([line[i], line[i + 1]]) * LIGHT
				buffer.append_array(PackedFloat32Array([p.x, p.y, p.z, 0]))


static func lay(road: Dictionary, add: Callable, clear_strip: Callable) -> void:
	for row: Array in road.get("parking", []):
		for i in row.size():
			var bay: Array = row[i]
			var t := Central.frame(bay)
			add.call(t.origin, t.basis.z, "parking", [bay[1][1] - bay[0][1], i == row.size() - 1])
	var walls: Array = road.get("walls", [])
	for section in walls.size():
		var line: Array = walls[section]
		for i in line.size() - 1:
			var t := Central.frame([line[i], line[i + 1]])
			var a := Vector3(line[i][0], line[i][1], line[i][2])
			var end: Array = line[i + 1]
			var span := 2.0 * t.origin.distance_to(a)
			var pitch := asin((end[1] - a.y) / span)
			var last := i == line.size() - 2
			add.call(t.origin, t.basis.z, "wall", [span, pitch, section, i, last])
			clear_strip.call(t, Rect2(-span / 2 - 0.2, -4.7, span + 0.4, 7.5))


static func draw(b: StreetBlocks, span: float, pitch: float, section: int, i: int, last: bool) -> void:
	var level := b.frame
	b.frame = level.rotated_local(Vector3.BACK, pitch)
	var tint: Color = LIMESTONE[(i * 3 + section) % LIMESTONE.size()]
	b.box(0, -0.035, 0, span + 0.06, 1.88, 0.42, tint, "masonry")
	b.box(0, 0.167, 0, span + 0.045, 0.165, 0.452, Color("958b7e"), "stone")
	# Separate coping stones with a recessed joint and a small overhang.
	b.box(0, 0.931, 0, span + 0.04, 0.073, 0.47, Color("837a70"), "stone")
	for j in 4:
		b.box((j - 1.5) * span / 4, 0.976, 0, span / 4 - 0.012, 0.121, 0.52, CAP, "stone")
	b.solid(Vector3(0, 0.13, 0), Vector3(span + 0.02, 1.8, 0.46))
	if section != 2:
		for y in [1.18, 1.49]:
			b.box(0, y, 0, span + 0.04, 0.048, 0.054, IRON)
		for x in [-span / 2, 0.0]:
			b.post(x, 1.27, 0, 0.062, 0.51, IRON)
			b.box(x, 1.052, 0, 0.13, 0.038, 0.13, IRON)
	if i % 3 == 0:
		_pier(b, -span / 2)
	if last:
		_pier(b, span / 2)
	b.frame = level
	if _has_lamp(section, i):
		_lamp(b)
	if section == 2 or (section == 1 and i >= 13):
		_garden(b, i)


static func _pier(b: StreetBlocks, x: float) -> void:
	b.box(x, 0.41, 0, 0.55, 1.64, 0.54, Color("aa9d89"), "stone")
	b.box(x, 1.25, 0, 0.63, 0.12, 0.62, CAP, "coping")


static func _lamp(b: StreetBlocks) -> void:
	b.post(0, 0.34, -0.46, 0.25, 0.64, IRON)
	b.post(0, 3.36, -0.46, 0.126, 6.17, IRON)
	b.box(0, 6.4, -1.26, 0.097, 0.094, 1.66, IRON)
	b.box(0, 6.38, LIGHT.z, 0.38, 0.16, 0.89, IRON, "coping")
	b.box(0, 6.3, LIGHT.z, 0.26, 0.04, 0.64, Color("f6ead3"))


static func _garden(b: StreetBlocks, i: int) -> void:
	if i % 2:
		var width := 5.7 + 0.76 * sin(i * 1.77)
		var size := Vector3(width, width * 1.61, width)
		var tree := Transform3D(Basis(Vector3.UP, i * 0.72).scaled(size), Vector3(0, -0.53, 1.49))
		b.place("tree", tree, Color(0.73, 0.81, 0.52, 0.64))
	for j in 2:
		var h := 1.84 + 0.4 * cos(i * 0.77 + j)
		var hedge := Transform3D(Basis.IDENTITY.scaled(Vector3(3.43, h, 2.47)), Vector3(j * 2.41 - 1.21, -0.39, 1.52))
		b.place("bush", hedge, Color(0.56, 0.68, 0.42, 0.36))
