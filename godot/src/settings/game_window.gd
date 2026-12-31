class_name GameWindow
extends Node
## The window and the picture: full screen, vertical sync, sharpness, smoothing of the edges, shadow map.
## Tests (GAME_TEST) and runs without a screen leave the window alone.

const TIME_TO_GROW := 1.0  ## for the window to finish changing size (s)
const LARGE_SCREEN := 3024.0  ## width for which Settings.DISTANCES gives the size of the details (dots)

var _left_alone := DisplayServer.get_name() == "headless" or OS.has_environment("GAME_TEST")


## The green button of the window, or a system shortcut, changes the setting too: the game keeps what the player chose,
## and opens that way next time.
func _ready() -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = TIME_TO_GROW
	add_child(timer)
	get_tree().root.size_changed.connect(timer.start)
	timer.timeout.connect(_settle)


## F11, Alt + Enter, or Ctrl + Cmd + F on a Mac.
static func is_full_screen_shortcut(e: InputEvent) -> bool:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return false
	return e.keycode == KEY_F11 or e.keycode in [KEY_ENTER, KEY_KP_ENTER] and e.alt_pressed or e.keycode == KEY_F and e.ctrl_pressed and e.meta_pressed


## The window has finished changing size.
func _settle() -> void:
	adopt(DisplayServer.window_get_mode())
	if not _left_alone:
		get_viewport().mesh_lod_threshold = smallest_detail(get_tree().root.size.x)


## Size of what distant objects may lose, in a picture of this width (dots): never less than one, nothing smaller shows.
static func smallest_detail(width: float) -> float:
	return maxf(1.0, Settings.DISTANCES[Settings.value("distance")][3] * width / LARGE_SCREEN)


func toggle_full_screen() -> void:
	Settings.adjust("full_screen", not Settings.value("full_screen"))


## Takes the window as the system has left it.
func adopt(mode: DisplayServer.WindowMode) -> void:
	var full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN
	if mode != DisplayServer.WINDOW_MODE_MINIMIZED and full != Settings.value("full_screen"):
		Settings.note("full_screen", full)
		Settings.change.emit()


func apply_size() -> void:
	if _left_alone:
		return
	var full: bool = Settings.value("full_screen")
	if full != (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func apply_picture() -> void:
	if _left_alone:
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Settings.value("vsync") else DisplayServer.VSYNC_DISABLED)
	var sharpness := float(Settings.value("sharpness"))
	get_viewport().scaling_3d_scale = sharpness
	get_viewport().msaa_3d = Settings.SMOOTHINGS[Settings.value("smoothing")][1]
	get_viewport().mesh_lod_threshold = smallest_detail(get_tree().root.size.x)
	# picture computed smaller than the screen: enlarged sharply by the graphics card (MetalFX on a Mac, FSR elsewhere)
	# instead of being blurred
	var card := RenderingServer.get_rendering_device()  # null with OpenGL
	var metal := card != null and card.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL)
	var enlarge := Viewport.SCALING_3D_MODE_METALFX_SPATIAL if metal else Viewport.SCALING_3D_MODE_FSR
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if sharpness >= 1.0 else enlarge
	var shadows: Array = Settings.SHADOWS[Settings.value("shadows")]
	RenderingServer.directional_shadow_atlas_set_size(shadows[1], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(shadows[3])
