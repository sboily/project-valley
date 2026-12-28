class_name MountainShadow
extends SubViewport
## Map of the shadow that the mountains cast on the whole valley, drawn off screen (terrain_shadow.gdshader) and read
## by all the shaders. It is recomputed in bands, one per frame, as the sun moves.

const BANDS := 12

var frame: Rect2  ## extent of the altitude and shadow maps (m, before recentring)
var _band := ColorRect.new()
var _next_band := BANDS
var _computed_for := Vector3.DOWN  ## direction of the light


func _init() -> void:
	var file := FileAccess.get_file_as_bytes("res://assets/sky/relief.bin")
	size = Vector2i(file.decode_s32(0), file.decode_s32(4))
	var spacing := file.decode_float(16)
	frame = Rect2(file.decode_float(8), file.decode_float(12), size.x * spacing, size.y * spacing)
	var altitudes := Image.create_from_data(size.x, size.y, false, Image.FORMAT_R16, file.slice(20))
	altitudes.generate_mipmaps()
	var relief := ImageTexture.create_from_image(altitudes)
	disable_3d = true
	use_hdr_2d = true
	render_target_clear_mode = CLEAR_MODE_ONCE
	render_target_update_mode = UPDATE_DISABLED
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/terrain_shadow.gdshader")
	material.set_shader_parameter("relief", relief)
	material.set_shader_parameter("extent", frame.size)
	material.set_shader_parameter("spacing", spacing)
	_band.material = material
	add_child(_band)
	RenderingServer.global_shader_parameter_set("altitudes", relief)
	RenderingServer.global_shader_parameter_set("terrain_shadow", get_texture())


## The world was recentred: the altitude and shadow maps follow.
func fit(offset: Vector3) -> void:
	var corner := Vector2(offset.x, offset.z) - frame.position
	RenderingServer.global_shader_parameter_set("shadow_frame", Vector4(corner.x, corner.y, 1.0 / frame.size.x, 1.0 / frame.size.y))


## To be called at each picture, with the direction of the light.
func follow(light: Vector3) -> void:
	light.y = maxf(light.y, 0.004)
	var gap := light.angle_to(_computed_for)
	var height := ceili(float(size.y) / BANDS)
	if gap > 0.02:  # big jump: all at once
		_computed_for = light
		_next_band = BANDS
		_compute(0, size.y)
	elif _next_band < BANDS:
		_compute(_next_band * height, height)
		_next_band += 1
	elif gap > 0.0016:
		_computed_for = light
		_next_band = 0


func _compute(top: int, height: int) -> void:
	_band.position = Vector2(0, top)
	_band.size = Vector2(size.x, height)
	(_band.material as ShaderMaterial).set_shader_parameter("sun_direction", _computed_for)
	render_target_update_mode = UPDATE_ONCE
