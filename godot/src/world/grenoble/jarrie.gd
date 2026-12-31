class_name Jarrie
## The straight industrial frontage follows the valley floor even where the N85 viaduct
## curves away. Local x is parallel to the halls, z faces the river. Heights are NGF metres.

const MERGE := 15822
const ANCHOR := 14298
const SITE := Rect2(13972, -202, 720, 177)
const STEEL := Color("808c8d")
const LIGHT := Color("d2d3c9")
const ALLOY := Color("adb8ba")
const DARK := Color("414f53")
const TEAL := Color("347474")
const RUST := Color("954b35")
const SAFETY := Color("e6ad40")
const BLUE := Color("406278")
# Left edge, street face, sill to roof, number of six-metre bays.
const HALLS := [
	[14008, -46.1, 9.3, 7], [14084, -47.45, 9.4, 5], [14324, -45.96, 14.7, 7],
	[14469, -44.00, 14.4, 8], [14522, -43.72, 14.4, 6], [14500, -28.15, 13.1, 8],
	[14590, -26.74, 12.1, 14],
]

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
		[14587, -87, 14, 23], [14605, -87, 14, 23],
		[14237, -67, 8, 10], [14247, -67, 8, 10], [14237, -77, 8, 10], [14247, -77, 8, 10],
	]:
		if _base(tank[0], tank[1], 266.2 + (tank[0] - 14012) * 0.002):
			_tank(tank[2], tank[3])
	for rack in [[14061, -91, 4], [14119, -61, 5], [14268, -81, 7], [14373, -64, 5], [14513, -57, 6]]:
		if _base(rack[0], rack[1], 267.0):
			_tower(rack[2])
	for stack in [[14069, -99, 34, 2.4], [14135, -72, 39, 3.1], [14283, -86, 51, 3.3], [14401, -83, 33, 2.3], [14530, -85, 44, 2.9]]:
		if _base(stack[0], stack[1], 267):
			_chimney(stack[2], stack[3])
	for x in [14024, 14100, 14339, 14484, 14521, 14635]:
		if _base(x, -58, 266.0 if x < 14200 else 267.0):
			_roof(10.2 if x < 14200 else (11.8 if x > 14600 else 14.4))
	for i in HALLS.size():
		var row: Array = HALLS[i]
		if _base(row[0], row[1], 267.0):
			_hall(row[2], row[3], i)
	for plant in [[14034, -72, 9.0], [14100, -82, 9.1], [14354, -64, 14.4], [14484, -84, 14.1], [14540, -59, 14.1], [14651, -50, 11.8]]:
		if _base(plant[0], plant[1], 267.0 + plant[2]):
			_extraction()
	for column in [[14051, -83, 25], [14104, -108, 29], [14253, -89, 32], [14258, -89, 24],
			[14313, -91, 28], [14320, -91, 32], [14455, -66, 27], [14549, -74, 32], [14556, -74, 29]]:
		if _base(column[0], column[1], 267):
			_column(column[2])
	# Trussed galleries over the service road, with pipe returns down to the lower rack.
	for gallery in [[14038, 48, 12], [14194, 72, 13], [14270, 54, 17], [14360, 60, 13], [14431, 48, 17]]:
		if _base(gallery[0], -45.4, 267):
			_gallery(gallery[1], gallery[2])
	if _base(14342, -45.0, 267.0):
		_b.box(0, 11.6, 0, 22, 4.3, 0.54, TEAL)
		_b.sign("JARRIE", 0, 11.58, 0.29, 17.8, 2.9)
	for x in [14072, 14169, 14242, 14295, 14433]:
		if _base(x, -49.0, 267):
			for j in 3:
				var y := 2.85 + j * 0.74
				var z := -0.8 * j
				_elbow(Vector3(-3.2, y, -9), Vector3(-3.2, y, z), Vector3(3.2, y, z), 0.46, [LIGHT, STEEL, TEAL][j])
				_elbow(Vector3(3.2, y, z), Vector3(4.5, y, z), Vector3(4.5, 7.75, z), 0.46, STEEL)
				_elbow(Vector3(4.5, 7.75, z), Vector3(4.5, 8.44, z), Vector3(4.5, 8.44, 6), 0.46, STEEL)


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


