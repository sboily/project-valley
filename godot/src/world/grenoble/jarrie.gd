class_name Jarrie
## The straight industrial frontage follows the valley floor even where the N85 viaduct
## curves away. Local x is parallel to the halls, z faces the river. Heights are NGF metres.

const ANCHOR := 14298
const SITE := Rect2(13972, -202, 720, 177)
const STEEL := Color("808c8d")
const LIGHT := Color("d2d3c9")
const ALLOY := Color("adb8ba")
const DARK := Color("414f53")
const TEAL := Color("347474")
const RUST := Color("954b35")
const SAFETY := Color("e6ad40")

var _b: StreetBlocks
var _origin: Transform3D


static func prepare(meshes: Dictionary, materials: Dictionary) -> void:
	var cladding := ShaderMaterial.new()
	cladding.shader = preload("res://shaders/works.gdshader")
	cladding.set_shader_parameter("patina", load(Materials.PHOTOS + "tun_sprayed_c.jpg"))
	materials.works = cladding
	var barrel := CylinderMesh.new()
	barrel.height = 1
	barrel.radial_segments = 32
	barrel.rings = 0
	barrel.material = Materials.named("v_lacquer")
	meshes.drum = barrel
	var cap := barrel.duplicate() as CylinderMesh
	cap.top_radius = 0.09
	meshes.cap = cap


static func frame(axis: PackedVector3Array, step: float) -> Transform3D:
	return StreetBlocks.road_frame(axis, roundi(ANCHOR / step)).translated_local(Vector3.LEFT * ANCHOR)


## Retain surveyed footprints, heights, collision shapes and roofs. Separate the plant's
## triangles before assigning materials, so houses across the river keep their own windows.
static func clad(mesh: ArrayMesh, site: Transform3D) -> ArrayMesh:
	var fresh := ArrayMesh.new()
	var local := site.inverse()
	for i in mesh.get_surface_count():
		var kind := mesh.surface_get_name(i)
		var arrays := mesh.surface_get_arrays(i)
		if kind.begins_with("facade_") or kind in ["roof_tile", "roof_slate"]:
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var town := PackedInt32Array()
			var works := PackedInt32Array()
			for k in range(0, indices.size(), 3):
				var a := indices[k]
				var b := indices[k + 1]
				var c := indices[k + 2]
				var p := local * ((v[a] + v[b] + v[c]) / 3.0)
				var target := works if SITE.has_point(Vector2(p.x, p.z)) else town
				target.append(a)
				target.append(b)
				target.append(c)
			if not works.is_empty():
				arrays[Mesh.ARRAY_INDEX] = works
				fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				fresh.surface_set_name(fresh.get_surface_count() - 1, "works")
			if town.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = town
		fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		fresh.surface_set_name(fresh.get_surface_count() - 1, kind)
	return fresh


## Assign each group to one tile, using its base rather than the elevated road.
func draw(blocks: StreetBlocks, site: Transform3D) -> void:
	_b = blocks
	_origin = site
	for x in range(14012, 14554, 12):
		if _base(x, -43, 266.2 + (x - 14012) * 0.002):
			_rack(x)
	for tank in [
		[14067, -61, 8, 14], [14077, -61, 8, 14], [14164, -57, 8, 18], [14175, -57, 8, 18],
		[14288, -71, 11, 16], [14302, -71, 11, 16], [14395, -140, 16, 22],
		[14419, -144, 16, 22], [14406, -165, 16, 22], [14426, -60, 10, 14], [14439, -60, 10, 14],
		[14585, -42, 16, 17], [14604, -42, 16, 17],
	]:
		if _base(tank[0], tank[1], 266.2 + (tank[0] - 14012) * 0.002):
			_tank(tank[2], tank[3])
	for rack in [[14061, -91, 4], [14119, -61, 5], [14268, -81, 7], [14373, -64, 5], [14513, -57, 6]]:
		if _base(rack[0], rack[1], 267.0):
			_tower(rack[2])
	for stack in [[14069, -99, 34, 2.4], [14135, -72, 39, 3.1], [14283, -86, 51, 3.3], [14401, -83, 33, 2.3], [14530, -85, 44, 2.9]]:
		if _base(stack[0], stack[1], 267):
			_chimney(stack[2], stack[3])
	for x in [14024, 14103, 14339, 14484, 14521, 14635]:
		if _base(x, -58, 266.0 if x < 14200 else 267.0):
			_roof(10.2 if x < 14200 else 14.4)
	if _base(14338, -45.6, 267.0):
		_b.box(0, 11.6, 0, 22, 4.3, 0.54, TEAL)
		_b.sign("JARRIE", 0, 11.58, 0.29, 17.8, 2.9)


func _base(x: float, z: float, level: float) -> bool:
	var place := _origin * Vector3(x, 0, z)
	if place.x < 0 or place.x >= Scenery.TILE or place.z > 0 or place.z <= -Scenery.TILE:
		return false
	place.y = level
	_b.frame = Transform3D(_origin.basis, place)
	return true


func _rod(a: Vector3, b: Vector3, diameter: float, colour: Color) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	var basis := Basis(x * diameter, b - a, x.cross(y) * diameter)
	_b.place("post", Transform3D(basis, (a + b) * 0.5), colour.srgb_to_linear())


