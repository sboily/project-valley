extends "res://tests/support/game_test.gd"
## The logbook writes down what the player really drives: distance, speeds, fuel, climbs, hard braking, impacts. A trip ends with a
## jump, another car, a race, the second player leaving. Its file is read again, even damaged. Its pages open.
## GAME_TEST=1 TRAFFIC=0 FUEL=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script
## res://tests/logbook.gd -- [FOLDER for the pictures]

const KM := 97.0
const LONG_ENOUGH := 900.0  ## (m)

var book: Node
var player: Node
var recorder: Node
var car: RigidBody3D
var home: Transform3D
var file := OS.get_temp_dir().path_join("project_valley_logbook_%d.json" % OS.get_process_id())


func run() -> void:
	folder = picture_folder()
	open_world(KM)
	book = world.logbook
	player = world.players[0]
	recorder = player.recorder
	car = player.car
	await wait_for_scenery()
	car.keyboard = false
	await seconds(0.5)
	home = car.global_transform
	await _count_what_is_driven()
	await _count_hard_braking()
	await _count_impacts()
	await _end_trips()
	await _race()
	await _drive_together()
	_save_and_read()
	await _open_the_pages()
	_clean()


func _back_home(speed := 0.0) -> void:
	car.global_transform = home
	car.hold_still()
	car.gas = 0.0
	car.brake = 0.0
	if speed > 0.0:
		car.launch_at(speed)


# ------------------------------------------------------------------ figures

func _count_what_is_driven() -> void:
	verify("nothing is written before the car moves (%.2f m)" % recorder.trip.distance, recorder.trip.distance < 1.0)
	recorder.begin()
	_back_home()
	var litres: float = player.fuel.litres
	var start := car.global_position
	car.gas = 1.0
	await seconds(5.0)
	var trip = recorder.settle()
	var straight := car.global_position.distance_to(start)
	verify("%.0f m driven, %.0f m as the crow flies" % [trip.distance, straight], absf(trip.distance - straight) < straight * 0.03)
	verify("in %.1f s" % trip.duration, trip.duration > 4.5 and trip.duration < 5.1)
	verify("top speed: %.1f m/s" % trip.top_speed, absf(trip.top_speed - car.linear_velocity.length()) < 0.5)
	verify("average speed: %.1f m/s" % trip.average_speed(), trip.average_speed() < trip.top_speed and trip.average_speed() > trip.top_speed * 0.3)
	var burnt: float = litres - player.fuel.litres
	verify("%.4f L burnt, as the tank says (%.4f)" % [trip.litres, burnt], burnt > 0.0 and absf(trip.litres - burnt) < burnt * 0.05)
	verify("from and to: %s, %s" % [trip.from, trip.to], trip.from == world.place_name_at(world.world_position()) and trip.to == trip.from)
	verify("it began today: %s" % trip.began, trip.began.begins_with(Time.get_date_string_from_system()))
	verify("%d places of the way are kept" % trip.heights.size(), absf(trip.heights.size() - trip.distance / trip.step) < 2.0)
	_back_home()
	await seconds(1.0)
	var before: float = trip.duration
	await seconds(3.0)
	verify("standing still does not count", absf(trip.duration - before) < 0.2)


func _count_hard_braking() -> void:
	_back_home(25.0)
	car.brake = 0.35
	await seconds(1.0)
	verify("braking gently is nothing special (%d)" % recorder.trip.brakings, recorder.trip.brakings == 0.0)
	_back_home(25.0)
	car.brake = 1.0
	await seconds(3.5)
	verify("braking hard counts once (%d)" % recorder.trip.brakings, recorder.trip.brakings == 1.0)
	_back_home()


func _count_impacts() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 5, 1)
	wall.add_child(shape)
	world.add_child(wall)
	for speed: float in [3.0, 9.0]:
		_back_home()
		wall.global_transform = home.translated_local(Vector3(0.0, 1.0, car.half_size.y + car.middle + 3.0))
		car.launch_at(speed)
		await seconds(1.2)
		wall.global_position.y = -500.0
	var trip = recorder.trip
	verify("a touch does not count, a crash does (%d)" % trip.impacts, trip.impacts == 1.0)
	verify("the hardest: %.1f m/s" % trip.hardest, trip.hardest > 7.0 and trip.hardest < 12.0)
	verify("it is no braking", trip.brakings == 1.0)
	verify("a car that is not damaged does not break down", trip.breakdowns == 0.0)
	wall.queue_free()
	_back_home()