## A quarter bend with straight inlet and outlet runs. Keep the insulation
## continuous around the elbow and add thicker flanges at the couplings.
func _elbow(a: Vector3, corner: Vector3, b: Vector3, d: float, colour: Color) -> void:
	var radius := minf(1.25 * d, minf(a.distance_to(corner), b.distance_to(corner)) * 0.8)
	var u := (a - corner).normalized()
	var v := (b - corner).normalized()
	var origin := corner + (u + v) * radius
	var last := corner + u * radius
	_rod(a, last, d, colour)
	for j in range(1, 5):
		var angle := j * PI / 8.0
		var next := origin - (v * cos(angle) + u * sin(angle)) * radius
		var overlap := (next - last).normalized() * d * 0.105
		_rod(last - overlap, next + overlap, d, colour)
		last = next
	_rod(last, b, d, colour)
	_rod(last, last + v * 0.14, d * 1.16, DARK)


func _hall(h: float, count: int, index: int) -> void:
	var width := count * 6.0
	var colour: Color = [RUST, TEAL, BLUE, STEEL][index % 4]
	_b.box(width * 0.5, h - 0.47, 0, width + 0.3, 0.81, 1.15, colour)
	_b.box(width * 0.5, h, 0, width + 0.55, 0.17, 1.36, LIGHT)
	for j in count + 1:
		var x := j * 6.0
		_b.box(x, h * 0.5 - 1, 0, 0.30, h + 1.85, 1.32, STEEL, "stone")
		if j % 3 == 0:
			_b.post(x, h * 0.5, 0.77, 0.20, h, DARK)
		if j == count:
			break
		if (j + index) % 4 == 1:
			_b.box(x + 3, 2.48, 0.52, 4.72, 5.32, 0.46, DARK)
			_b.box(x + 3, 2.36, 0.80, 4.29, 4.87, 0.15, colour)
			for k in range(1, 9):
				_b.box(x + 3, k * 0.55, 0.89, 4.22, 0.055, 0.04, STEEL)
			_b.box(x + 3, 5.47, 1.24, 5.64, 0.22, 2.53, STEEL, "trim", 0.10)
			for side in [-1, 1]:
				_b.post(x + 3 + side * 2.44, 0.3, 1.39, 0.21, 2.2, SAFETY)
		if h > 10 and (j + index) % 3 == 1 and index != 2:
			_b.box(x + 3, h - 3.9, 0.42, 3.36, 2.5, 0.9, DARK)
			for k in 6:
				_b.box(x + 3, h - 4.91 + 0.40 * k, 0.98, 3.25, 0.16, 0.44, ALLOY, "trim", 0.42)
	if index in [0, 2, 5, 6]:
		var face := _b.frame
		_b.frame = face.translated_local(Vector3(width - 9, 0, 2.02))
		_stairs(h, 3 if h > 11 else 2)
		_b.frame = face


func _stairs(h: float, flights: int) -> void:
	var rise := h / flights
	for side in [-1, 1]:
		_b.box(side * 3.94, h * 0.5 - 0.5, 0.96, 0.18, h + 1.0, 0.18, DARK)
	for j in flights:
		var direction := 1 if j % 2 == 0 else -1
		var a := Vector3(-3.2 * direction, j * rise, 0)
		var b := Vector3(3.2 * direction, (j + 1) * rise, 0)
		_b.box(4.0 * direction, b.y, 0, 1.72, 0.26, 2.34, STEEL)
		for side: int in [-1, 1]:
			var z := Vector3.BACK * (0.87 * side)
			_rod(a + z, b + z, 0.23, DARK)
			_rod(a + z + Vector3.UP, b + z + Vector3.UP, 0.10, SAFETY)
		for k in 16:
			var p := a.lerp(b, (k + 0.5) / 16)
			_b.box(p.x, p.y, 0, 0.46, 0.11, 1.79, STEEL)
			if k % 3 == 0:
				_b.post(p.x, p.y + 0.5, 0.87, 0.085, 1.03, SAFETY)


func _extraction() -> void:
	_b.box(0, 0.81, 0, 11.5, 1.95, 4.95, DARK, "stone")
	for x in [-4, 0, 4]:
		_b.box(x, 2.65, 0, 3.7, 2.85, 4.4, ALLOY)
		for j in 5:
			_b.box(x, 1.98 + j * 0.37, 2.27, 3.24, 0.21, 0.29, DARK)
		_b.post(x, 4.31, 0, 3.32, 0.69, STEEL)
		_b.post(x, 4.66, 0, 2.79, 0.09, DARK)
		_elbow(Vector3(x, 0.3, 6), Vector3(x, 2.6, 6), Vector3(x, 2.6, 2), 1.12, LIGHT)
	for x in [-5.0, 4.5]:
		_b.post(x, 4.29, -1.92, 0.88, 8.69, STEEL)
		_b.post(x, 8.65, -1.92, 1.26, 0.36, DARK)


