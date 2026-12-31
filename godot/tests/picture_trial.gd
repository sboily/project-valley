extends "res://tests/support/game_test.gd"
## The settings of the picture chosen behind the loading screen: a fast computer keeps them, a slow one goes down step by step, and nothing the
## player has lowered goes up again. Only the decisions are checked here: without a screen there is nothing to time.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --script res://tests/picture_trial.gd

const LONGEST := 30.0  ## for one trial (s)
const START := 80.88  ## a place where a journey begins (km)

var _script: GDScript


func run() -> void:
	_script = load("res://src/settings/picture_trial.gd")
	open_world(START)
	await wait_for_scenery()
	_check_the_steps()
	await _keep_the_settings_of_a_fast_computer()
	await _lower_those_of_a_slow_one()
	await _leave_what_the_player_has_lowered()
	await _start_again_from_the_menu()


func _picture() -> Dictionary:
	var picture := {}
	for key: String in _script.STEPS[-1]:
		picture[key] = settings.value(key)
	return picture


func _usual() -> Dictionary:
	var picture := {}
	for key: String in _script.STEPS[-1]:
		picture[key] = settings.VALUES[key]
	return picture


func _put(picture: Dictionary) -> void:
	for key: String in picture:
		settings.adjust(key, picture[key])


func _check_the_steps() -> void:
	var before := _usual()
	var goes_down := true
	for step: Dictionary in _script.STEPS:
		for key: String in before:
			goes_down = goes_down and step.get(key, settings.VALUES[key]) <= before[key]
			before[key] = step.get(key, settings.VALUES[key])
	verify("no step gives back what an earlier one has taken", goes_down)


## The trial, for a computer that is always (INF) or never (0) fast enough.
func _try(enough: float) -> RefCounted:
	var trial: RefCounted = _script.new(world)
	trial.enough = enough
	world.menu.loading.trial = trial
	world.menu.loading.cover()
	verify("the loading screen covers it", world.menu.loading.active and paused)
	await loads_within(LONGEST, func() -> bool: return not world.menu.loading.active)
	verify("it ends, and the game goes on", world.menu.loading.trial == null and not world.menu.loading.active)
	return trial


func _keep_the_settings_of_a_fast_computer() -> void:
	_put(_usual())
	var trial: RefCounted = await _try(INF)
	verify("one step is enough for a fast computer: %s" % [trial.costs], trial.costs.size() == 1 and _picture() == _usual())


func _lower_those_of_a_slow_one() -> void:
	_put(_usual())
	var trial: RefCounted = await _try(0.0)
	verify("a slow one goes down to the last step: %s" % [_picture()], trial.costs.size() == _script.STEPS.size() and _picture() == _script.STEPS[-1])
	verify("the picture is drawn with these settings again", is_equal_approx(root.scaling_3d_scale, settings.value("sharpness")))


func _leave_what_the_player_has_lowered() -> void:
	_put(_usual())
	_put({shadows = 0, sharpness = 0.6})
	var trial: RefCounted = await _try(INF)
	verify("what was lowered by hand stays so", trial.costs.size() == 1 and settings.value("shadows") == 0 and settings.value("sharpness") == 0.6)


## The button of Settings > Display.
func _start_again_from_the_menu() -> void:
	_put(_script.STEPS[-1])
	world.menu.open("pause")
	world.menu.show_settings("Display")
	await frames(3)
	var button: Button = world.menu.find_child("adjust", true, false)
	verify("the page has its button", button != null)
	button.pressed.emit()
	verify("it starts from the usual settings", _picture() == _usual())
	world.menu.loading.trial.enough = INF
	await loads_within(LONGEST, func() -> bool: return not world.menu.loading.active)
	await frames(3)
	verify("then comes back to the page", world.menu.page_name == "settings" and world.menu.find_child("adjust", true, false) != null)
	verify("with the settings it has found", _picture() == _usual())
