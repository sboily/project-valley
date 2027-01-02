class_name RearMirrors
extends SubViewport
## The road behind, for all the mirrors of a cockpit: one wide picture that mirror.gdshader cuts up. Every other frame
## is enough.

const PICTURE := Vector2i(1536, 272)
const HEIGHT := 19.0  ## of the picture, in degrees: it then spans 86 degrees across
## What the mirrors copy from the light of the player's picture.
const LIGHT: Array[StringName] = [
	&"background_mode", &"sky", &"sky_rotation", &"background_energy_multiplier", &"ambient_light_source", &"ambient_light_color", &"ambient_light_energy",
	&"ambient_light_sky_contribution", &"reflected_light_source", &"fog_enabled", &"fog_light_color", &"fog_light_energy", &"fog_sun_scatter", &"fog_density", &"fog_sky_affect"]

var _car: Car
var _glass: ShaderMaterial
var _camera := Camera3D.new()
var _frames := 0


func _init(car: Car, glass: ShaderMaterial) -> void:
	_car = car
	_glass = glass
	size = PICTURE
	use_hdr_2d = true
	positional_shadow_atlas_size = 0
	mesh_lod_threshold = 4.0
	render_target_update_mode = UPDATE_DISABLED
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = HEIGHT
	_camera.near = 0.3
	_camera.far = 9000.0
	_camera.environment = Environment.new()
	add_child(_camera)
	_glass.set_shader_parameter("rear", get_texture())


func _process(_delta: float) -> void:
	_frames += 1
	if (_frames + _car.seat) % 2:  # with two players, never on the same frame
		return
	var spec := _car.spec
	var place := Vector3(0.0, spec.head.y + 0.05, spec.middle - spec.half_size.y * 0.55)
	_camera.global_transform = _car.get_global_transform_interpolated() * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-1.5)), place)
	var hidden := Car.PLAYER_LAYERS[_car.seat] | Car.INSIDE_LAYERS[0] | Car.INSIDE_LAYERS[1] | Headlights.PICTURED_LAYER
	if Settings.devices.two_players:
		hidden |= Camera.VIEW_LAYERS[1 - _car.seat]
	_camera.cull_mask = 0xFFFFF & ~hidden
	if _car.player and _car.player.ambience:
		_copy_light(_car.player.ambience, _camera.environment)
	_glass.set_shader_parameter("to_rear", _camera.get_camera_projection() * Projection(_camera.global_transform.affine_inverse()))
	render_target_update_mode = UPDATE_ONCE


## The current light, but without the adjustments of the final picture: they will apply to the mirror as to the rest.
static func _copy_light(source: Environment, target: Environment) -> void:
	for property in LIGHT:
		var value: Variant = source.get(property)
		if target.get(property) != value:
			target.set(property, value)
