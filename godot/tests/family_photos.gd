extends "res://tests/support/game_test.gd"
## The pictures on the way to the chalet: what the driver is told, the scene on the dam of the Chambon, what interrupts it, the picture in
## front of the chalet, the notebook, and its file when the game starts again.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/family_photos.gd -- [FOLDER]

const DAM := 2  ## numbers of these stops
const CHALET := 6
const FAR := 170.0  ## none is further than this from the road where it is announced (m)

var album_folder := OS.get_temp_dir().path_join("project_valley_photos_%d" % OS.get_process_id())
var file := OS.get_temp_dir().path_join("project_valley_photos_%d.json" % OS.get_process_id())
var voyage: Node
var scene: Node
var prompt: Control
var stops: GDScript


func run() -> void:
	folder = picture_folder()
	stops = load("res://src/voyage/photo_stops.gd")
	load("res://src/voyage/photo_album.gd").folder = album_folder
	await _open(62.55)
	_check_the_stops()
	await _approach()
	await _take_the_picture()
	await _be_interrupted()
	await _arrive_at_the_chalet()
	await _read_the_notebook()
	await _begin_again()
	await _start_the_game_again()
	_remove_files()


func _open(km: float) -> void:
	open_world(km)
	_know_the_world()
	voyage.path = file
	await wait_for_scenery()
	voyage.begin()
	await seconds(0.5)


func _know_the_world() -> void:
	voyage = world.voyage
	scene = voyage.photos
	prompt = world.players[0].photo_stop


func _check_the_stops() -> void:
	var before := 0.0
	for i in stops.LIST.size():
		var stop: Dictionary = stops.LIST[i]
		var road: Vector3 = world.points[point_at(stop.km)]
		var gap := Vector2(road.x, road.z).distance_to(stop.spot)
		if stop.km <= before or gap > FAR or gap < stop.reach * 0.1 or stop.words == "" or stop.sight == "":
			verify("%s, km %.2f, is %.0f m from the road" % [stop.name, stop.km, gap], false)
		before = stop.km
	verify("%d places for a picture, in route order" % stops.LIST.size(), stops.LIST.size() == 7)
	verify("La Grave is on the right, the Lautaret on the left", stops.is_on_the_right(world, 3) and not stops.is_on_the_right(world, 4))


func _put(km: float, direction := 1.0) -> void:
	world.placement._set_all_down(world.placement.on_route(point_at(km), direction))
	await wait_for_scenery()
	await seconds(0.7)


func _caption() -> String:
	return world.players[0].camera.caption._label.text


# ------------------------------------------------------------------ on the road

func _approach() -> void:
	verify("nothing is asked on the road", prompt.stop == -1 and prompt.instruction().is_empty() and not prompt.act())
	world.car.linear_velocity = world.car.global_basis.z * 15.0
	await happens_within(6.0, func() -> bool: return "Picture stop" in _caption())
	verify("the dam is announced: %s" % _caption(), _caption().begins_with("Picture stop in ") and "on the right: the lake" in _caption())
	await _put(63.06)
	verify("on the dam, a key takes the picture %s" % [prompt.instruction()], prompt.stop == DAM and prompt.instruction()[0] == "E")
	var signs: Array = world.scenery.get_node("photo_signs")._signs.map(func(one: Node3D) -> bool: return one.visible)
	verify("a sign for each one on the way %s" % [signs], signs.count(true) == 6)
	await photo("dam")
	world.car.linear_velocity = world.car.global_basis.z * 4.0
	await seconds(0.5)
	verify("still rolling, one is asked to stop %s" % [prompt.instruction()], prompt.instruction()[0] == "" and not prompt.act())
	world.car.hold_still()
	await seconds(0.5)


