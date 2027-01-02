extends "res://tests/support/game_test.gd"
## What the game makes of its saved files when they are damaged, or come from another version. Only a temporary folder is
## written to, never the settings of the player.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --script res://tests/saved_settings.gd


func run() -> void:
	folder = OS.get_cache_dir().path_join("project-valley-settings-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	_keep_what_makes_sense()
	_replace_what_does_not()
	_check_the_weather()
	_check_the_opponents()
	_check_the_position()
	_check_the_sections()
	_write_whole_files()
	_forget_unknown_races()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _usual(setting: String) -> Variant:
	return settings.VALUES[setting]


func _keep_what_makes_sense() -> void:
	verify("every usual value is accepted", settings.VALUES.keys().all(func(setting: String) -> bool:
		return settings._sound(setting, _usual(setting)) == _usual(setting)))
	verify("a known car is kept", settings._sound("car", "truck") == "truck")
	verify("a whole number serves as a decimal one", settings._sound("wheel_force", 1) is float)


func _replace_what_does_not() -> void:
	verify("the last choice of a list is kept, the next one is not",
		settings._sound("season", settings.SEASONS.size() - 1) == settings.SEASONS.size() - 1
		and settings._sound("season", settings.SEASONS.size()) == _usual("season") and settings._sound("season", -1) == _usual("season"))
	verify("a car that no longer exists", settings._sound("car", "tractor") == _usual("car"))
	verify("words instead of a number", settings._sound("traffic", "many") == _usual("traffic"))
	verify("a number plate loses what cannot be written on it", settings._sound("plate", "<zz>-007 é") == "ZZ-007 ")
	verify("an empty one", settings._sound("plate", " é ") == _usual("plate"))
	verify("a department that does not exist", settings._sound("department2", "99") == _usual("department2"))


func _check_the_weather() -> void:
	var file := ConfigFile.new()
	verify("no weather was saved: the usual one", settings._saved_weather(file) == _usual("weather"))
	file.set_value("settings", "clouds", 0)
	verify("a clear sky, chosen before there was rain, stays clear", settings._saved_weather(file) == 0)
	file.set_value("settings", "weather", 4)
	verify("a saved weather comes back", settings._saved_weather(file) == 4)


func _check_the_opponents() -> void:
	var file := ConfigFile.new()
	verify("no pace of the opponents was saved: the usual one", settings._saved_pace(file) == _usual("opponents_pace"))
	file.set_value("settings", "opponents_wait", true)
	verify("opponents who waited for the player still do", settings._saved_pace(file) == 1)
	file.set_value("settings", "opponents_pace", 2)
	verify("the new choice comes first", settings._saved_pace(file) == 2)
	file.set_value("settings", "opponents_pace", 7)
	verify("one that does not exist", settings._saved_pace(file) == _usual("opponents_pace"))


func _check_the_position() -> void:
	var here := [Vector3.ONE, Vector3.FORWARD, 3.0, "La Grave"]
	verify("the last position is kept", settings._sound_position(here) == here)
	var damaged: Array = [[], [Vector3.ONE], "La Grave", [Vector3.ONE, 2.0, 3.0, "La Grave"]]
	verify("an incomplete one is not", damaged.all(func(position: Variant) -> bool: return settings._sound_position(position).is_empty()))


func _check_the_sections() -> void:
	var file := ConfigFile.new()
	file.set_value("game", "tanks", {truck = 12.0})
	file.set_value("races", "points", "none")
	verify("the tanks are read", settings._dictionary(file, "game", "tanks") == {truck = 12.0})
	verify("damaged or missing standings start again from nothing",
		settings._dictionary(file, "races", "points").is_empty() and settings._dictionary(file, "races", "records").is_empty())


func _write_whole_files() -> void:
	var path := folder.path_join("file.cfg")
	verify("a file is written, then replaced", SafeFile.write(path, "first") and SafeFile.write(path, "second")
		and FileAccess.get_file_as_string(path) == "second")
	verify("nothing else is left behind", DirAccess.get_files_at(folder) == PackedStringArray(["file.cfg"]))
	verify("a folder that does not exist: refused, without a crash", not SafeFile.write(folder.path_join("nowhere/file.cfg"), "third"))
	var reader := Thread.new()
	reader.start(_read_slowly.bind(path))
	OS.delay_msec(30)
	verify("another program reads the file, which Windows then protects: replaced all the same",
		SafeFile.write(path, "fourth") and FileAccess.get_file_as_string(path) == "fourth")
	reader.wait_to_finish()


func _read_slowly(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	OS.delay_msec(120)
	file.close()


func _forget_unknown_races() -> void:
	settings._values.merge({race_id = "moon", level = 12, opponents = 40}, true)
	load("res://src/race/courses.gd").forget_unknown_choices()
	verify("a race, a level, a number of opponents that no longer exist",
		["race_id", "level", "opponents"].all(func(setting: String) -> bool: return settings.value(setting) == _usual(setting)))
