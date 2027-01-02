extends RefCounted
## Footways and lawns follow the existing ground mesh. The collision surface stays unchanged.
## The workshop stores the furniture and four surfaces in each optional .parks file.

const Schappe := preload("res://src/world/briancon/schappe.gd")
const Central := preload("res://src/world/briancon/central.gd")
const IRON := StreetBlocks.IRON
const STONE := StreetBlocks.STONE
const WOOD := Color("995939")
const LARCH := Color("c48c52")
const GREEN := Color("155248")
const GOLD := Color("d7a752")
const RED := Color("b84930")
const BLUE := Color("217484")
const FINISHES := [Color("526b35"), Color("bba47d"), Color("887864"), Color("984632")]


static func materials() -> Array[Material]:
	var surfaces: Array[Material] = []
	for i in FINISHES.size():
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/park_ground.gdshader")
		mat.set_shader_parameter("tint", FINISHES[i])
		mat.set_shader_parameter("lawn", i == 0)
		mat.set_shader_parameter("finish", load(Materials.SURFACES + ("grass_a.png" if i == 0 else "gravel_a.png")))
		surfaces.append(mat)
	return surfaces


static func draw(b: StreetBlocks, district: Node3D, file: FileAccess, materials_: Array[Material]) -> void:
	var objects: Array = JSON.parse_string(file.get_pascal_string())
	for row: Array in objects:
		if row[2] is Array:
			_span(b, row)
			continue
		var p: Array = row[1]
		b.frame = Transform3D(Basis(Vector3.UP, deg_to_rad(row[2])), Vector3(p[0], p[1], p[2]))
		match row[0]:
			"sign":
				_sign(b, row[3])
			"mailbox":
				b.box(0, 0.5, 0, 0.34, 1.79, 0.34, STONE, "stone")
				b.box(0, 1.41, 0, 0.42, 0.12, 0.42, StreetBlocks.KERB, "coping")
				b.box(0, 1.13, 0.2, 0.32, 0.33, 0.17, GREEN)
				b.box(0, 1.21, 0.3, 0.24, 0.042, 0.034, IRON)
				b.box(0, 1.08, 0.29, 0.14, 0.052, 0.02, STONE)
			"bench":
				_bench(b)
			"table":
				_picnic(b)
			"bin":
				_bin(b)
			"fountain":
				_fountain(b)
			"slide":
				_slide(b)
			"swings":
				_swings(b)
			"climber":
				_climber(b)
			"pavilion":
				Schappe.pavilion(b)
	_ground(district, file, materials_)


