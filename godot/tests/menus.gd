extends "res://tests/support/game_test.gd"
## Goes through the menus as a player would (keyboard, then simulated gamepad) and takes a screenshot of each page:
## GAME_TEST=1 Godot --path godot --resolution 1280x720 --script res://tests/menus.gd -- FOLDER
## GAME_TEST keeps the player's settings from being read or changed.

const STATION := 48030.0  ## where the station of Le Bourg-d'Oisans is along the route (m)
const START := 8318  ## point of the route chosen on the map
const ON_MAP := Vector2(700, 300)  ## where the map is clicked

var menu: Node
var day_cycle: Node


func run() -> void:
	folder = picture_folder()
	open_world(0.05, true)
	menu = world.menu
	day_cycle = world.day_cycle
	await frames(5)
	await wait_for_scenery()
	await photo("home")
	verify("home screen open, game paused", menu.is_open and paused)
	_check_the_car_is_down()
	await _open_shortcuts()
	await _announce_a_new_version()
	await _offer_the_updates_first()
	await _offer_the_stations_of_the_radio()
	await _open_the_map()
	await _choose_a_start()
	await _drive_with_the_keyboard()
	await _change_the_controls()
	await _change_how_the_car_drives()
	await _change_display_and_sound()
	await _change_the_time()
	await _go_through_the_seasons()
	await _choose_a_car()
	await _return_with_the_gamepad()
	await _drive_with_the_gamepad()
	await _start_from_the_map_with_the_gamepad()


## Behind the home screen, the car stands on its wheels: it is let go a little above the road, then the game is paused.
func _check_the_car_is_down() -> void:
	var compressed: int = world.car.running_gear.wheels.filter(func(wheel: Variant) -> bool: return wheel.contact).size()
	verify("the car is on the road, brakes free: %d wheels touch it" % compressed, compressed == 4 and not world.car.retained)
	verify("the sound is back", not AudioServer.is_bus_mute(0))


## The right arrow leads from the main action to the logbook, the garage and the weather.
func _open_shortcuts() -> void:
	for key: String in ["logbook", "garage", "weather"]:
		await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT)
		verify("gamepad reaches " + key, root.gui_get_focus_owner().name == key)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("up reaches the full screen button", root.gui_get_focus_owner().name == "full_screen")
	await gestures.tap_button(JOY_BUTTON_DPAD_DOWN)
	await gestures.tap_button(JOY_BUTTON_A)
	verify("the weather shortcut opens the sky", menu.page.find_child("sky_band", true, false) != null)
	await gestures.tap_button(JOY_BUTTON_B)
	var garage: Button = menu.page.find_child("garage", true, false)
	await gestures.click(garage.get_global_rect().get_center())
	verify("a click on the car opens the garage", menu.page.find_child("car_concept", true, false) != null)
	await gestures.tap_key(KEY_ESCAPE)


func _announce_a_new_version() -> void:
	var packs := root.get_node("Packs")
	var button: Button = menu.page.find_child("update", true, false)
	verify("no newer version: nothing is said", not button.visible)
	verify("version shown on the home screen: %s" % _version_shown(), _version_shown() == "Version " + ProgramVersion.current())
	var version: Label = menu.page.find_child("version", true, false)
	var screen := root.get_visible_rect()
	verify("version at the bottom right", version.global_position.x > screen.size.x * 0.75 and version.global_position.y > screen.size.y * 0.9)
	verify("no credits over the road", not _shows_credits())
	packs.program = "99.0.0"
	packs.change.emit()
	verify("a newer version is announced: %s" % button.text, button.is_visible_in_tree() and "99.0.0" in button.text)
	await photo("home_new_version")
	menu.show_settings("Sound")
	await frames(2)
	await gestures.tap_key(KEY_RIGHT)
	verify("About follows Sound", root.gui_get_focus_owner().name == "tab_about")
	await gestures.tap_key(KEY_ENTER)
	verify("About shows the credits and the installed version", _shows_credits() and _version_shown() == "Version " + ProgramVersion.current())
	button = menu.page.find_child("update", true, false)
	verify("About offers the update too", button.is_visible_in_tree() and "99.0.0" in button.text)
	packs.program = ""
	packs.change.emit()
	verify("About follows the list of releases", not button.visible)
	await photo("about")
	await gestures.tap_key(KEY_ESCAPE)
	verify("Back returns to the home screen", menu.page_name == "pause" and menu.at_home)


