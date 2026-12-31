extends "res://tests/support/game_test.gd"
## How long the pictures take: where the route is heavy, and where a drive stutters. Needs a window, and nothing else running.
## GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 Godot --audio-driver Dummy --path godot --resolution 1280x720 --script res://tests/fluidity.gd -- places 2.5,8,18…
## GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 Godot … --script res://tests/fluidity.gd -- drive KM SECONDS [KM/H]
## After these, settings of the game to change: shadows=0 smoothing=1…
##
## The places are drawn again and again without showing the result: a screen that shows 120 pictures per second makes everything wait.

const LATE := 12.0  ## a picture that takes longer than this is told one by one (ms)
const TOLD := 25  ## at most

var _whole := Vector2(3024, 1964)  ## dots drawn, whatever the size of the window
var _screen: RID
var _marks := {start = 0, draw = 0, drawn = 0}  ## moments of the picture under way (µs)


func run() -> void:
	if not has_window():
		print("This test needs a window.")
		return
	_screen = root.get_viewport_rid()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)  # a hidden window is not drawn
	RenderingServer.viewport_set_measure_render_time(_screen, true)
	RenderingServer.frame_pre_draw.connect(func() -> void: _marks.draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _marks.drawn = Time.get_ticks_usec())
	if OS.has_environment("SCREEN"):  # another screen, as 2560x1600
		var size := OS.get_environment("SCREEN").split("x")
		_whole = Vector2(float(size[0]), float(size[1]))
	if argument(0, "places") == "drive":
		await _drive(float(argument(1, "95")), float(argument(2, "40")), float(argument(3, "110")))
	else:
		await _look_at_places(Array(argument(1, "2.5").split(",")).map(func(km: String) -> float: return float(km)))


func _prepare_picture() -> void:
	for a in arguments:
		var parts := a.split("=")
		if parts.size() == 2 and settings.value(parts[0]) != type_convert(str_to_var(parts[1]), typeof(settings.value(parts[0]))):
			settings.adjust(parts[0], type_convert(str_to_var(parts[1]), typeof(settings.value(parts[0]))))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.msaa_3d = settings.SMOOTHINGS[settings.value("smoothing")][1]
	var shadows: Array = settings.SHADOWS[settings.value("shadows")]
	RenderingServer.directional_shadow_atlas_set_size(shadows[1], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(shadows[3])
	var game_window: Variant = load("res://src/settings/game_window.gd")
	root.mesh_lod_threshold = game_window.smallest_detail(_whole.x) * root.size.x / _whole.x
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = sqrt(_whole.x * _whole.y / (float(root.size.x) * root.size.y)) * float(settings.value("sharpness"))


# ------------------------------------------------------------------ places

func _look_at_places(places: Array) -> void:
	open_world(places[0])
	world.car.keyboard = false
	_prepare_picture()
	for km: float in places:
		world.placement.go_to(km)
		await wait_for_scenery()
		_prepare_picture()
		await frames(30)
		var card: Array[float] = []
		var processor: Array[float] = []
		_draw(500, [], [])
		var each := _draw(700, card, processor)
		var scripts: Array[float] = []
		for i in 40:
			await process_frame
			var start := Time.get_ticks_usec()
			await RenderingServer.frame_pre_draw
			scripts.append((Time.get_ticks_usec() - start) / 1000.0)
		print("km %6.1f  picture %5.1f ms  card %5.1f  processor: drawing %4.1f, scripts %4.1f  %5d calls  %5.2f M triangles" % [
			km, each, _share(card, 0.5), _share(processor, 0.5), _share(scripts, 0.5),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])


## Draws for this long (ms); returns the time that each picture takes when they follow one another.
func _draw(duration: int, card: Array[float], processor: Array[float]) -> float:
	var start := Time.get_ticks_usec()
	var count := 0
	while Time.get_ticks_usec() - start < duration * 1000:
		RenderingServer.force_draw(false)
		count += 1
		card.append(RenderingServer.viewport_get_measured_render_time_gpu(_screen))
		processor.append(RenderingServer.viewport_get_measured_render_time_cpu(_screen) + RenderingServer.get_frame_setup_time_cpu())
	return (Time.get_ticks_usec() - start) / 1000.0 / count


static func _share(times: Array, share: float) -> float:
	var sorted := times.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)]


