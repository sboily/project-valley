class_name Plants
## Trees, shrubs and grass: flat pictures that always face the camera (tree.gdshader), tufts of crossed strips.

## Cell width / tree height, see "workshop textures". The last two rows, larches without needles, are only on the winter
## sheet.
const TREES: Array[float] = [0.515, 0.615, 0.5511, 0.515, 0.515, 1.2701, 1.0188, 1.8064, 0.515, 0.515]
const BUSHES: Array[float] = [0.9467, 0.7557, 1.2368, 1.2713, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
## Trees of the gardens, and clumps of flowers: see "workshop gardens".
const GARDEN: Array[float] = [0.5151, 0.515, 1.1194, 0.608, 1.6141, 0.515, 0.5658, 0.515, 0.7736, 1.0]
const FLOWERS: Array[float] = [3.3451, 2.4855, 3.2841, 1.6017, 1.0263, 1.4331, 1.4117, 3.4653, 1.094, 2.5538]
const PANEL: Array[Vector2] = [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(-0.5, 1)]
## Strips: angle, distance from the centre (m).
const TUFT: Array[Vector2] = [
	Vector2(0.35, 0.10), Vector2(2.75, 0.30), Vector2(4.65, 0.24), Vector2(1.55, 0.34),
]

static var _sheets: Dictionary[String, Array] = {}  ## materials that use each picture sheet
static var _winter := false


static func tree() -> Mesh:
	return _panel("trees", TREES, {})


## Forests of the detailed mountains: the same trees, visible up to four or five kilometres away.
static func far_tree() -> Mesh:
	return _panel("trees", TREES, {share = TileDresser.FOREST_SHARE, transparency = 2.4})


static func shrub() -> Mesh:
	return _panel("bushes", BUSHES, {cells = Vector2(8, 4), size = Vector2(2048, 2048), share = TileDresser.SHRUB_SHARE, bush = 1.0})


## Birches, poplars, maples, garden firs and clipped shrubs. Null with a scenery that does not have them yet.
static func garden_tree() -> Mesh:
	if not ResourceLoader.exists(Materials.SURFACES + "garden_a.png"):
		return null
	return _panel("garden", GARDEN, {cells = Vector2(16, 9), size = Vector2(4096, 4608), kinds = 9.0, first_broadleaf = 6.0})


## Null with a scenery that does not have any yet.
static func flowers() -> Mesh:
	if not ResourceLoader.exists(Materials.SURFACES + "flowers_a.png"):
		return null
	return _panel("flowers", FLOWERS, {
		cells = Vector2(8, 10), size = Vector2(2048, 5120), kinds = 10.0,
		share = TileDresser.FLOWER_SHARE, bush = 1.0, first_wild = 7.0,
	})


## A vertical panel of 1 m x 1 m, turned towards the camera by its shader.
static func _panel(sheet: String, proportions: Array[float], settings: Dictionary) -> Mesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/tree.gdshader")
	material.set_shader_parameter("proportions", proportions)
	for setting: String in settings:
		material.set_shader_parameter(setting, settings[setting])
	_sheets.get_or_add(sheet, []).append(material)
	_leaf_out(sheet, material)
	var strips := _Strips.new()
	for corner in PANEL:
		strips.add(Vector3(corner.x, corner.y, 0), Vector2(corner.x + 0.5, 1.0 - corner.y), Vector3.RIGHT.cross(Vector3.UP), 0)
	var mesh := strips.mesh(false)
	mesh.surface_set_material(0, material)
	mesh.custom_aabb = AABB(Vector3(-0.9, 0, -0.9), Vector3(1.8, 1.1, 1.8))
	return mesh


## Winter pictures, or those of the other seasons, for all the trees.
static func drop_leaves(winter: bool) -> void:
	if winter == _winter:
		return
	_winter = winter
	for sheet in _sheets:
		for material: ShaderMaterial in _sheets[sheet]:
			_leaf_out(sheet, material)


static func _leaf_out(sheet: String, material: ShaderMaterial) -> void:
	var picture := Materials.SURFACES + sheet + ("_winter" if _winter and sheet != "flowers" else "")
	material.set_shader_parameter("foliage", load(picture + "_a.png"))
	material.set_shader_parameter("normals", load(picture + "_n.png"))
	if sheet == "trees":
		material.set_shader_parameter("cells", Vector2(16, 10 if _winter else 8))
		material.set_shader_parameter("size", Vector2(8192, 10240 if _winter else 8192))


static func grass(photo: Texture2D) -> Material:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/grass.gdshader")
	material.set_shader_parameter("grasses", load(Materials.SURFACES + "grasses.png"))
	material.set_shader_parameter("photo", photo)
	material.set_shader_parameter("brightness", Materials.BRIGHTNESS)
	return material


## Tuft: four strips 1 m wide and 50 cm high, scattered and leaning outwards.
static func tuft() -> Mesh:
	var strips := _Strips.new()
	for i in TUFT.size():
		var outwards := Vector3(cos(TUFT[i].x), 0, sin(TUFT[i].x))
		var sideways := Vector3(-outwards.z, 0, outwards.x)
		for corner in PANEL:
			var place := outwards * (TUFT[i].y + corner.y * 0.10) + sideways * corner.x + Vector3.UP * (corner.y * 0.5 - 0.035)
			strips.add(place, Vector2(corner.x + 0.5 if i % 2 == 0 else 0.5 - corner.x, 1.0 - corner.y), outwards, i)
	return strips.mesh(true)


## Rectangles put together in one mesh, four corners each.
class _Strips:
	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _uv := PackedVector2Array()
	var _numbers := PackedVector2Array()

	func add(place: Vector3, uv: Vector2, normal: Vector3, number: int) -> void:
		_vertices.append(place)
		_normals.append(normal)
		_uv.append(uv)
		_numbers.append(Vector2(number, 0))

	## numbered: the second set of coordinates holds the number of the strip.
	func mesh(numbered: bool) -> ArrayMesh:
		var faces := PackedInt32Array()
		for corner in range(0, _vertices.size(), 4):
			for k: int in [0, 2, 1, 0, 3, 2]:
				faces.append(corner + k)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_TEX_UV] = _uv
		if numbered:
			arrays[Mesh.ARRAY_TEX_UV2] = _numbers
		arrays[Mesh.ARRAY_INDEX] = faces
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result