static func _ground(district: Node3D, file: FileAccess, materials_: Array[Material]) -> void:
	var mesh := ArrayMesh.new()
	for mat in materials_:
		var points := file.get_buffer(file.get_32()).to_vector3_array()
		if points.is_empty():
			continue
		var normals := PackedVector3Array()
		normals.resize(points.size())
		for i in range(0, points.size(), 3):
			var normal := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
			normals[i] = normal
			normals[i + 1] = normal
			normals[i + 2] = normal
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		if mat == materials_[0]:
			var edge := file.get_buffer(4 * points.size()).to_float32_array()
			var uv := PackedVector2Array()
			uv.resize(points.size())
			for i in points.size():
				uv[i] = Vector2(edge[i], 0)
			arrays[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count():
		var paths := MeshInstance3D.new()
		paths.name = "ParkPaths"
		paths.mesh = mesh
		paths.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paths.visibility_range_end = 620.0
		district.add_child(paths)


static func _span(b: StreetBlocks, row: Array) -> void:
	var ends := row.slice(1, 3)
	b.frame = Central.frame(ends)
	var start := Vector3(row[1][0], row[1][1], row[1][2])
	var extent := (b.frame.origin - start) * 2
	var length := extent.slide(Vector3.UP).length()
	if row[0] in ["bridge", "jetty"]:
		Schappe.deck(b, length, extent.y, row[0] == "bridge")
		return
	var level := b.frame
	var wall: bool = row[0] == "stone"
	var wood: bool = row[0] in ["pickets", "rails"]
	b.frame.basis *= Basis(Vector3.BACK, atan2(extent.y, length))
	var width := extent.length()
	var top := 0.64 if wall else 0.20
	b.box(0, top - 0.63, 0, width + 0.04, 1.2, 0.38, STONE, "masonry")
	b.box(0, top, 0, width + 0.05, 0.085, 0.45, StreetBlocks.KERB, "coping")
	b.solid(Vector3(0, 0.38, 0), Vector3(width, 1.45, 0.38))
	if wood:
		for y in [0.46, 0.91]:
			b.box(0, y, 0, width + 0.022, 0.136, 0.08, WOOD)
		if row[0] == "pickets":
			var count := ceili(width / 0.19)
			for i in count:
				b.box(((i + 0.5) / count - 0.5) * width, 0.73, 0.057, 0.113, 0.97, 0.053, LARCH, "coping")
		for x in [-width * 0.5, width * 0.5]:
			b.box(x, 0.65, 0, 0.14, 1.07, 0.14, WOOD)
		return
	for y in [top + 0.14, 1.11]:
		b.box(0, y, 0, width, 0.051, 0.06, GREEN)
	b.frame = level
	var bars := ceili(length / (1.5 if wall else 0.22))
	for i in bars:
		var at := float(i) / bars - 0.5
		var size := 0.074 if i == 0 or wall else 0.029
		b.post(length * at, 0.59 + top * 0.5 + extent.y * at, 0, size, 1.16 - top, GREEN)
	b.post(length / 2, 0.59 + top * 0.5 + extent.y / 2, 0, 0.074, 1.16 - top, GREEN)


static func _sign(b: StreetBlocks, title: String) -> void:
	for x in [-1.52, 1.52]:
		b.box(x, 0.78, 0, 0.14, 2.67, 0.14, GREEN)
		b.box(x, 2.15, 0, 0.17, 0.083, 0.17, GOLD, "coping")
	b.box(0, 1.58, 0, 3.06, 0.91, 0.078, GREEN)
	b.box(0, 1.58, 0.043, 2.9, 0.78, 0.022, GOLD, "coping")
	b.box(0, 1.58, 0.058, 2.85, 0.73, 0.022, GREEN, "coping")
	b.sign("BRIANÇON", 0, 1.77, 0.076, 1.27, 0.115)
	b.sign(title, 0, 1.47, 0.077, 2.64, 0.25)
	b.solid(Vector3(0, 0.85, 0), Vector3(3.14, 2.48, 0.14))


static func _bench(b: StreetBlocks) -> void:
	b.solid(Vector3(0, 0.49, 0), Vector3(1.9, 0.97, 0.56))
	for x in [-0.73, 0.73]:
		b.box(x, 0.08, 0, 0.12, 0.76, 0.42, IRON)
		b.box(x, 0.65, -0.26, 0.062, 0.68, 0.065, IRON, "trim", -0.15)
		b.post(x, 0.57, 0.18, 0.046, 0.26, IRON)
		b.box(x, 0.7, 0, 0.06, 0.04, 0.51, IRON)
	for i in 4:
		b.box(0, 0.48, 0.17 - 0.12 * i, 1.9, 0.064, 0.105, WOOD)
		b.box(0, 0.63 + 0.108 * i, -0.202 - 0.016 * i, 1.9, 0.09, 0.051, WOOD, "trim", -0.15)


static func _picnic(b: StreetBlocks) -> void:
	b.solid(Vector3(0, 0.42, 0), Vector3(2.12, 0.86, 1.72))
	for i in 5:
		b.box(0, 0.81, (i - 2) * 0.17, 2.14, 0.076, 0.155, LARCH)
	for side in [-1, 1]:
		b.box(side * 0.7, 0.42, 0, 0.11, 0.12, 1.69, WOOD)
		for end in [-1, 1]:
			b.box(side * 0.7, 0.32, end * 0.38, 0.12, 1.13, 0.108, WOOD, "trim", end * -0.45)
			b.box(0, 0.51, side * (0.72 + end * 0.076), 2.14, 0.065, 0.14, LARCH)


static func _bin(b: StreetBlocks) -> void:
	b.post(0, 0.35, 0, 0.49, 0.93, IRON)
	var base := b.frame
	for i in 14:
		b.frame = base.rotated_local(Vector3.UP, TAU * i / 14)
		b.box(0, 0.43, 0.25, 0.09, 0.72, 0.035, WOOD)
	b.post(0, 0.82, 0, 0.56, 0.055, GREEN)
	b.post(0, 0.85, 0, 0.38, 0.02, Color("10171a"))


static func _fountain(b: StreetBlocks) -> void:
	b.solid(Vector3(0, 0.39, 0), Vector3(1.54, 0.87, 0.97))
	b.box(0, 0.43, -0.39, 0.45, 1.79, 0.46, StreetBlocks.KERB, "stone")
	b.box(0, 1.32, -0.39, 0.59, 0.12, 0.59, STONE, "coping")
	b.box(0, 0.99, -0.035, 0.065, 0.066, 0.31, GREEN)
	b.post(0, 0.94, 0.1, 0.07, 0.16, GREEN)
	b.box(0, 0.11, 0.22, 1.52, 0.67, 0.88, STONE, "stone")
	b.box(0, 0.45, 0.22, 1.36, 0.03, 0.7, Color("406f72"), "pane")
	for side in [-1, 1]:
		b.box(0, 0.48, 0.22 + side * 0.4, 1.58, 0.12, 0.11, STONE, "coping")
		b.box(side * 0.74, 0.48, 0.22, 0.11, 0.12, 0.74, STONE, "coping")


static func _slide(b: StreetBlocks) -> void:
	b.solid(Vector3(0, 1.14, 0), Vector3(1.51, 2.42, 1.51))
	for x in [-0.67, 0.67]:
		for z in [-0.67, 0.67]:
			b.post(x, 1.37, z, 0.14, 3.64, LARCH)
		b.box(x, 2.01, 0, 0.09, 0.7, 1.3, BLUE, "coping")
		b.box(x, 2.46, 0, 0.12, 0.09, 1.4, GOLD)
	b.box(0, 1.39, 0, 1.51, 0.15, 1.51, WOOD)
	for side in [-1, 1]:
		b.box(0, 3.33, side * 0.44, 1.95, 0.11, 1.11, RED, "trim", side * 0.6)
		b.box(side * 0.41, 0.74, -0.98, 0.09, 1.78, 0.12, BLUE, "trim", 0.34)
		b.box(side * 0.39, 0.9, 1.92, 0.078, 0.25, 2.82, GOLD, "trim", 0.47)
	for i in 5:
		b.box(0, 0.22 + 0.24 * i, -1.16 + 0.086 * i, 0.87, 0.079, 0.14, LARCH)
	b.box(0, 0.8, 1.9, 0.74, 0.086, 2.81, Color("aec1be"), "trim", 0.47)
	b.box(0, 0.17, 3.46, 0.81, 0.09, 0.75, Color("aec1be"), "coping")


static func _swings(b: StreetBlocks) -> void:
	for side in [-1, 1]:
		for end in [-1, 1]:
			b.box(side * 1.98, 1.16, end * 0.6, 0.15, 3.41, 0.15, LARCH, "trim", -end * 0.39)
			b.post(side * 0.85 + end * 0.31, 1.52, 0, 0.029, 2, IRON)
		b.box(side * 1.98, 1.15, 0, 0.18, 0.14, 1.5, RED)
		b.box(side * 0.85, 0.52, 0, 0.69, 0.084, 0.34, BLUE, "coping")
	b.box(0, 2.52, 0, 4.5, 0.18, 0.19, BLUE)


static func _climber(b: StreetBlocks) -> void:
	b.solid(Vector3(0, 1.1, 0), Vector3(0.32, 2.3, 0.32))
	var base := b.frame
	b.post(0, 1.83, 0, 0.24, 4.61, LARCH)
	b.post(0, 4.17, 0, 0.3, 0.24, GOLD)
	for i in 8:
		b.frame = base.rotated_local(Vector3.UP, TAU * i / 8)
		b.box(0, 1.83, 1.17, 0.053, 4.94, 0.053, BLUE, "trim", -0.52)
		for j in 6:
			var radius := 2.1 - j * 0.3
			b.frame = base.rotated_local(Vector3.UP, TAU * (i + 0.5) / 8)
			b.box(0, 0.22 + j * 0.53, radius * 0.9239, radius * 0.79, 0.045, 0.045, RED)