# ------------------------------------------------------------------ a drive

func _drive(km: float, duration: float, speed: float) -> void:
	open_world(km)
	settings.adjust("assisted", true)
	await wait_for_scenery()
	_prepare_picture()
	Input.action_press("accelerate")
	var pictures: Array[Dictionary] = []
	var before := _state()
	var opening := Time.get_ticks_msec() + 3000
	await process_frame
	while Time.get_ticks_msec() < opening + int(duration * 1000.0):
		_marks.start = Time.get_ticks_usec()
		var driver: Variant = world.car.assisted
		driver.top_speed = speed / 3.6
		driver.share = 0.62
		await process_frame
		var now := Time.get_ticks_usec()
		var after := _state()
		if Time.get_ticks_msec() > opening:
			pictures.append({
				t = (now - _marks.start) / 1000.0, scripts = (_marks.draw - _marks.start) / 1000.0, drawing = (_marks.drawn - _marks.draw) / 1000.0,
				rest = (now - _marks.drawn) / 1000.0, card = RenderingServer.viewport_get_measured_render_time_gpu(_screen),
				km = world.players[0].index * float(world.route.step) / 1000.0, what = _changes(before, after)})
		before = after
	Input.action_release("accelerate")
	_report(pictures)


func _state() -> Dictionary:
	var scenery: Node = world.scenery
	var waiting := 0
	for c: Vector2i in scenery._bodies:
		waiting += scenery._bodies[c].size()
	var pipelines := 0.0
	for kind: Performance.Monitor in [
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_MESH]:
		pipelines += Performance.get_monitor(kind)
	return {
		tiles = scenery.tiles.size(), layers = scenery._layers.size(), bodies = waiting, near = scenery._near.size(), offset = world.offset,
		reading = scenery._reading.size(), dressing = scenery._dressing.size(), tasks = scenery._layer_tasks.size(), pipelines = pipelines}


static func _changes(a: Dictionary, b: Dictionary) -> String:
	var said := PackedStringArray()
	for key: String in a:
		if a[key] != b[key]:
			said.append("%s %s" % [key, "moved" if b[key] is Vector3 else "%+d" % (b[key] - a[key])])
	return ", ".join(said)


func _report(pictures: Array[Dictionary]) -> void:
	var times := pictures.map(func(p: Dictionary) -> float: return p.t)
	var over := PackedStringArray()
	for limit: float in [8.5, 12.0, 16.7, 25.0, 33.0]:
		over.append("over %.1f ms: %d" % [limit, times.filter(func(t: float) -> bool: return t > limit).size()])
	print("DRIVE from km %.1f to %.1f: %d pictures; half under %.1f ms, 99 %% under %.1f, 99.9 %% under %.1f, longest %.1f" % [
		pictures[0].km, pictures[-1].km, times.size(), _share(times, 0.5), _share(times, 0.99), _share(times, 0.999), times.max()])
	for part: String in ["scripts", "drawing", "rest", "card"]:
		var own := pictures.map(func(p: Dictionary) -> float: return p[part])
		print("   %-8s half under %5.2f ms, 99 %% under %5.2f, 99.9 %% under %5.2f, longest %5.1f" % [
			part, _share(own, 0.5), _share(own, 0.99), _share(own, 0.999), own.max()])
	print("   ", ", ".join(over))
	var late := pictures.filter(func(p: Dictionary) -> bool: return p.t > LATE)
	late.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t > b.t)
	for p: Dictionary in late.slice(0, TOLD):
		print("   km %6.2f %5.1f ms: scripts %5.1f, drawing %5.1f, rest %5.1f, card %5.1f | %s" % [p.km, p.t, p.scripts, p.drawing, p.rest, p.card, p.what])
