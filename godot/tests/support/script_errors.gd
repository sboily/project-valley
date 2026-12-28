extends Logger
## Counts the errors of the scripts. The engine prints them and carries on: the function stops there, the checks that
## should have followed are skipped, and nothing else would tell.

var _count := 0
var _lock := Mutex.new()  # they may come from any thread


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int,
		_script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_SCRIPT:
		_lock.lock()
		_count += 1
		_lock.unlock()


func count() -> int:
	_lock.lock()
	var found := _count
	_lock.unlock()
	return found
