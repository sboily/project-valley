class_name ChimneySmoke
extends GPUParticles3D
## The thread of smoke over the chimney of the chalet, when a fire burns there.

const TINT := Color(0.66, 0.67, 0.70)


## place: top of the chimney.
func _init(place: Vector3) -> void:
	position = place
	amount = 60
	lifetime = 9.0
	preprocess = 8.0
	local_coords = false
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visibility_range_end = 700.0
	visibility_aabb = AABB(Vector3(-30, -2, -30), Vector3(60, 40, 60))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.18, 0.02, 0.18)
	process.direction = Vector3.UP
	process.spread = 9.0
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.1
	process.gravity = Vector3(0.10, 0.03, 0.05)
	process.scale_min = 1.1
	process.scale_max = 2.4
	process_material = process
	var quad := QuadMesh.new()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/powder_snow.gdshader")
	look.set_shader_parameter("tint", Vector3(TINT.r, TINT.g, TINT.b))
	look.set_shader_parameter("density", 0.16)
	quad.material = look
	draw_pass_1 = quad
