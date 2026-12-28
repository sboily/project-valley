extends RefCounted
## How long each frame takes. Only means something with a window, and without --fixed-fps.

var counting := false  ## to be switched on once the scenery is there
var _durations: Array[float] = []  ## (ms)
var _last := 0


func _init(test: SceneTree) -> void:
	test.process_frame.connect(_note)


func _note() -> void:
	var now := Time.get_ticks_usec()
	if counting and _last > 0:
		_durations.append((now - _last) / 1000.0)
	_last = now


func summary() -> String:
	if _durations.is_empty():
		return "no frame measured"
	var sorted := _durations.duplicate()
	sorted.sort()
	var count := sorted.size()
	var total: float = sorted.reduce(func(sum: float, duration: float) -> float: return sum + duration, 0.0)
	return "%d frames: %.0f per second, median %.1f ms, 1 %% above %.1f ms, 0.1 %% above %.1f ms, worst %.1f ms" % [
		count, 1000.0 * count / total, sorted[count / 2], sorted[count * 99 / 100], sorted[count * 999 / 1000], sorted[-1]]