func _column(h: float) -> void:
	_b.box(0, h * 0.5, 0, 3.55, h, 3.55, ALLOY, "drum")
	_b.box(0, h + 0.48, 0, 3.52, 0.97, 3.52, LIGHT, "cap")
	_elbow(Vector3(0, h, 0), Vector3(0, h + 2.5, 0), Vector3(0, h + 2.5, 2.82), 0.63, LIGHT)
	_elbow(Vector3(0, h + 2.5, 2.82), Vector3(0, h + 2.5, 4), Vector3(0, 1.2, 4), 0.63, LIGHT)
	for j in range(5, int(h), 5):
		_b.post(0, j, 0, 5.07, 0.20, DARK)
		_b.box(0, j - 1.1, 0, 3.62, 0.39, 3.62, TEAL, "drum")
		for k in 10:
			var a := Vector3(cos(TAU * k / 10), 0, sin(TAU * k / 10)) * 2.42 + Vector3.UP * j
			var b := Vector3(cos(TAU * (k + 1) / 10), 0, sin(TAU * (k + 1) / 10)) * 2.42 + Vector3.UP * j
			_rod(a, a + Vector3.UP, 0.083, SAFETY)
			_rod(a + Vector3.UP, b + Vector3.UP, 0.087, SAFETY)


func _gallery(length: int, h: float) -> void:
	_b.box(length * 0.5, h, 0, length, 0.38, 2.62, DARK)
	_b.box(length * 0.5, h + 2.3, 0, length, 0.19, 2.88, ALLOY)
	for x in range(0, length + 1, 3):
		_b.box(x, h + 1.12, 1.22, 0.13, 2.25, 0.17, BLUE)
		if x % 18 == 0 or x == length:
			_b.box(x, h * 0.5 - 1.0, 0, 0.53, h + 2.0, 0.8, STEEL, "stone")
			_rod(Vector3(x, h - 2.5, 0), Vector3(x + (2 if x < length else -2), h, 0), 0.26, DARK)
		if x < length:
			_rod(Vector3(x, h, 1.22), Vector3(x + 3, h + 2.3, 1.22), 0.16, BLUE)
	for j in 2:
		var y := h + 0.59 + j * 0.92
		var colour := LIGHT if j == 0 else RUST
		_elbow(Vector3(0, 7.65, j), Vector3(0, y, j), Vector3(length - 1.5, y, j), 0.68, colour)
		_elbow(Vector3(length - 1.5, y, j), Vector3(length, y, j), Vector3(length, 7.65, j), 0.68, colour)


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
	var frame := _b.frame
	_b.frame = frame.translated_local(Vector3(0, 0, 5.44))
	_stairs(h, floors)
	_b.frame = frame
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


## The original pack placed a signal at the end of the acceleration lane.
## Remove both the pole and the lenses, keeping every other sign on the tile.
static func clear_signal(tile: Node3D, road: Transform3D) -> void:
	var post := road * Vector3(2.62, 1.5, 7.19)
	if not Rect2(-4, -Scenery.TILE - 4, Scenery.TILE + 8, Scenery.TILE + 8).has_point(Vector2(post.x, post.z)):
		return
	for part: MeshInstance3D in tile.find_children("*_signs", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh
		var copy := ArrayMesh.new()
		for i in mesh.get_surface_count():
			var kind := mesh.surface_get_name(i)
			var arrays := mesh.surface_get_arrays(i)
			if kind in ["light_pole", "lights"]:
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var kept := PackedInt32Array()
				for j in range(0, indices.size(), 3):
					if vertices[indices[j]].distance_squared_to(post) > 6.25:
						kept.append_array(indices.slice(j, j + 3))
				if kept.is_empty():
					continue
				arrays[Mesh.ARRAY_INDEX] = kept
			copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var k := copy.get_surface_count() - 1
			copy.surface_set_material(k, mesh.surface_get_material(i))
			copy.surface_set_name(k, kind)
		part.mesh = copy