func _take_the_picture() -> void:
	var place: Vector3 = world.car.global_position + world.offset
	var heading: Vector3 = world.car.global_basis.z
	var distance: float = voyage.journey.trip.distance
	var spot: Vector3 = voyage.journey.spot.position
	await gestures.tap_key(KEY_E)
	verify("the key begins the scene", scene.busy())
	await happens_within(2.0, func() -> bool: return scene.films(world.players[0]))
	await seconds(2.8)
	verify("the car is in front of the lake with its warning lights on, the displays are gone",
		place.distance_to(world.world_position()) > 3.0 and world.car.signals.hazard and not world.players[0].hud.visible)
	var people: Array = scene._family.get_children()
	var on_the_ground := func(one: Node3D) -> bool: return absf(one.global_position.y - world.car.global_position.y) < 0.8
	verify("three people on the ground", people.size() == 3 and people.all(on_the_ground))
	verify("filmed from in front", world.camera.global_position.distance_to(scene._family.global_position) < 11.0)
	await photo("pose")
	var while_posing: Vector3 = voyage.journey.spot.position
	await gestures.tap_key(KEY_E)
	verify("the keys of the car do nothing", scene.busy() and world.car.retained)
	await happens_within(4.0, func() -> bool: return scene.stage == scene.SHOWING)
	await seconds(1.0)
	await photo("picture")
	var taken: Array = voyage.journey.photos
	verify("the picture is in the journey: %s" % [taken], taken.size() == 1 and taken[0].place == stops.LIST[DAM].name and taken[0].car == "concept")
	if has_window():
		var picture := Image.load_from_file(album_folder.path_join(taken[0].file))
		verify("its file is a picture of %s" % [picture.get_size()], absf(picture.get_size().aspect() - 1.5) < 0.01)
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return not scene.busy())
	await seconds(0.5)
	verify("then the car is back where it stood (%.2f m)" % place.distance_to(world.world_position()),
		place.distance_to(world.world_position()) < 0.5 and heading.dot(world.car.global_basis.z) > 0.999)
	verify("and obeys its driver", world.car.keyboard and not world.car.retained and not world.car.signals.hazard and world.players[0].hud.visible)
	verify("the journey would have been taken up again from where the driver had stopped", while_posing.distance_to(spot) < 0.5)
	verify("it has not driven meanwhile (%.2f m)" % (voyage.journey.trip.distance - distance), absf(voyage.journey.trip.distance - distance) < 1.0)
	verify("one picture from each place", prompt.stop == -1 and prompt.instruction().is_empty())


func _be_interrupted() -> void:
	voyage.journey.photos.clear()
	await seconds(0.5)
	await gestures.tap_key(KEY_E)
	await happens_within(2.0, func() -> bool: return scene.films(world.players[0]))
	await seconds(1.0)
	menu_open()
	await seconds(4.0)
	verify("the menu stops the self-timer", voyage.journey.photos.is_empty() and scene.busy())
	world.menu.close()
	await happens_within(5.0, func() -> bool: return scene.stage == scene.SHOWING)
	verify("it goes on afterwards", voyage.journey.photos.size() == 1)
	await happens_within(9.0, func() -> bool: return not scene.busy())
	verify("without any key, the picture goes away", not scene.busy())
	voyage.journey.photos.clear()
	await seconds(0.5)
	await gestures.tap_key(KEY_E)
	await happens_within(2.0, func() -> bool: return scene.films(world.players[0]))
	await seconds(1.0)
	world.play_together(true)
	await seconds(1.0)
	verify("someone who joins in ends the scene", not scene.busy() and not world.car.retained and not voyage.driving() and prompt.stop == -1)
	world.play_together(false)
	voyage.resume()
	await wait_for_scenery()
	await _put(63.06)
	await gestures.tap_key(KEY_E)
	await happens_within(2.0, func() -> bool: return scene.films(world.players[0]))
	world.placement.go_to(60.0)
	await wait_for_scenery()
	verify("leaving for elsewhere ends the scene", not scene.busy() and scene._family == null and not world.car.retained and world.players[0].hud.visible)
	await _put(63.06)
	verify("there are no pictures outside the journey", not voyage.driving() and prompt.stop == -1)
	voyage.resume()
	await wait_for_scenery()
	voyage.journey.add_photo(stops.LIST[DAM].name, "", 15.0, "concept")


func menu_open() -> void:
	world.menu.open("pause")


# ------------------------------------------------------------------ at the chalet

