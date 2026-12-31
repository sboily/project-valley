extends "res://tests/support/game_test.gd"
## The very first start, with small packs from a web server held by this test: choosing a journey, the car, the season and the time while it
## downloads, leaving as soon as the first stretch is there, the film. Nothing goes out on the network.
## GAME_TEST=1 TRAFFIC=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/first_start.gd -- FOLDER

const WebServer := preload("res://tests/support/web_server.gd")
const PackShop := preload("res://tests/support/pack_shop.gd")
const PORT := 8767
const VERSION := "0123456789ab"
const LONGEST := 40.0  ## wait for a download (s)
const HUGE := 9.0e14  ## more than any disk (bytes)
const SECTIONS: Array[Array] = [["km-000-019", 0, 19], ["km-019-079", 19, 79], ["km-079-103", 79, 103], ["km-103-116", 103, 116]]

var server := WebServer.new()
var packs: Node
var place := ""  ## where the packs of the test go
var boot: Control
var lines: Array = []  ## the list on the server
var journeys: GDScript


func run() -> void:
	folder = picture_folder()
	place = OS.get_cache_dir().path_join("project-valley-first-start-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(place.path_join("packs"))
	verify("web server of the test", server.start(PORT))
	_publish()
	await _start_without_scenery()
	await _refuse_what_does_not_fit()
	await _choose_a_journey()
	await _get_ready()
	await _change_journey()
	await _choose_stretch_by_stretch()
	await _close_and_come_back()
	await _wait_for_the_first_stretch()
	await _leave()
	_remove(place)


func _publish() -> void:
	var shop := PackShop.new(server, place)
	var random := RandomNumberGenerator.new()
	var noise := PackedInt32Array()
	for i in 100000:
		noise.append(random.randi())
	for key: String in ["core", "map"]:
		lines.append(shop.publish(key, VERSION, {"res://assets/first_start/%s.bin" % key: noise.to_byte_array()}))
	for i in SECTIONS.size():
		var section := SECTIONS[i]
		var pack := shop.publish(section[0], VERSION, {"res://assets/first_start/%s.bin" % section[0]: noise.to_byte_array()}, {tiles = ["%d_1" % i]})
		lines.append(pack.merged({from = section[1], to = section[2]}))
	shop.publish_list(lines)


## The packs of the game, as in a copy where nothing is installed.
func _start_without_scenery() -> void:
	packs = root.get_node("Packs")
	journeys = load("res://src/packs/journeys.gd")
	packs.local = false
	packs.folder = place.path_join("packs/")
	packs.address = server.address("/list.json")
	packs.set_process(true)
	_open()
	await frames(3)
	verify("the first start asks where to go", _shows("JourneyPage") and _cards().size() == journeys.LIST.size())
	verify("nothing can be chosen before the list is there", _cards().all(func(card: Button) -> bool: return card.disabled))
	packs.refresh()
	await _until(func() -> bool: return not packs.list.is_empty())
	verify("then everything can", _cards().all(func(card: Button) -> bool: return not card.disabled))
	await photo("journeys")


func _open() -> void:
	if is_instance_valid(boot):
		boot.free()
	boot = load("res://src/boot/boot.tscn").instantiate()
	root.add_child(boot)


func _page() -> Control:
	return boot.find_children("*", "FirstStart", true, false)[0].page


func _shows(page: String) -> bool:
	return _page().get_script().get_global_name() == page


func _cards() -> Array:
	return _page().find_children("journey_*", "Button", true, false)


func _button(title: String) -> Button:
	return _page().find_child(title, true, false)


## Goes on serving until the condition is met; false if it takes longer than this (s).
func _until(condition: Callable) -> bool:
	return await loads_within(LONGEST, func() -> bool:
		server.serve()
		return condition.call())


func _press(button: Button) -> void:
	button.pressed.emit()
	await frames(3)


func _refuse_what_does_not_fit() -> void:
	var part: Dictionary = packs.find("km-019-079").parts[0]
	var usual: float = part.unpacked
	part.unpacked = HUGE
	packs.change.emit()
	var refused := _cards().filter(func(card: Button) -> bool: return card.disabled).map(func(card: Button) -> String: return card.journey.key)
	verify("a journey that does not fit on the disk is refused: %s" % [refused], refused == ["whole"])
	await photo("no_room")
	part.unpacked = usual
	packs.change.emit()


func _choose_a_journey() -> void:
	verify("the whole route takes every stretch", journeys.sections_of(journeys.LIST[2]) == SECTIONS.map(func(section: Array) -> String: return section[0]))
	await gestures.tap_key(KEY_ENTER)
	verify("Enter takes the first journey: %s" % [packs.queued()], packs.queued() == ["core", "map", "km-079-103", "km-103-116"])
	verify("then one gets ready", _shows("PreparePage") and settings.value("first_drive"))


func _get_ready() -> void:
	verify("too early to leave", _button("go").disabled)
	await photo("getting_ready")
	await _press(_button("car_offroad"))
	verify("the car is chosen before its scenery is there", settings.value("car") == "offroad" and _button("car_offroad").chosen)
	await _press(_button("choice_season"))
	verify("the season too", settings.value("season") == 1)
	settings.adjust("hour", 9.0)
	await _press(_button("choice_hour"))
	verify("and the time: %.1f h" % settings.value("hour"), is_equal_approx(settings.value("hour"), 12.0))


func _change_journey() -> void:
	await gestures.tap_key(KEY_ESCAPE)
	verify("Escape leads back to the journeys", _shows("JourneyPage"))
	await _press(_page().find_child("journey_grenoble", true, false))
	verify("another journey takes the place of the first one: %s" % [packs.queued()], packs.queued() == ["core", "map", "km-000-019"])


func _choose_stretch_by_stretch() -> void:
	await _press(_button("other"))
	packs.cancel(packs.queued())
	await _press(_button("by_stretch"))
	verify("stretch by stretch: nothing yet", _shows("SceneryPage") and _button("leave").disabled)
	await photo("stretches")
	await _press(_button("pack_km-103-116"))
	verify("one stretch and what is always needed: %s" % [packs.queued()], packs.queued() == ["core", "map", "km-103-116"] and not _button("leave").disabled)
	await _press(_button("back"))
	verify("back to the journeys", _shows("JourneyPage"))
	await _press(_page().find_child("journey_valley", true, false))


## The window is closed while the scenery is coming.
func _close_and_come_back() -> void:
	_open()
	await frames(3)
	verify("the next start goes on with the preparations", _shows("PreparePage") and packs.busy())


func _wait_for_the_first_stretch() -> void:
	await _until(func() -> bool: return packs._in_use.has("map"))
	verify("not yet with the mountains alone", _button("go").disabled)
	var arrived := await _until(packs.playable)
	verify("one can leave as soon as the first stretch is there, still to come: %s" % [packs.queued()],
		arrived and not _button("go").disabled and packs.queued() == ["km-103-116"])
	await photo("ready")
	await _until(func() -> bool: return packs.queued().is_empty())


## The scenery of the project replaces the small packs for the drive.
func _leave() -> void:
	packs.local = true
	packs.set_process(false)
	await _press(_button("go"))
	verify("the first start is over", not settings.value("first_drive"))
	await frames(5)
	world = current_scene
	boot.free()  # the real one leaves with its scene
	verify("the world opens", world != null)
	await wait_for_scenery()
	await frames(10)
	var menu: Node = world.menu
	verify("the journey begins with its film, not with a menu", menu.departure != null and menu.page == null)
	verify("with the car, the season and the time that were chosen: %s, %s" % [world.car.spec.key, world.day_cycle.text()],
		world.car.spec.key == "offroad" and settings.value("season") == 1 and absf(world.day_cycle.hour - 12.0) < 0.2)
	await seconds(3.0)
	await photo("film")
	await gestures.tap_key(KEY_ENTER)
	verify("then one drives", not menu.is_open and not paused)


func _remove(where: String) -> void:
	for file in DirAccess.get_files_at(where):
		DirAccess.remove_absolute(where.path_join(file))
	for inner in DirAccess.get_directories_at(where):
		_remove(where.path_join(inner))
	DirAccess.remove_absolute(where)
