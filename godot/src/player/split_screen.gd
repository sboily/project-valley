class_name SplitScreen
extends CanvasLayer
## Split screen: two pictures of the same world, side by side or one above the other.
##
## Each player's camera (camera.gd) lives in the world, as when playing alone. Here, one camera per half of the screen
## copies it just before drawing. A player's display and messages are drawn in their half.

const STROKE := 4.0  ## thickness of the divider (interface units)
const SMALL := 0.8  ## size of the texts in one half, compared with full screen
const LOOK_DOWN := -1.0  ## in the driver's seat, in a picture taller than wide: look slightly down (degrees), to show the road rather than the roof
enum {SIDE_BY_SIDE, TOP_AND_BOTTOM}

var _world: World
var views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _images: Array[TextureRect] = []


func install(world: World) -> void:
	_world = world
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100  # after the players' cameras
	var background := ColorRect.new()
	background.color = Color("15171a")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	for j in world.players:
		var v := SubViewport.new()
		v.name = "View%d" % (j.seat + 1)
		v.size_2d_override_stretch = true
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		v.audio_listener_enable_3d = j.seat > 0  # player 1 listens through the main screen
		add_child(v)
		views.append(v)
		var c := Camera3D.new()
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		c.far = j.camera.far
		c.environment = j.ambience if j.seat > 0 else null
		v.add_child(c)
		_cameras.append(c)
		var t := TextureRect.new()
		t.texture = v.get_texture()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_images.append(t)
		j.hud.reparent(v, false)
		j.camera.caption.reparent(v, false)
		j.camera.caption.offset.y = -96.0  # above the speed and the place, which take the full width here
	get_viewport().disable_3d = true
	get_viewport().size_changed.connect(tune)
	Settings.change.connect(tune)
	tune()


## End of split screen: what belongs to player 1 goes back to its place.
func take_down() -> void:
	var j := _world.players[0]
	j.hud.reparent(_world, false)
	j.camera.caption.reparent(j.camera, false)
	j.camera.caption.offset.y = 0.0
	get_viewport().disable_3d = false
	process_mode = Node.PROCESS_MODE_DISABLED
	queue_free()


## Size of the two pictures and quality of the drawing, the same as for the whole screen.
func tune() -> void:
	var screen := get_viewport()
	var area := screen.get_visible_rect().size
	var sharpness := Vector2(get_window().size) / area  # screen pixels per interface unit
	var stacked: bool = int(Settings.value("split")) == TOP_AND_BOTTOM
	for i in 2:
		var r := Rect2(Vector2.ZERO, area)
		var axis := Vector2.AXIS_Y if stacked else Vector2.AXIS_X
		r.size[axis] = (area[axis] - STROKE) / 2.0
		r.position[axis] = i * (r.size[axis] + STROKE)
		_images[i].position = r.position
		_images[i].size = r.size
		var v := views[i]
		v.size = Vector2i((r.size * sharpness).round()).max(Vector2i(16, 16))
		v.size_2d_override = Vector2i((r.size / SMALL).round())
		v.msaa_3d = screen.msaa_3d
		v.scaling_3d_mode = screen.scaling_3d_mode
		v.scaling_3d_scale = screen.scaling_3d_scale
		v.anisotropic_filtering_level = screen.anisotropic_filtering_level
		v.mesh_lod_threshold = screen.mesh_lod_threshold
		v.positional_shadow_atlas_size = screen.positional_shadow_atlas_size
		v.positional_shadow_atlas_16_bits = screen.positional_shadow_atlas_16_bits
		for q in 4:
			v.set_positional_shadow_atlas_quadrant_subdiv(q, screen.get_positional_shadow_atlas_quadrant_subdiv(q))


func _process(_delta: float) -> void:
	for i in 2:
		var source := _world.players[i].camera
		var c := _cameras[i]
		c.global_transform = source.global_transform
		c.near = source.near
		c.cull_mask = source.cull_mask
		var shape := views[i].size.aspect()
		c.fov = _open(source.fov, shape)
		if shape < 1.4 and _world.players[i].in_cabin():  # tall picture
			c.rotate_object_local(Vector3.RIGHT, deg_to_rad(LOOK_DOWN))


## Half a screen does not have the shape of a whole one: the vertical field of view widens when it is tall, and narrows
## when it is flat.
func _open(angle: float, shape: float) -> float:
	var k := pow(16.0 / 9.0 / shape, 0.32 if shape < 1.5 else 0.55)
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(angle) * 0.5) * k)), 20.0, 100.0)
