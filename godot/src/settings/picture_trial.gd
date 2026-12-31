class_name PictureTrial
extends RefCounted
## Finds what this computer can draw in time, for 60 pictures per second at full screen all along the route: the landscape is drawn behind the
## loading screen and timed. As long as it takes too long, the settings of the picture go down one step; they never go up.
##
## Two clocks, both of which may only err on the slow side, so that the faster one is right. The time that the graphics card announces grows when
## it begins a picture before the last one is finished; the time between two pictures, when the processor is late. The pictures follow one
## another without waiting for the screen, for a card slows down by itself when it has little to do.

## The settings change by change, from what is missed least to what is missed most.
const STEPS: Array[Dictionary] = [
	{}, {smoothing = 1}, {smoothing = 1, shadows = 0}, {smoothing = 1, shadows = 0, grass = 1, distance = 0, sharpness = 0.75},
	{smoothing = 0, shadows = 0, grass = 0, distance = 0, sharpness = 0.6},
]
## Time that a picture may take where a journey starts (ms). The heaviest places of the route take half as much again: there, 60 pictures per
## second leave 16.7 ms.
const ENOUGH := 11.0
const WARMING := 700  ## time left to the new settings and to the graphics card to get up to speed (ms)
const MEASURING := 900  ## (ms)
const LONGEST := 25000  ## for the whole trial (ms)

var enough := ENOUGH
var step := 0
var costs: Array[float] = []  ## what each step took (ms)
var _world: World
var _works: Array[float] = []  ## announced by the graphics card, picture by picture (ms); empty if it does not tell
var _intervals: Array[float] = []  ## between two pictures (ms)
var _started := 0
var _since := 0  ## beginning of this step (ms)
var _last := 0  ## picture (microseconds)


func _init(world: World) -> void:
	_world = world


## From 0 to 1.
func progress() -> float:
	return (step + clampf(float(Time.get_ticks_msec() - _since) / (WARMING + MEASURING), 0.0, 1.0)) / STEPS.size()


## To be called at every picture; true once it is over.
func advance() -> bool:
	var now := Time.get_ticks_msec()
	if _started == 0:
		_started = now
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(_screen(), true)
		_begin_step()
	if not _world.at_rest() and not _expired():
		_since = now
	if now - _since > WARMING:
		_time_this_picture()
	_last = Time.get_ticks_usec()
	if now - _since < WARMING + MEASURING or _intervals.is_empty():
		return false
	costs.append(_cost())
	if costs[-1] > enough and not _expired() and _go_down():
		return false
	_put_back()
	return true


func _time_this_picture() -> void:
	_intervals.append((Time.get_ticks_usec() - _last) / 1000.0)
	var work := RenderingServer.viewport_get_measured_render_time_gpu(_screen())
	if work > 0.0:
		_works.append(work)


## What a picture takes with the settings of this step (ms).
func _cost() -> float:
	var interval := _middle(_intervals)
	return interval if _works.is_empty() else minf(interval, _middle(_works))


func _middle(times: Array[float]) -> float:
	times.sort()
	return times[times.size() / 2]


func _screen() -> RID:
	return _world.get_tree().root.get_viewport_rid()


func _expired() -> bool:
	return Time.get_ticks_msec() - _started > LONGEST


func _begin_step() -> void:
	_since = Time.get_ticks_msec()
	_works.clear()
	_intervals.clear()
	_fill_the_screen()


## The next step that changes something; false if there is none.
func _go_down() -> bool:
	while step < STEPS.size() - 1:
		step += 1
		var lower := STEPS[step].keys().filter(func(key: String) -> bool: return Settings.value(key) > STEPS[step][key])
		for key: String in lower:
			Settings.adjust(key, STEPS[step][key])
		if not lower.is_empty():
			_begin_step()
			return true
	return false


## Draws as many dots as at full screen, even in a small window: the player may enlarge it later.
func _fill_the_screen() -> void:
	var window := _world.get_tree().root
	var whole := DisplayServer.screen_get_size(window.current_screen)
	var share := sqrt(float(whole.x) * whole.y / maxf(float(window.size.x) * window.size.y, 1.0))
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale = clampf(share, 1.0, 4.0) * float(Settings.value("sharpness"))
	window.mesh_lod_threshold = GameWindow.smallest_detail(whole.x) * window.size.x / maxf(whole.x, 1.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # changing a setting has put it back


func _put_back() -> void:
	RenderingServer.viewport_set_measure_render_time(_screen(), false)
	_world.get_tree().root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_world.get_tree().root.scaling_3d_scale = Settings.value("sharpness")
	_world.get_tree().root.mesh_lod_threshold = GameWindow.smallest_detail(_world.get_tree().root.size.x)
	Settings.window.apply_picture()
	print("Picture: %s ms, step %d of %d" % [costs.map(func(cost: float) -> String: return "%.1f" % cost), step + 1, STEPS.size()])
