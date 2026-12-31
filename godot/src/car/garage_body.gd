class_name GarageBody
extends CarBody
## The five cars whose parts the workshop writes ("workshop garage"): body, steering wheel, one front wheel, one rear
## wheel and one brake, outer side on the left.

const ONLY_FOR_WHEELS: Array[String] = ["wheel_front", "wheel_rear", "brake"]  ## parts copied to each wheel

var _rear_lights: ShaderMaterial  ## of the cars whose rear lights are a separate surface
var _lamp_units: Array[ShaderMaterial] = []  ## surfaces with a picture of the lamps


func _mount(_screen: Texture2D) -> void:
	var parts: Dictionary[String, MeshInstance3D] = {}
	var model: Node3D = (load("res://assets/garage/%s.glb" % _spec.key) as PackedScene).instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		parts[String(part.name)] = part
		_dress(part)
	add_child(model)
	steering_column = parts.steering
	column_rest = steering_column.basis
	_replaced[parts.steering] = DOUBLE_SIDED
	for i in 4:
		var wheel := Node3D.new()
		pivots[i].add_child(wheel)
		wheels.append(wheel)
		_copy_part(parts["wheel_front" if i < 2 else "wheel_rear"], wheel, _side(i))
		if parts.has("brake"):
			_copy_part(parts.brake, pivots[i], _side(i))
	for part_name in ONLY_FOR_WHEELS:
		if parts.has(part_name):
			parts[part_name].free()
	if _spec.key == "truck":
		_add_round_lamps()


static func _copy_part(original: MeshInstance3D, parent: Node3D, side: float) -> void:
	var part: MeshInstance3D = original.duplicate()
	parent.add_child(part)
	part.transform = Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI) * original.basis, Vector3.ZERO)


# ------------------------------------------------------------------ surfaces

func _dress(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var surface := part.mesh.surface_get_material(i).resource_name
		var material := _material(surface)
		if _spec.has("cabin") and surface in ["paint", "interior", "glass"]:
			material.set_shader_parameter("cabin", _spec.cabin)
			material.set_shader_parameter("body", _spec.body)
			_inside_out.append(material)
		part.set_surface_override_material(i, material)
		if surface == "glass" and part.mesh.get_surface_count() == 1:
			part.cast_shadow = NO_SHADOW


func _material(surface: String) -> ShaderMaterial:
	match surface:
		"glass":
			var pane := _window_pane()
			pane.set_shader_parameter("lamp_covers", _spec.get("lamp_covers", 10.0))
			return pane
		"paint":
			return _varnished()
		"bed":
			return _plain(Color(0.72, 0.68, 0.62), 0.9, 0.0, load("res://assets/garage/planks.jpg"))
		"brake":
			return _plain(Color(0.42, 0.42, 0.43), 0.45, 0.8)
		"leather":
			return _plain(Color(0.025, 0.025, 0.027), 0.65)
		"stop":
			if _rear_lights == null:  # one on each side
				_rear_lights = _red_glass()
			return _rear_lights
	return _pictured(surface)


## Pictures of a surface: _c colour, _p properties, _f lamps.
func _picture_path(surface: String, kind: String) -> String:
	return "res://assets/garage/%s_%s_%s.png" % [_spec.key, surface, kind]


func _varnished() -> ShaderMaterial:
	var material := super()
	if ResourceLoader.exists(_picture_path("paint", "c")):
		material.set_shader_parameter("color", load(_picture_path("paint", "c")))
	return material


static func _plain(color: Color, roughness: float, metallic := 0.0, picture: Texture2D = null) -> ShaderMaterial:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = picture
	material.roughness = roughness
	material.metallic = metallic
	return Materials.relight(material)


static func _red_glass() -> ShaderMaterial:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.01, 0.01)
	material.roughness = 0.2
	material.emission_enabled = true
	material.emission = Color(0.5, 0.01, 0.01)
	return Materials.relight(material)


func _pictured(surface: String) -> ShaderMaterial:
	var material := _shaded(preload("res://shaders/garage.gdshader"))
	material.set_shader_parameter("color", load(_picture_path(surface, "c")))
	material.set_shader_parameter("properties", load(_picture_path(surface, "p")))
	material.set_shader_parameter("light_value", _spec.get("shades", {}).get(surface, 1.0))
	if ResourceLoader.exists(_picture_path(surface, "f")):
		material.set_shader_parameter("lamps", load(_picture_path(surface, "f")))
		_lamp_units.append(material)
		_place_signals(material)
		if _spec.key == "truck":
			material.set_shader_parameter("lens", Vector4(0.70, 1.05, 1.92, 0.14))
	return material


# ------------------------------------------------------------------ lights

## Round turn signals of the old truck, on the wings and at the rear, and the holders of its reversing lights.
func _add_round_lamps() -> void:
	var glass := SphereMesh.new()
	glass.radius = 0.046
	glass.height = 0.07
	glass.radial_segments = 24
	glass.rings = 12
	var holder := CylinderMesh.new()
	holder.top_radius = 0.053
	holder.bottom_radius = 0.042
	holder.height = 0.05
	holder.radial_segments = 24
	holder.material = _plain(Color(0.03, 0.03, 0.032), 0.45)
	for i in 4:
		var forwards := 1.0 if i < 2 else -1.0
		var place: Vector3 = _spec.turn_signals[i / 2] * Vector3(_side(i), 1, 1)
		var material := _shaded(preload("res://shaders/turn_signal.gdshader"))
		material.set_shader_parameter("side", _side(i))
		_signal_lamps.append(material)
		_add_lamp_part(glass, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), place)).material_override = material
		_add_lamp_part(holder, Transform3D(Basis(Vector3.RIGHT, PI / 2.0 * forwards), place - Vector3(0, 0, 0.026 * forwards)))
	for side: float in [1.0, -1.0]:  # the glass is made by reversing_lights.gd
		var place: Vector3 = _spec.reversing[0] * Vector3(side, 1, 1)
		_add_lamp_part(holder, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), place + Vector3(0, 0, 0.026)))


func _add_lamp_part(mesh: Mesh, place: Transform3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = place
	add_child(part)
	return part


func light_up(braking: bool, headlights: bool) -> void:
	super(braking, headlights)
	if _rear_lights:
		_rear_lights.set_shader_parameter("lamp_strength", 6.0 if braking else 1.2 if headlights else 0.12)
	for material in _lamp_units:
		_tell_lights(material, braking, headlights)
