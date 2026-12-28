extends SceneTree
## What every test shares: opening the game, waiting for it, noting the checks, taking pictures, and leaving with an
## exit code that says whether all went well.
##
## A test extends this script and writes run(). It is read before the autoloads (Settings, Packs) exist: a script of the
## game that needs them can only be loaded from inside a function, with load(). This is also why the variables that hold
## parts of the game are loosely typed.

const Gestures := preload("res://tests/support/gestures.gd")
const ScriptErrors := preload("res://tests/support/script_errors.gd")
const STEPS_PER_SECOND := 120  ## of the physics, see project.godot
const STEP := 1.0 / STEPS_PER_SECOND  ## (s)
const PATIENCE := 90.0  ## longest wait for the scenery, in real time (s)
const MOST_FAILURES := 100  ## the highest exit code used: from 124 on, they belong to the shell

var arguments := OS.get_cmdline_user_args()
var gestures := Gestures.new(self)
var settings: Node
var world: Node3D
var failures := 0
var folder := ""  ## where the pictures go; empty: none are taken
var _pictures := 0
var _script_errors := ScriptErrors.new()


func _initialize() -> void:
	OS.add_logger(_script_errors)
	settings = root.get_node("Settings")
	_play.call_deferred()  # the autoloads are only ready after this function


func _play() -> void:
	await run()
	await finish()


## The test itself, to be written by each script.
func run() -> void:
	await process_frame


## An argument of the command line, or this value if it was not given.
func argument(index: int, otherwise: String) -> String:
	return arguments[index] if arguments.size() > index else otherwise


## The folder given for the pictures; "-" or nothing: none are taken.
func picture_folder(index := 0) -> String:
	return argument(index, "").trim_prefix("-")


# ------------------------------------------------------------------ results

func verify(what: String, good: bool) -> void:
	print("  ok     " if good else "  FAILED  ", what)
	failures += int(not good)


## An error in a script, here or in the game, counts as a failure: it skips whatever should have followed.
func finish() -> void:
	OS.remove_logger(_script_errors)
	failures += _script_errors.count()
	var title: String = get_script().resource_path.get_file().get_basename().replace("_", " ").to_upper()
	print("%s: %s" % [title, "all good" if failures == 0 else "%d failure(s)" % failures])
	await _silence()
	quit(mini(failures, MOST_FAILURES))


## The mixer, a thread of its own, only lets go of a sound a little after it stops: leaving at once, the engine complains.
func _silence() -> void:
	paused = true
	for player: Node in root.find_children("*", "AudioStreamPlayer", true, false) + root.find_children("*", "AudioStreamPlayer3D", true, false):
		player.stop()
	await process_frame
	OS.delay_msec(100)
	await process_frame


func has_window() -> bool:
	return DisplayServer.get_name() != "headless"


## Saves what the screen shows, if there is a window and a folder. The pictures are numbered in the order they are taken.
func photo(title: String) -> void:
	await frames(4)
	_pictures += 1
	save_picture("%02d_%s" % [_pictures, title])


func save_picture(title: String) -> void:
	if has_window() and folder != "":
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [folder, title], 0.92)


# ------------------------------------------------------------------ the game

## Opens the game at this place of the route, with the home screen or already on the road.
func open_world(km: float, at_home := false) -> void:
	world = load("res://src/world/world.tscn").instantiate()
	world.start_km = km
	world.home = at_home
	root.add_child(world)


## The point of the centre line at this kilometre.
func point_at(km: float) -> int:
	return roundi(km * 1000.0 / float(world.route.step))


## A button of the open page of the menu, by what is written on it.
func button_saying(text: String) -> Button:
	var buttons: Array = world.menu.page.find_children("*", "Button", true, false)
	return buttons[buttons.find_custom(func(button: Button) -> bool: return button.text == text)]


# ------------------------------------------------------------------ time

func frames(count: int) -> void:
	for i in count:
		await process_frame


## Physics steps: game time, whatever the frame rate.
func steps(count: int) -> void:
	for i in count:
		await physics_frame


## Of game time, even while the game is paused.
func seconds(duration: float) -> void:
	await steps(roundi(duration * STEPS_PER_SECOND))


## Waits until something happens in the game; false if it takes longer than this (s of game time).
func happens_within(duration: float, condition: Callable) -> bool:
	var end := Engine.get_physics_frames() + int(duration * STEPS_PER_SECOND)
	while Engine.get_physics_frames() < end:
		if condition.call():
			return true
		await process_frame
	return false


## Waits for the threads that load the scenery; false if it takes longer than this (s of real time).
func loads_within(duration: float, condition: Callable) -> bool:
	var end := Time.get_ticks_msec() + duration * 1000.0
	while not condition.call():
		if Time.get_ticks_msec() > end:
			return false
		OS.delay_msec(2)  # without a window, the game runs faster than real time
		await process_frame
	return true


## Waits until all the scenery is there and the loading screen gone.
func wait_for_scenery() -> void:
	var ready := func() -> bool: return world.at_rest() and not world.menu.loading.visible
	if not await loads_within(PATIENCE, ready):
		verify("the scenery is loading", false)


## Waits until the cars have ground under them: sooner than the whole scenery, and enough to drive.
func wait_for_ground() -> void:
	var ready := func() -> bool: return not world.still() and world.players.all(world.ground_ready)
	if not await loads_within(PATIENCE, ready):
		verify("the ground is loading", false)


## To be called while driving fast: without a window, the game would outrun the threads that load the scenery.
func let_scenery_load() -> void:
	if not has_window() and (world.scenery.pending() > 5 or not world.players.all(world.ground_ready)):
		OS.delay_msec(3)
