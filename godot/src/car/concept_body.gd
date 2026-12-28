class_name ConceptBody
extends CarBody
## "Car Concept" model (Khronos, CC BY 4.0). Its wheels are rebuilt, properly round, and the surfaces that Godot does
## not import well are made again.

const WHEELS: Array[String] = ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"]
const SIGNALS: Array[String] = ["BodyHeadlights", "BodyRearPanelsColor1", "BodyTurnsignalsRear"]  ## parts that carry a turn signal

var _rear_lights: ShaderMaterial
var _front_lamps: ShaderMaterial
var _rear_bar: ShaderMaterial  ## light bar across the rear


func _mount(screen: Texture2D) -> void:
	var model: Node3D = (load("res://assets/car/CarConcept.glb") as PackedScene).instantiate()
	add_child(model)
	for i in 4:
		_mount_wheel(model, i)
	steering_column = model.find_child("InteriorSteeringCylinder", true, false)
	column_rest = steering_column.basis * Basis(Vector3.UP, deg_to_rad(15.0))
	(model.find_child("InteriorSteeringEmblem", true, false) as Node3D).hide()
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		_restore_uv(part)
		_remake_surfaces(part, screen)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if _hides_cockpit(part.name):
			_replaced[part] = NO_SHADOW if part.cast_shadow == NO_SHADOW else DOUBLE_SIDED
	for part_name in SIGNALS:
		_add_signal(find_child(part_name, true, false))


func _mount_wheel(model: Node3D, i: int) -> void:
	var wheel: Node3D = model.find_child(WHEELS[i], true, false)
	wheel.reparent(pivots[i], false)
	wheel.transform = Transform3D.IDENTITY
	wheel.find_child(WHEELS[i] + "BrakePad", true, false).reparent(pivots[i], false)
	wheel.add_child(WheelMesh.tyre())
	wheel.add_child(WheelMesh.rim_edge(_side(i)))
	wheels.append(wheel)


## Parts of the model that the detailed cockpit replaces.
static func _hides_cockpit(part: String) -> bool:
	if part.begins_with("BodyDoor"):
		return "Mirror" in part or "Window" in part or "Handle" in part
	return part.begins_with("Interior") or part.begins_with("BodyWind") or part.begins_with("BodyRear") or part in ["BodyPillars", "BodyRoofPanel"]


func _block_sunlight() -> void:
	super()
	var half_size: Vector2 = _spec.half_size
	_add_opaque_box(Vector3(half_size.x * 1.6, 0.5, 0.03), Vector3(0.0, 0.58, _spec.middle - half_size.y * 0.8))  # bulkhead


# ------------------------------------------------------------------ surfaces

## The importer of Godot 4.8 swaps the two sets of coordinates on parts without a colour texture: the screen and the
## material grain would be read in the wrong place. This puts them back in the order of the file.
func _restore_uv(part: MeshInstance3D) -> void:
	var material := part.mesh.surface_get_material(0) as BaseMaterial3D
	if part.mesh.get_surface_count() != 1 or material == null or material.albedo_texture != null or material.ao_on_uv2:
		return
	var arrays := part.mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_TEX_UV2] == null:
		return
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	arrays[Mesh.ARRAY_TEX_UV2] = arrays[Mesh.ARRAY_TEX_UV]
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var surface := SurfaceTool.new()
	surface.create_from_arrays(arrays)
	if material.normal_enabled:
		surface.generate_tangents()
	var mesh := surface.commit()
	material = material.duplicate()
	material.ao_on_uv2 = true
	mesh.surface_set_material(0, material)
	part.mesh = mesh


## What the glTF import does not render well in Godot: windows, screen, number plate, tyres, brake lights.
func _remake_surfaces(part: MeshInstance3D, screen: Texture2D) -> void:
	for i in part.mesh.get_surface_count():
		var original := part.mesh.surface_get_material(i) as BaseMaterial3D
		if original == null:
			continue
		match original.resource_name:
			"Glass":
				part.set_surface_override_material(i, _window_pane())
				part.cast_shadow = NO_SHADOW
				continue
			"Tireside":
				part.hide()  # replaced by a properly round tyre
		var material := Materials.relight(_remake(original, screen))
		if original.resource_name == "Brakelight":
			_rear_lights = material
		elif original.resource_name == "Headlight":
			_front_lamps = material
		part.set_surface_override_material(i, material)


func _remake(original: BaseMaterial3D, screen: Texture2D) -> BaseMaterial3D:
	var material: BaseMaterial3D = original.duplicate()
	match original.resource_name:
		"Dashboard":
			material.emission_enabled = true
			material.emission = Color.WHITE
			material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			material.emission_texture = screen
			material.emission_energy_multiplier = 1.6
		"License":
			material = StandardMaterial3D.new()
			material.albedo_texture = load("res://assets/car/number_plate.png")
			material.roughness = 0.4
		"Interior 1", "Interior 2":
			material.albedo_color = Color(0.085, 0.085, 0.09)
		"Interior 3 Carmine":
			material.albedo_color = Color(0.42, 0.03, 0.03)
			material.roughness = 0.6
		"Paint 1 Carmine":
			material.normal_enabled = false
			material.albedo_color = _tint
			material.metallic = 0.35
			material.roughness = 0.32
			material.clearcoat_enabled = true
			material.clearcoat = 1.0
			material.clearcoat_roughness = 0.04
	return material


# ------------------------------------------------------------------ lights

## The turn signals are drawn over the first two parts; the third one is a turn signal as a whole.
func _add_signal(part: MeshInstance3D) -> void:
	var material := _shaded(preload("res://shaders/turn_signal.gdshader"))
	material.set_shader_parameter("part", _place_in_body(part))
	_place_signals(material)
	if part.name == "BodyTurnsignalsRear":
		material.set_shader_parameter("whole", 1.0)
		part.set_surface_override_material(0, material)
		return
	for i in part.mesh.get_surface_count():
		part.get_surface_override_material(i).next_pass = material
	if part.name == "BodyRearPanelsColor1":
		_rear_bar = material
		material.set_shader_parameter("bar", Vector4(0.0, 0.69, _spec.turn_signals[1].y, 0.010))


func _place_in_body(part: Node3D) -> Transform3D:
	var place := part.transform
	var parent := part.get_parent() as Node3D
	while parent != self:
		place = parent.transform * place
		parent = parent.get_parent() as Node3D
	return place


func light_up(braking: bool, headlights: bool) -> void:
	_rear_lights.set_shader_parameter("lamp_strength", 6.0 if braking else 1.2 if headlights else 0.12)
	_front_lamps.set_shader_parameter("lamp_strength", 9.0 if headlights else 2.0)
	_tell_lights(_rear_bar, braking, headlights)