# ------------------------------------------------------------------ from one trip to the next

## As if this trip had been a long one.
func _lengthen(one: Node) -> void:
	one.trip.distance = LONG_ENOUGH
	one.trip.duration = 60.0


func _end_trips() -> void:
	recorder.trip.distance = 300.0
	world.placement.go_to(KM)
	verify("a short trip is forgotten", book.trips.is_empty() and recorder.trip.distance == 0.0)
	await _roll()
	_lengthen(recorder)
	world.placement.put_back(player)
	verify("back on the road, the trip goes on", book.trips.is_empty() and recorder.trip.distance == LONG_ENOUGH)
	world.placement.go_to(KM + 0.5)
	verify("a jump ends it", book.trips.size() == 1 and recorder.trip.distance == 0.0)
	await _roll()
	_lengthen(recorder)
	settings.adjust("car", "truck")
	await steps(3)
	verify("another car as well", book.trips.size() == 2 and book.trips[0].car == "concept" and recorder.trip.car == "truck")
	await _roll()
	_lengthen(recorder)
	settings.adjust("car", "concept")
	await steps(3)
	var cars: Dictionary = book.by_car(0)
	verify("each car has its total: %s" % [cars.keys()], cars.size() == 2 and cars.concept.count == 2.0 and cars.truck.distance == LONG_ENOUGH)
	verify("the total of the player holds them all", book.total(0).count == 3.0 and is_equal_approx(book.total(0).distance, LONG_ENOUGH * 3.0))


## Moves a little: the trip has begun.
func _roll() -> void:
	await wait_for_scenery()
	await seconds(0.5)
	car.launch_at(5.0)
	await seconds(0.5)


func _race() -> void:
	settings.adjust("opponents", 1)
	car.keyboard = true  # the race only follows someone who drives
	world.race.start("monetier")
	verify("a race is a trip of its own: %s" % recorder.trip.race, recorder.trip.race == "Through Le Monêtier")
	await wait_for_scenery()
	verify("the race is on", await loads_within(PATIENCE, func() -> bool: return world.race.state == world.race.RACING))
	_lengthen(recorder)
	var one = world.race.racer(player)
	world.race._reposition(one, world.race.length - 40.0, 20.0)
	await gestures.hold_key(KEY_UP)
	verify("the finish line is crossed", await loads_within(PATIENCE, func() -> bool: return world.race.state == world.race.OVER))
	await gestures.release_key(KEY_UP)
	var trip = book.trips[0]
	verify("its result is kept: %d of %d in %.1f s" % [trip.rank, trip.racers, trip.race_time],
			trip.race != "" and trip.rank == 1.0 and trip.racers == 2.0 and trip.race_time > 0.0)
	await seconds(1.0)
	verify("what the car does by itself after the line does not count", recorder.trip.distance == 0.0)
	verify("the best time is in the logbook", world.race.courses.recorded("monetier").km > 3.0 and settings.records.has("monetier"))
	var custom: Dictionary = world.race.courses.recorded("custom_Vizille_Livet")
	verify("a custom race has a name: %s" % custom.name, custom.km > 15.0)
	verify("one that no longer exists has none", world.race.courses.recorded("moon").is_empty())
	world.menu.quit_race()
	car.keyboard = false


func _drive_together() -> void:
	world.play_together(true)
	await wait_for_scenery()
	var other = world.players[1].recorder
	other.player.car.keyboard = false
	other.player.car.launch_at(6.0)
	await seconds(1.0)
	verify("player 2 has their own trip (%.1f m)" % other.trip.distance, other.trip.distance > 2.0 and other.trip.seat == 1)
	_lengthen(other)
	world.play_together(false)
	verify("it is kept when they leave", book.trips[0].seat == 1 and book.total(1).count == 1.0)