func _arrive_at_the_chalet() -> void:
	var arrival: Node = world.chalet.arrival
	voyage.journey.trip.distance = 61000.0
	voyage.journey.trip.duration = 4300.0
	world.placement._set_all_down(world.chalet.start())
	await wait_for_scenery()
	await happens_within(6.0, func() -> bool: return arrival.stage == arrival.PLAYING)
	await seconds(3.0)
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return arrival._card != null)
	await seconds(0.5)
	verify("the picture is shown with the figures of the journey", arrival._card.find_child("photos", true, false) != null)
	await photo("arrival")
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return arrival.stage == arrival.WAITING)
	await seconds(1.5)
	verify("one last picture, in front of the chalet %s" % [prompt.instruction()], prompt.stop == CHALET and not voyage.under_way())
	await photo("court")
	await gestures.tap_key(KEY_E)
	await happens_within(7.0, func() -> bool: return scene.stage == scene.SHOWING)
	await seconds(1.0)
	await photo("chalet")
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return not scene.busy())
	verify("it goes into the journey that has just ended", voyage.past[0].photos.size() == 2 and voyage.past[0].has_photo("Le chalet"))


# ------------------------------------------------------------------ the notebook

func _read_the_notebook() -> void:
	await seconds(0.5)
	voyage.past[0].passed.append({stage = 4, hour = 16.2, distance = 5000.0, duration = 900.0})
	voyage.past.append(load("res://src/voyage/voyage_log.gd").new())
	world.menu.open("pause")
	world.menu.show_page("voyage")
	await frames(3)
	var button: Button = world.menu.page.find_child("notebook", true, false)
	verify("the page of the journey opens the notebook", button != null)
	button.pressed.emit()
	await frames(3)
	var page: Control = world.menu.page
	var cards: Array = page.find_children("photo", "Button", true, false)
	verify("with the pictures of the last journey (%d)" % cards.size(), world.menu.page_name == "notebook" and cards.size() == 2)
	await photo("notebook")
	cards[1].grab_focus()
	await gestures.tap_key(KEY_ENTER)
	await frames(3)
	verify("a picture can be looked at", page._shade != null)
	await photo("large")
	await gestures.tap_key(KEY_ESCAPE)
	verify("and put back", world.menu.page_name == "notebook" and page._shade == null and root.gui_get_focus_owner() == cards[1])
	page.find_child("older", true, false).pressed.emit()
	await frames(3)
	verify("the pages turn", page.number == 1 and root.gui_get_focus_owner().name == "newer")
	await photo("empty_page")
	await gestures.tap_key(KEY_ESCAPE)
	verify("back to the page of the journey", world.menu.page_name == "voyage")
	world.menu.close()
	voyage.past.pop_back()


func _begin_again() -> void:
	voyage.begin()
	voyage.journey.add_photo("La Grave", "one.jpg", 15.0, "concept")
	voyage.forget()
	verify("a journey given up keeps its pictures", voyage.past.size() == 2 and voyage.past[0].has_photo("La Grave"))
	voyage.begin()
	voyage.forget()
	verify("without any, it leaves nothing", voyage.past.size() == 2)


## The file is read before the car is set down, as when the player opens the game.
func _start_the_game_again() -> void:
	voyage.begin()
	voyage.journey.add_photo("La Grave", "../one.jpg", 15.0, "concept")
	voyage.save()
	world.free()
	world = load("res://src/world/world.tscn").instantiate()
	world.start_km = 77.0
	_know_the_world()
	voyage.path = file
	root.add_child(world)
	prompt = world.players[0].photo_stop
	verify("the journey is there when the game starts again", voyage.driving() and voyage.journey.photos.size() == 1 and voyage.past.size() == 2)
	verify("a picture is never looked for elsewhere than in its folder", voyage.journey.photos[0].file == "one.jpg")
	await wait_for_scenery()


func _remove_files() -> void:
	DirAccess.remove_absolute(file)
	if DirAccess.dir_exists_absolute(album_folder):
		for one in DirAccess.get_files_at(album_folder):
			DirAccess.remove_absolute(album_folder.path_join(one))
		DirAccess.remove_absolute(album_folder)
