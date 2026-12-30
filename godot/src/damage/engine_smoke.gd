class_name EngineSmoke
extends GPUParticles3D
## What comes out from under the bonnet of a damaged car: a thread of steam, then smoke, thick and dark once the engine has
## given up.

const THIN := Color(0.62, 0.63, 0.65)
const DARK := Color(0.16, 0.155, 0.15)
const SETTLED := 0.25  ## a car that has broken down goes on smoking this much (0 to 1)

var _damage: Damage
var _material := ShaderMaterial.new()
var _since := 0.0  ## the breakdown (s)


## place: of the engine, in the axes of the car.
func _init(place: Vector3) -> void:
	position = place
	amount = 70
	lifetime = 2.6
	local_coords = false
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visibility_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 20, 80))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.45, 0.04, 0.25)
	process.direction = Vector3.UP
	process.spread = 16.0
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.7
	process.gravity = Vector3(0.25, 0.35, 0.1)
	process.damping_min = 0.2
	process.damping_max = 0.6
	process.scale_min = 0.4
	process.scale_max = 1.0
	process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_material.shader = preload("res://shaders/powder_snow.gdshader")
	quad.material = _material
	draw_pass_1 = quad


## damage: of the car it belongs to at present.
func follow(damage: Damage) -> void:
	_damage = damage


func _process(delta: float) -> void:
	var strength := _damage.smoke()
	_since = _since + delta if _damage.broken_down() else 0.0
	if _damage.broken_down():
		strength = lerpf(1.0, SETTLED, smoothstep(4.0, 25.0, _since))
	emitting = strength > 0.02
	if not emitting:
		return
	amount_ratio = lerpf(0.25, 1.0, strength)
	var tint := THIN.lerp(DARK, smoothstep(0.6, 1.0, strength))
	_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_material.set_shader_parameter("density", lerpf(0.08, 0.36, strength))