func _shows_credits() -> bool:
	for label: Label in menu.page.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and "OpenStreetMap" in label.text:
			return true
	return false


func _version_shown() -> String:
	var label: Label = menu.page.find_child("version", true, false)
	return label.text if label.is_visible_in_tree() else ""


## An empty folder for the packs, instead of the real one, which is returned.
func _borrow_the_packs(packs: Node) -> String:
	var usual: String = packs.folder
	packs.folder = OS.get_cache_dir().path_join("project-valley-menus-%d/" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(packs.folder)
	return usual


func _give_the_packs_back(packs: Node, usual: String) -> void:
	packs.list.clear()
	for file in DirAccess.get_files_at(packs.folder):
		DirAccess.remove_absolute(packs.folder + file)
	DirAccess.remove_absolute(packs.folder)
	packs.folder = usual


## The whole route is there, the music is not: it is offered on the home screen, on the scenery page and with the radio.
func _offer_the_stations_of_the_radio() -> void:
	var packs := root.get_node("Packs")
	var packs_folder := _borrow_the_packs(packs)
	for key: String in ["core", "map", "km-000-019", "km-019-035", "km-035-052", "km-052-079", "km-079-103", "km-103-116", "music"]:
		var title := "Stations of the car radio" if key == "music" else key
		packs.list.append({key = key, title = title, version = "222222222222", parts = [{version = "222222222222", size = 200000000.0}]})
		if key != "music":
			FileAccess.open(packs.folder + key + "-222222222222.pck", FileAccess.WRITE).close()
			packs._in_use[key] = packs.list[-1]
	packs._extras = ["music"]
	menu.show_page("scenery")
	await frames(3)
	var button: Button = menu.page.find_child("all", true, false)
	verify("only the music is missing: %s" % button.text, button.text == "Download everything, 200 MB")
	verify("the page fits in the window", menu.page.find_child("leave", true, false).get_global_rect().end.y < root.get_visible_rect().end.y)
	await photo("scenery_music")
	packs.local = false  # the button only exists in the published game
	var last: Array = settings.last_position
	settings.last_position = [Vector3.ZERO, Vector3.FORWARD, 3.0, "Le Monêtier-les-Bains"]
	menu.show_page("pause")
	await frames(3)
	packs.local = true
	var buttons: Array = menu.page.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	verify("the home screen offers it: %s" % [buttons], "Stations of the car radio: download, 200 MB" in buttons)
	var quit: Button = menu.page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Quit the game").front()
	verify("the longest list still fits", quit == null or quit.get_global_rect().end.y < root.get_visible_rect().end.y - 42.0)
	await gestures.tap_key(KEY_UP)
	await gestures.tap_key(KEY_DOWN)
	verify("the arrows reach the new download", root.gui_get_focus_owner().name == "scenery")
	await photo("home_music")
	settings.last_position = last
	var stations: Array = world.radio.stations
	world.radio.stations = stations.slice(-1)
	verify("the radio says so", world.radio.lacks_stations())
	menu.show_settings("Sound")
	await frames(3)
	await photo("sound_music")
	world.radio.stations = stations
	verify("not once they are there", not world.radio.lacks_stations() or stations.size() == 1)
	packs._extras = []
	packs._in_use = {}
	_give_the_packs_back(packs, packs_folder)
	menu.show_page("pause")
	await frames(3)


## Of four packs, one is up to date, one has a newer version, two were never installed.
func _offer_the_updates_first() -> void:
	var packs := root.get_node("Packs")
	var packs_folder := _borrow_the_packs(packs)
	var files: Array[String] = ["core-222222222222.pck", "map-111111111111.pck"]
	for file in files:
		FileAccess.open(packs.folder + file, FileAccess.WRITE).close()
	for key: String in ["core", "map", "km-000-019", "km-019-035"]:
		var title := "Stations of the car radio" if key == "music" else key
		packs.list.append({key = key, title = title, version = "222222222222", parts = [{version = "222222222222", size = 200000000.0}]})
	menu.show_page("scenery")
	await frames(3)
	var button: Button = menu.page.find_child("all", true, false)
	verify("only what is installed is offered as an update: %s" % button.text, button.text == "Update, 200 MB")
	packs._in_use = {core = {release = "scenery-2"}, map = {release = "scenery-10"}}
	packs.change.emit()
	await frames(2)
	verify("version of the scenery next to it: %s" % _version_shown(), _version_shown().ends_with(", scenery 10"))
	await photo("scenery_update")
	packs._in_use = {}
	DirAccess.rename_absolute(packs.folder + files[1], packs.folder + "map-222222222222.pck")
	packs.change.emit()
	await frames(2)
	button = menu.page.find_child("all", true, false)
	verify("then to start again: %s" % button.text, button.text == "Restart the game")
	await photo("scenery_updated")
	packs._in_use = {core = packs.list[0], map = packs.list[1]}
	packs.change.emit()
	await frames(2)
	button = menu.page.find_child("all", true, false)
	verify("then the rest: %s" % button.text, button.text == "Download everything, 400 MB")
	packs._in_use = {}
	_give_the_packs_back(packs, packs_folder)
	menu.come_back()
	await frames(3)


## A setting of the open page takes the focus.
func _focus_on(control: String) -> Control:
	var found: Control = menu.page.find_child(control, true, false)
	found.grab_focus()
	return found


# ------------------------------------------------------------------ map and driving

func _open_the_map() -> void:
	await gestures.tap_key(KEY_DOWN)
	await gestures.tap_key(KEY_ENTER)
	verify("map opened with the keyboard", menu.page_name == "map")
	await frames(20)
	await photo("map_whole")
	var places: Array = world.route.places
	menu.map.go_to_place(places[places.find_custom(func(place: Dictionary) -> bool: return place.name == "La Grave")])
	await frames(120)
	await photo("map_la_grave")
	menu.map._list.find_child("station_48", true, false).pressed.emit()
	await frames(120)
	await photo("map_station")
	var station: Vector3 = world.points[point_at(STATION / 1000.0)]
	verify("the map offers the station of Le Bourg-d'Oisans", menu.map.choice.position.distance_to(station) < 12.0)


func _choose_a_start() -> void:
	var view: Control = menu.map.view
	view.center = Vector2(world.points[START].x, world.points[START].z)
	view.zoom = 1.6
	view._goal = Vector2.INF
	await frames(60)
	await gestures.click(ON_MAP)
	await photo("map_close")
	var goal: Vector3 = menu.map.choice.position
	await gestures.click(ON_MAP, true)
	verify("double-click: the game starts", not menu.is_open)
	await photo("loading")
	await wait_for_scenery()
	await frames(30)
	var gap: float = world.world_position().distance_to(goal)
	verify("car set down at the chosen point (%.1f m)" % gap, gap < 8.0)
	await photo("chosen_start")


func _drive_with_the_keyboard() -> void:
	var start: Vector3 = world.world_position()
	await gestures.tap_key(KEY_UP, 240)
	var distance: float = world.world_position().distance_to(start)
	verify("up arrow: the car moves forward (%.0f m)" % distance, distance > 5.0)
	await gestures.tap_key(KEY_ESCAPE)
	verify("Esc opens the pause menu", menu.is_open and paused)
	await photo("pause")


# ------------------------------------------------------------------ settings

func _change_the_controls() -> void:
	menu.show_settings("Controls")
	await photo("controls")
	await _start_picking("accelerate", 0)
	await photo("key_picking")
	await gestures.tap_key(KEY_I)
	await _start_picking("accelerate", 2)
	await gestures.tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	var keys: Dictionary = settings.controls.keys
	verify("accelerate = I and RB", keys.accelerate[0] == KEY_I and keys.accelerate[2] == "b10")
	settings.reset_controls()
	keys = settings.controls.keys
	verify("original controls restored", keys.accelerate[0] == KEY_UP and keys.accelerate[2] == "a5+")


## Asks for another key (slot 0 or 1) or gamepad button (2) for this action.
func _start_picking(action: String, slot: int) -> void:
	_focus_on("%s_%d" % [action, slot])
	await gestures.tap_key(KEY_ENTER)
	verify("picking in progress for %s" % str([action, slot]), load("res://src/menu/widgets/binding_button.gd").listening != null)


func _change_how_the_car_drives() -> void:
	var camera: Node = world.camera
	menu.show_settings("Driving")
	await frames(3)
	_focus_on("choice_view")
	await gestures.tap_key(KEY_RIGHT)
	verify("menu: right arrow picks the high view", camera.view == camera.View.HIGH)
	await gestures.tap_key(KEY_LEFT)
	verify("menu: left arrow goes back to the rear view", camera.view == camera.View.EXTERIOR)
	var fuel: Node = world.players[0].fuel
	var hidden: bool = not fuel._display.visible
	_focus_on("choice_fuel_use")
	await gestures.tap_key(KEY_RIGHT)
	await gestures.tap_key(KEY_RIGHT)
	verify("right arrow, twice: the tank empties four times faster", hidden and fuel._display.visible and fuel.factor() == 4.0)
	await photo("driving")


func _change_display_and_sound() -> void:
	menu.show_settings("Display")
	for i in 3:
		await gestures.tap_key(KEY_DOWN)
	await gestures.tap_key(KEY_RIGHT)
	verify("right arrow changes the view distance", settings.value("distance") == 2)
	await photo("display")
	await gestures.tap_key(KEY_LEFT)
	var switch: Control = menu.page.find_child("choice_mini_map", true, false)
	await gestures.click(switch.get_global_rect().get_center())
	verify("click turns off the small map", not settings.value("mini_map"))
	await gestures.tap_key(KEY_RIGHT)
	verify("right arrow turns it back on", settings.value("mini_map"))
	menu.show_settings("Sound")
	await gestures.tap_key(KEY_DOWN)
	await gestures.tap_key(KEY_LEFT)
	verify("left arrow turns the engine down", is_equal_approx(settings.value("engine_volume"), 0.6))
	await photo("sound")
	var volume: Control = menu.page.find_child("choice_engine_volume", true, false)
	var slider: HSlider = volume.find_child("level", true, false)
	var end := slider.get_global_rect().end - Vector2(4, slider.size.y / 2.0)
	await gestures.click(end)
	verify("a click sets the volume to maximum", is_equal_approx(settings.value("engine_volume"), 1.0))
	await gestures.tap_key(KEY_LEFT)
	verify("the slider follows the keyboard", is_equal_approx(slider.value, 4.0) and is_equal_approx(settings.value("engine_volume"), 0.8))


func _change_the_time() -> void:
	menu.show_settings("Time")
	await frames(5)
	await photo("time")
	_focus_on("sky_band")
	var before: float = day_cycle.hour
	await gestures.tap_key(KEY_RIGHT)
	verify("right arrow moves the time forward (%.2f then %.2f)" % [before, day_cycle.hour], day_cycle.hour > before)
	await gestures.tap_key(KEY_LEFT)
	verify("left arrow moves it back", is_equal_approx(day_cycle.hour, before))


## Hours between sunrise and sunset.
func _daylight() -> float:
	var markers: Vector2 = day_cycle.markers()
	return markers.y - markers.x


func _go_through_the_seasons() -> void:
	var markers: Vector2 = day_cycle.markers()
	var summer := _daylight()
	_focus_on("choice_season")
	await gestures.tap_key(KEY_RIGHT)
	var autumn := _daylight()
	verify("right arrow goes to autumn: %.1f h of daylight instead of %.1f h" % [autumn, summer], settings.value("season") == 1 and autumn < summer - 3.0)
	await frames(20)
	await photo("autumn")
	await gestures.tap_key(KEY_RIGHT)
	var winter := _daylight()
	verify("then to winter: %.1f h of daylight" % winter, settings.value("season") == 2 and winter < autumn - 1.0)
	await frames(20)
	await photo("winter")
	await _move_the_snow_line()
	_focus_on("choice_season")
	await gestures.tap_key(KEY_LEFT)
	await gestures.tap_key(KEY_LEFT)
	verify("the snow choice disappears outside winter", not menu.page.find_child("choice_snow", true, false).visible)
	verify("left arrow goes back to summer", settings.value("season") == 0 and day_cycle.markers().is_equal_approx(markers))


func _move_the_snow_line() -> void:
	verify("in winter, you choose where the snow starts", _focus_on("choice_snow").visible)
	await gestures.tap_key(KEY_RIGHT)
	verify("right arrow moves the snow line up", settings.value("snow") == 3 and world.season.snow_coat(1000.0) == 0.0)
	await gestures.tap_key(KEY_LEFT)


func _choose_a_car() -> void:
	menu.show_settings("Car")
	await photo("garage")
	for key: String in ["truck", "coupe"]:
		_focus_on("car_" + key)
		await gestures.tap_key(KEY_ENTER)
		await frames(20)
		verify("Enter picks the car \"%s\"" % key, world.car.spec.key == key and settings.value("car") == key)
	await photo("garage_coupe")


# ------------------------------------------------------------------ gamepad

func _return_with_the_gamepad() -> void:
	menu.show_settings("Display")
	for key: Key in [KEY_DOWN, KEY_DOWN, KEY_RIGHT, KEY_LEFT]:  # the focus is on a setting
		await gestures.tap_key(key)
	await gestures.tap_button(JOY_BUTTON_B)
	verify("B goes back to the pause menu", menu.page_name == "pause")
	await gestures.tap_button(JOY_BUTTON_A)
	verify("A goes back to driving", not menu.is_open and not paused)


func _drive_with_the_gamepad() -> void:
	var start: Vector3 = world.world_position()
	await gestures.move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await seconds(2.0)
	await gestures.move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var distance: float = world.world_position().distance_to(start)
	verify("right trigger: the car moves forward (%.0f m)" % distance, distance > 5.0)
	await gestures.move_axis(JOY_AXIS_LEFT_X, -0.6)
	await frames(30)
	verify("stick to the left: the wheels turn left", world.car.steering > 0.02)
	await gestures.move_axis(JOY_AXIS_LEFT_X, 0.0)
	for i in 3:
		await gestures.tap_button(JOY_BUTTON_Y)
	await frames(20)
	verify("Y, three times, goes to the inside view", world.camera.view == world.camera.View.INTERIOR)
	await photo("inside_view")


func _start_from_the_map_with_the_gamepad() -> void:
	await gestures.tap_button(JOY_BUTTON_BACK)
	verify("Select opens the map", menu.page_name == "map")
	await gestures.tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	await frames(120)
	await photo("map_gamepad")
	await gestures.tap_button(JOY_BUTTON_X)
	await gestures.tap_button(JOY_BUTTON_A)
	verify("A starts from the target point", not menu.is_open)
	await wait_for_scenery()
	await gestures.tap_button(JOY_BUTTON_START)
	verify("Start opens the pause menu", menu.is_open)