func _rack(x: int) -> void:
	var h := 7.1
	for z: float in [-1.12, 1.12]:
		_b.box(-6, h * 0.5 - 1.2, z, 0.32, h + 2.4, 0.32, STEEL, "stone")
		_b.box(0, h, z, 12.02, 0.36, 0.19, DARK)
		_b.box(0, h + 1.75, z, 12.02, 0.19, 0.17, STEEL)
		for j in 4:
			_rod(Vector3(j * 3 - 6, h + 1.75 * (j % 2), z), Vector3(j * 3 - 3, h + 1.75 * (1 - j % 2), z), 0.15, STEEL)
	_b.box(-6, h, 0, 0.35, 0.38, 2.9, STEEL)
	for j in 3:
		var y := h + 0.58 + 0.94 * (j % 2)
		var z := j * 0.81 - 0.83
		_rod(Vector3(-6, y, z), Vector3(6, y, z), 0.71, [STEEL, LIGHT, ALLOY][j])
		_rod(Vector3(-4, y, z), Vector3(-3.76, y, z), 0.80, DARK)
	if x % 48 == 44 and x not in [14204, 14252]:
		_rod(Vector3(0, h + 1.5, 0), Vector3(0, h + 1.5, -12), 0.75, LIGHT)


func _tank(d: float, h: float) -> void:
	_b.box(0, h * 0.5 - 1, 0, d, h + 2, d, Color("d4d7ce"), "drum")
	_b.box(0, h + d * 0.046, 0, d, d * 0.093, d, ALLOY, "cap")
	for y in [h * 0.25, h * 0.5, h * 0.75, h]:
		_b.box(0, y, 0, d + 0.12, 0.13, d + 0.12, STEEL, "drum")
	_b.box(0, h - 1.55, 0, d + 0.06, 0.47, d + 0.06, TEAL, "drum")
	for j in 16:
		var a := TAU * j / 16
		var b := TAU * (j + 1) / 16
		var here := Vector3(cos(a) * d * 0.49, h + 1.04, sin(a) * d * 0.49)
		_rod(here - Vector3.UP * 1.1, here, 0.095, STEEL)
		_rod(here, Vector3(cos(b) * d * 0.49, h + 1.04, sin(b) * d * 0.49), 0.09, STEEL)
	for x: float in [-0.38, 0.38]:
		_b.post(x, h * 0.5, d * 0.5 + 0.22, 0.10, h + 2.0, STEEL)
	for j in range(1, int(h * 2)):
		_b.box(0, j * 0.5, d * 0.5 + 0.22, 0.82, 0.066, 0.08, DARK)


func _tower(floors: int) -> void:
	var h := floors * 5.0
	for x: float in [-6, 0, 6]:
		for z: float in [-4, 4]:
			_b.box(x, h * 0.5 - 1, z, 0.38, h + 2, 0.38, STEEL, "stone")
	for j in range(1, floors + 1):
		var y := j * 5.0
		_b.box(0, y, 0, 13.3, 0.36, 9.15, DARK, "stone")
		_b.box(0, y + 1.16, 0, 13.3, 0.10, 9.15, SAFETY, "rim")
		if j == floors - 1 and floors % 2 == 0:
			_b.box(0, y + 2.48, 0, 11.84, 4.82, 7.87, ALLOY, "stone")
			_b.box(0, y + 3.48, 3.97, 11.72, 0.98, 0.11, TEAL)
		if j == 2 or j == 4:
			_b.box(-2.87, y + 1.09, 3.95, 4.2, 1.86, 0.19, STEEL)
		for x in range(-6, 7, 2):
			_b.post(x, y + 0.59, 4.5, 0.10, 1.18, SAFETY)
		for side in [-1, 1]:
			_rod(Vector3(6 * side, y, 4), Vector3(0, y - 5, 4), 0.21, STEEL)
			_rod(Vector3(6 * side, y, -4), Vector3(6 * side, y - 5, 4), 0.24, STEEL)
	for x in [-4, 0, 4]:
		var height := h + (5.0 if x == 0 else 1.5)
		_b.box(x, height * 0.5, 0, 2.85, height, 2.85, ALLOY if x != 0 else LIGHT, "drum")
		_b.post(x + 1.42, height * 0.5, 1.4, 0.52, height, TEAL)
		_b.box(x, height, 0, 3.2, 0.48, 3.2, DARK, "drum")
		_b.post(x, height + 1.05, 0, 0.61, 2.1, STEEL)


func _chimney(h: float, d: float) -> void:
	_b.box(0, h * 0.5, 0, d, h, d, LIGHT, "drum")
	for j in (3 if h > 34 else 1):
		_b.box(0, h - 1.6 - j * 6.0, 0, d + 0.065, 3.0, d + 0.065, RUST, "drum")
	_b.post(0, h, 0, d + 0.26, 0.66, DARK)
	_b.post(-d * 0.56, h * 0.5, 0, 0.18, h, DARK)
	for y in [h - 17.0, h - 3.0]:
		_b.box(0, y, 0, d + 1.55, 0.21, d + 1.55, DARK, "drum")


func _roof(h: float) -> void:
	for x in [-9, 0, 9]:
		_b.box(x, h + 0.29, 0, 5.2, 1.42, 17.6, STEEL, "stone")
		_b.box(x - 2.64, h + 0.66, 0, 0.18, 0.68, 17.45, DARK)
		_b.box(x, h + 1.11, 0, 5.53, 0.19, 17.9, ALLOY)