# ------------------------------------------------------------------ the file

func _save_and_read() -> void:
	var count: int = book.trips.size()
	var total: float = book.total(0).distance
	book.path = file
	recorder.begin()
	recorder.trip.sample(1500.0, 20.0)
	_lengthen(recorder)
	book._save()
	recorder.begin()
	book.read()
	verify("everything is read again, the unfinished trip included",
			book.trips.size() == count + 1 and is_equal_approx(book.total(0).distance, total + LONG_ENOUGH))
	verify("with its way: %s" % [book.trips[0].heights], book.trips[0].heights.size() == 1 and book.trips[0].heights[0] == 1500.0)
	book.read()
	verify("that trip is not counted twice", book.trips.size() == count + 1)
	_quit_and_come_back()
	for damaged: String in ["", "{", "[1, 2]", '{"trips": 3, "totals": [4]}',
			'{"trips": [5, {"distance": "far", "heights": [1], "speeds": 2}], "totals": {"0/concept": 6}}']:
		FileAccess.open(file, FileAccess.WRITE).store_string(damaged)
		book.read()
		verify("a damaged file (%s) does no harm" % damaged.left(24), book.total(0).distance == 0.0)
	book.path = ""


## The trip that ends when the game is quit is there once at the next start; those that older versions wrote twice are mended.
func _quit_and_come_back() -> void:
	_lengthen(recorder)
	book.close()
	var count: int = book.trips.size()
	var total: float = book.total(0).distance
	book.read()
	verify("after quitting, the last trip is there once", book.trips.size() == count and is_equal_approx(book.total(0).distance, total))
	book.trips[0].began = "2026-12-31T10:00:00"
	book.trips.push_front(book.trips[0])
	book._add_to_totals(book.trips[0])
	book._save()
	book.read()
	verify("a trip written twice is counted once", book.trips.size() == count and is_equal_approx(book.total(0).distance, total))


func _clean() -> void:
	for path: String in [file, file.get_basename() + "_trip.json"]:
		DirAccess.remove_absolute(path)


# ------------------------------------------------------------------ the pages

func _open_the_pages() -> void:
	book.trips.clear()
	world.menu.open("pause")
	await frames(3)
	verify("the main page has a card for it", world.menu.page.find_child("logbook", true, false) != null)
	await gestures.tap_key(KEY_RIGHT)
	verify("the arrows lead to it", root.gui_get_focus_owner().name == "logbook")
	await gestures.tap_key(KEY_ENTER)
	verify("it opens the logbook", world.menu.page_name == "logbook")
	for k in 30:
		await _file_a_trip(k)
	for tab: String in ["This trip", "Trips", "Totals", "Best times"]:
		world.menu.show_logbook(tab)
		await frames(3)
		var panel: Control = world.menu.page.get_child(1)
		verify("%s: the page fits in the window" % tab, root.get_visible_rect().encloses(panel.get_global_rect()))
		await photo(tab.to_snake_case())
	world.menu.show_logbook("Trips", book.trips[0])
	await frames(3)
	verify("a trip of the list opens, with its way", world.menu.page.find_children("*", "TripProfile", true, false).size() == 1)
	world.menu.come_back()
	verify("and leads back to the list", world.menu.page.find_children("*", "TripRow", true, false).size() == 30)
	world.menu.show_logbook("Totals")
	await frames(2)
	var erase: Button = world.menu.page.find_child("erase", true, false)
	erase.pressed.emit()
	verify("one press does not erase anything", not book.is_empty())
	erase.pressed.emit()
	verify("two do", book.is_empty() and book.trips.is_empty())
	world.menu.come_back()
	verify("back to the main page", world.menu.page_name == "pause")
	world.menu.close()


func _file_a_trip(k: int) -> void:
	recorder.begin()
	for i in 200:
		recorder.trip.distance += 25.0
		recorder.trip.sample(1000.0 + i * 2.0, 15.0 + 10.0 * sin(i * 0.1))
	recorder.trip.duration = 300.0
	recorder.trip.from = "Le Freney-d'Oisans"
	recorder.trip.began = "2026-12-30T17:%02d:00" % k
	book.turn_page(recorder)
