class_name Props
## Objects repeated along the road: rocks, parked cars, snow poles, and the shadow under a car.

const ROCKS := 12  ## six detailed shapes, then the same ones simplified for the small boulders
const OBJECTS := 16  ## parked cars (fifteen models) and picnic table, in the order of the counts in the .objects files
const POLE: Array[Array] = [["red", 0.0, 1.62, 0.024], ["delineator", 1.62, 1.80, 0.025], ["red", 1.80, 2.05, 0.024]]  ## material, bottom, top, radius (m)

static var _objects: Dictionary[String, Mesh] = {}
static var _pole: ArrayMesh
static var _shadow: ShaderMaterial


static func rocks() -> Array[Mesh]:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/rock.gdshader")
	material.set_shader_parameter("color", load(Materials.SURFACES + "rocks_a.png"))
	material.set_shader_parameter("normal_tex", load(Materials.SURFACES + "rocks_n.png"))
	material.set_shader_parameter("brightness", Materials.BRIGHTNESS)
	return _numbered("rock_", ROCKS, _load_meshes("rocks", material))


static func objects() -> Array[Mesh]:
	return _numbered("object_", OBJECTS, _objects_file())


## For the cars on the road: "body_0" to "body_14", "ski_box", and "wheel_0" to "wheel_2" with radius 1, whose outer side
## faces +x.
static func car_part(part: String) -> Mesh:
	return _objects_file()[part]


static func _objects_file() -> Dictionary[String, Mesh]:
	if _objects.is_empty():
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/simple_car.gdshader")
		material.set_shader_parameter("board", load(Materials.SURFACES + "cars_a.png"))
		material.set_shader_parameter("properties", load(Materials.SURFACES + "cars_p.png"))
		_objects = _load_meshes("objects", material)
	return _objects


static func _load_meshes(file: String, material: Material) -> Dictionary[String, Mesh]:
	var meshes: Dictionary[String, Mesh] = {}
	var scene: Node = (load("res://assets/scenery/%s.gltf" % file) as PackedScene).instantiate()
	for part: MeshInstance3D in scene.get_children():
		part.mesh.surface_set_material(0, material)
		meshes[String(part.name)] = part.mesh
	scene.free()
	return meshes


static func _numbered(prefix: String, count: int, meshes: Dictionary[String, Mesh]) -> Array[Mesh]:
	var shapes: Array[Mesh] = []
	shapes.resize(count)
	for part in meshes:
		if part.begins_with(prefix):
			shapes[int(part.trim_prefix(prefix))] = meshes[part]
	return shapes


## Pole set at the roadside for the snowplough: red, with a white reflective ring near the top.
static func pole() -> Mesh:
	if _pole == null:
		_pole = ArrayMesh.new()
		for section in POLE:
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = section[3]
			cylinder.bottom_radius = section[3]
			cylinder.height = section[2] - section[1]
			cylinder.radial_segments = 7
			cylinder.rings = 0
			var surface := SurfaceTool.new()
			surface.append_from(cylinder, 0, Transform3D(Basis.IDENTITY, Vector3.UP * (section[1] + section[2]) * 0.5))
			surface.set_material(Materials.named(section[0]))
			surface.commit(_pole)
	return _pole


## Contact shadow of a car: hardly any light reaches the underside, and even less the foot of the tyres. Without it,
## the car seems to float. shape: half width, half length, front and rear axles; track_width: distance from the tyres
## to the axis (m).
static func contact_shadow(shape: Vector4, track_width: float) -> MeshInstance3D:
	if _shadow == null:
		_shadow = ShaderMaterial.new()
		_shadow.shader = preload("res://shaders/contact_shadow.gdshader")
	var box := BoxMesh.new()
	box.size = Vector3(shape.x * 2.0 + 0.7, 0.9, shape.y * 2.0 + 0.7)
	var shadow := MeshInstance3D.new()
	shadow.mesh = box
	shadow.material_override = _shadow
	shadow.position.y = -0.15
	shadow.set_instance_shader_parameter("shape", shape)
	shadow.set_instance_shader_parameter("track_width", track_width)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.visibility_range_end = 150.0
	return shadow
