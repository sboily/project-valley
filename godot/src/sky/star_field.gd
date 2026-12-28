class_name StarField
extends MultiMeshInstance3D
## The stars, one small square each, and now and then a shooting star (drawn by the sky itself, sky.gdshader).

const VALUES := 7  ## per star in stars.bin: direction, size, colour
const FLOATS := 20  ## per instance in a MultiMesh: transform, colour, custom data
const FALL := 0.9  ## time that a shooting star lasts (s)

var _material := ShaderMaterial.new()
var _sky: ShaderMaterial
var _night := 0.0
var _countdown := 6.0  ## before the next shooting star; negative while it falls (s)
var _start := Vector3.UP
var _heading := Vector3.RIGHT
var _random := RandomNumberGenerator.new()


func _init(sky: ShaderMaterial) -> void:
	_sky = sky
	_material.shader = preload("res://shaders/stars.gdshader")
	_material.set_shader_parameter("clouds", load("res://assets/sky/clouds.png"))
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	var stars := FileAccess.get_file_as_bytes("res://assets/sky/stars.bin").to_float32_array()
	multimesh.instance_count = stars.size() / VALUES
	multimesh.buffer = _instances(stars)
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func _instances(stars: PackedFloat32Array) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(stars.size() / VALUES * FLOATS)
	for i in stars.size() / VALUES:
		var to := i * FLOATS
		var from := i * VALUES
		for diagonal: int in [0, 5, 10]:
			buffer[to + diagonal] = 1.0
		for k in 3:
			buffer[to + 12 + k] = stars[from + 4 + k]
			buffer[to + 16 + k] = stars[from + k]
		buffer[to + 15] = 1.0
		buffer[to + 19] = stars[from + 3]
	return buffer


## night: 0 in full daylight, 1 in the dark; coverage: by the clouds; moonlight: outshines the faint ones.
func set_state(to_sky: Basis, moon: Vector3, sun_height: float, night: float, coverage: float, moonlight: float) -> void:
	_night = night
	_material.set_shader_parameter("to_sky", to_sky)
	_material.set_shader_parameter("strength", smoothstep(-4.0, -12.0, sun_height) * (1.0 - 0.35 * moonlight))
	_material.set_shader_parameter("coverage", coverage)
	_material.set_shader_parameter("moon", moon)


func _process(delta: float) -> void:
	visible = _night > 0.02
	if visible:
		_material.set_shader_parameter("sharpness", get_viewport().scaling_3d_scale)
	_countdown -= delta
	if _night < 0.8 or _countdown > 0.0:
		return
	if _countdown < -FALL:
		_countdown = _random.randf_range(9.0, 40.0)
		_sky.set_shader_parameter("shooting_star", Vector4.ZERO)
		return
	if _countdown + delta >= 0.0:
		_choose_path()
	var share := -_countdown / FALL
	var place := (_start + _heading * share * 0.42).normalized()
	_sky.set_shader_parameter("shooting_star", Vector4(place.x, place.y, place.z, sin(share * PI)))
	_sky.set_shader_parameter("shooting_star_heading", (_heading - place * _heading.dot(place)).normalized())


func _choose_path() -> void:
	var angle := _random.randf() * TAU
	_start = Vector3(cos(angle) * 0.75, _random.randf_range(0.5, 1.0), sin(angle) * 0.75).normalized()
	_heading = _start.cross(Vector3(_random.randf() - 0.5, _random.randf(), _random.randf() - 0.5)).normalized()
	if _heading.y > 0.0:
		_heading = -_heading
