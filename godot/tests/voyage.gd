extends "res://tests/support/game_test.gd"
## The journey to the chalet: leaving from its page, the stages, stopping and taking it up again with the same car, hour and tank, what sets it
## aside, a damaged file, and the arrival with the figures of all its drives.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/voyage.gd -- [FOLDER]

const LA_GRAVE := 3  ## its number among the stages
const BEFORE := 0.03  ## from where a stage is driven through (km)
const NONSENSE: Array[String] = [
	"", "{", "[1, 2]", '{"journey": 4}', '{"journey": {"trip": {}, "car": "boat"}}',
	'{"journey": {"trip": {}, "car": "concept", "spot": {"position": [1]}}}',
	'{"journey": {"trip": {}, "car": "concept", "next": 1e300, "spot": {"position": [1, null, 3], "heading": []}}, "past": [1, {}]}',
]

var file := OS.get_temp_dir().path_join("project_valley_journey_%d.json" % OS.get_process_id())
var voyage: Node
var menu: Node
var stages: GDScript
var reached: Array[int] = []


func run() -> void:
	folder = picture_folder()
	stages = load("res://src/voyage/stages.gd")
	open_world(0.078, true)
	menu = world.menu
	voyage = world.voyage
	voyage.path = file
	voyage.reached.connect(func(stage: int) -> void: reached.append(stage))
	await wait_for_scenery()
	_check_the_stages()
	await _leave()
	await _drive_through_the_stages()
	await _look_at_the_page()
	_read_it_again()
	await _go_elsewhere_and_come_back()
	await _race_and_come_back()
	await _change_cars()
	await _come_home_and_go_on()
	await _arrive()
	await _leave_once_more()
	_read_nonsense()
	DirAccess.remove_absolute(file)


func _check_the_stages() -> void:
	var order: Array = stages.LIST.map(func(stage: Dictionary) -> float: return stage.km)
	var sorted := order.duplicate()
	sorted.sort()
	verify("%d stages in route order" % order.size(), order == sorted and order.size() == 7)
	for stage: Dictionary in stages.LIST.slice(0, -1):
		var here: String = world.place_name_at(world.points[point_at(stage.km)])
		print("    %s, km %.2f, %.0f m: near %s" % [stage.name, stage.km, world.points[point_at(stage.km)].y, here])
	verify("from the foot of the pass, three are left", stages.after(80.88) == 4)


# ------------------------------------------------------------------ leaving

func _leave() -> void:
	await photo("home")
	verify("no journey yet: the first button offers it", root.gui_get_focus_owner() == button_saying("Leave for the chalet"))
	await gestures.tap_key(KEY_ENTER)
	await frames(4)
	verify("it opens the page of the journey", menu.page_name == "voyage" and root.gui_get_focus_owner().name == "go")
	await photo("departure_page")
	_choice("car").pressed.emit()
	_choice("season").pressed.emit()
	settings.adjust("hour", 9.0)
	await frames(3)
	menu.page.first.grab_focus()
	await gestures.tap_key(KEY_ENTER)
	verify("then its film begins", menu.departure != null and voyage.driving())
	await wait_for_scenery()
	await gestures.tap_key(KEY_ENTER)
	verify("with what was chosen: %s, %s, %.1f h" % [world.car.spec.key, settings.value("season"), world.day_cycle.hour],
		world.car.spec.key != "concept" and settings.value("season") == 1 and absf(world.day_cycle.hour - 9.0) < 0.1)
	verify("full tank", is_equal_approx(world.players[0].fuel.litres, float(world.car.spec.tank)))
	await seconds(1.5)
	verify("a word about it on the road: %s" % [_notice()], _notice_shown() and _notice()[1].begins_with("Grenoble"))
	verify("the way left is written", "the chalet in 10" in world.players[0].hud.get_node("Trip").text)
	await photo("begun")


func _choice(key: String) -> Button:
	return menu.page.find_child("choice_" + key, true, false)


func _notice_shown() -> bool:
	return root.find_child("voyage_notice", true, false).visible


## Its title, the place, the words.
func _notice() -> Array:
	var notice: Node = root.find_child("voyage_notice", true, false)
	return [notice._title.text, notice._place.text, notice._words.text]


# ------------------------------------------------------------------ stages

## Set down there as if the car had driven all the way, which is not leaving the journey.
func _as_if_driven_to(km: float) -> void:
	world.placement._set_all_down(world.placement.on_route(point_at(km)))
	await wait_for_ground()


func _drive_through(stage: int) -> void:
	await _as_if_driven_to(stages.LIST[stage].km - BEFORE)
	await seconds(0.7)
	var before := reached.size()
	world.car.linear_velocity = world.car.global_basis.z * 14.0
	await happens_within(6.0, func() -> bool: return reached.size() > before)


func _drive_through_the_stages() -> void:
	await _drive_through(0)
	verify("driving through Vizille is a stage %s" % [reached], reached == [0] and voyage.journey.next == 1)
	await seconds(1.0)
	verify("it is announced: %s" % [_notice()], _notice_shown() and _notice()[0] == "STAGE 1 OF 7" and _notice()[1] == "Vizille")
	await wait_for_scenery()
	await photo("vizille")
	verify("the distance adds up (%.0f m)" % voyage.journey.trip.distance, voyage.journey.trip.distance > 20.0 and voyage.journey.trip.distance < 200.0)
	await _drive_through(LA_GRAVE)
	verify("at La Grave, those on the way are behind %s" % [reached], reached[-1] == LA_GRAVE and voyage.journey.next == LA_GRAVE + 1)
	await wait_for_scenery()
	await photo("la_grave")
	await seconds(10.0)
	verify("the notice does not stay", not _notice_shown())
	world.car.hold_still()


func _look_at_the_page() -> void:
	menu.open("pause")
	await photo("pause")
	var card: Button = menu.page.find_child("voyage", true, false)
	verify("a card during the pause", card != null)
	await gestures.tap_key(KEY_RIGHT)
	await gestures.tap_key(KEY_UP)
	verify("the arrows lead to it", root.gui_get_focus_owner() == card)
	await gestures.tap_key(KEY_ENTER)
	await frames(3)
	verify("it opens the page", menu.page_name == "voyage" and root.gui_get_focus_owner().name == "resume")
	await photo("progress_page")
	await gestures.tap_key(KEY_RIGHT)
	verify("the notebook is beside it", root.gui_get_focus_owner().name == "notebook")
	await gestures.tap_key(KEY_RIGHT)
	await gestures.tap_key(KEY_ENTER)
	await frames(3)
	verify("one may begin again", menu.page.find_child("go", true, false) != null)
	await photo("begin_again_page")
	await gestures.tap_key(KEY_ESCAPE)
	verify("or not", menu.page_name == "pause" and voyage.driving() and voyage.journey.next == LA_GRAVE + 1)
	menu.close()
	await frames(3)


# ------------------------------------------------------------------ the file

func _read_it_again() -> void:
	voyage.save()
	var before: String = JSON.stringify(voyage.journey.to_dictionary())
	var place: Vector3 = voyage.journey.spot.position
	voyage.read()
	verify("the journey is found again in its file", voyage.driving() and JSON.stringify(voyage.journey.to_dictionary()) == before)
	verify("at the same place, %s" % voyage.journey.here, voyage.journey.spot.position.distance_to(place) < 0.01 and voyage.journey.here == "La Grave")


func _read_nonsense() -> void:
	for text in NONSENSE:
		var damaged := FileAccess.open(file, FileAccess.WRITE)
		damaged.store_string(text)
		damaged.close()
		voyage.read()
		if voyage.under_way() or not voyage.past.is_empty():
			verify("nothing is read from %s" % text, false)
	verify("a damaged file is no journey", not voyage.under_way())
	var log_script: GDScript = load("res://src/voyage/voyage_log.gd")
	var odd: RefCounted = log_script.from_dictionary({trip = {}, car = "concept", passed = [3, {}, {stage = 99}], next = 1e300, season = -4, hour = 31.0})
	verify("odd figures are brought back to sense",
		odd.next <= stages.LIST.size() and odd.passed.size() == 1 and odd.season == 0 and is_equal_approx(odd.hour, 7.0))


# ------------------------------------------------------------------ elsewhere and back

func _go_elsewhere_and_come_back() -> void:
	var place: Vector3 = world.world_position()
	var car: String = world.car.spec.key
	world.players[0].fuel.litres = 21.0
	world.day_cycle.adjust(17.5)
	await seconds(1.0)
	world.placement.go_to(60.0)
	await wait_for_scenery()
	verify("going elsewhere on the map sets the journey aside", voyage.under_way() and not voyage.driving())
	settings.adjust("season", 2)
	settings.adjust("car", "concept")
	world.day_cycle.adjust(11.0)
	await seconds(1.5)
	verify("it does not follow", voyage.journey.here == "La Grave" and voyage.journey.car == car and voyage.journey.season == 1)
	menu.open("pause")
	menu.show_page("voyage")
	await photo("aside_page")
	await gestures.tap_key(KEY_ENTER)
	await wait_for_scenery()
	await seconds(1.0)
	var gap := place.distance_to(world.world_position())
	verify("taken up again at the same place (%.1f m)" % gap, gap < 6.0 and voyage.driving())
	verify("the same car, season and hour: %s, %d, %.2f h" % [world.car.spec.key, settings.value("season"), world.day_cycle.hour],
		world.car.spec.key == car and settings.value("season") == 1 and absf(world.day_cycle.hour - 17.5) < 0.1)
	verify("the same tank (%.2f L)" % world.players[0].fuel.litres, absf(world.players[0].fuel.litres - 21.0) < 0.1)
	verify("it is said: %s" % [_notice()], _notice_shown() and _notice()[0] == "THE JOURNEY GOES ON" and _notice()[1] == "La Grave" and _notice()[2] != "")
	await photo("resumed")


func _race_and_come_back() -> void:
	var distance: float = voyage.journey.trip.distance
	menu.start_race("monetier")
	await wait_for_scenery()
	await seconds(1.0)
	verify("a race sets it aside", world.race.active() and voyage.under_way() and not voyage.driving())
	verify("its page is closed to a race", not voyage.possible())
	menu.quit_race()
	await seconds(1.0)
	menu.open("pause")
	menu.resume_voyage()
	await wait_for_scenery()
	await seconds(1.0)
	verify("then it goes on from La Grave, without a metre more (%.1f m)" % (voyage.journey.trip.distance - distance),
		voyage.driving() and world.place_name_at(world.world_position()) == "La Grave" and absf(voyage.journey.trip.distance - distance) < 2.0)


func _change_cars() -> void:
	var trip: RefCounted = voyage.journey.trip
	trip.distance = 61000.0
	trip.duration = 4300.0
	settings.adjust("car", "concept")
	await seconds(1.0)
	verify("another car, the same journey", voyage.journey.trip == trip and trip.car == "concept" and voyage.journey.car == "concept" and trip.distance >= 61000.0)
	verify("the logbook begins another trip", world.players[0].recorder.trip.distance < 1000.0 and world.players[0].recorder.trip != trip)


func _come_home_and_go_on() -> void:
	menu._remember_position()
	voyage.save()
	voyage.read()  # as when the game starts again
	menu.at_home = true
	menu.open("pause")
	await photo("home_under_way")
	var place: Vector3 = world.world_position()
	verify("the home screen begins with the journey", root.gui_get_focus_owner() == button_saying("Take the journey up again"))
	await gestures.tap_key(KEY_ENTER)
	await frames(4)
	verify("Enter goes on at once", not menu.is_open and voyage.driving() and place.distance_to(world.world_position()) < 1.0)


# ------------------------------------------------------------------ the end

func _arrive() -> void:
	for stage in range(LA_GRAVE + 1, stages.LIST.size() - 1):
		await _drive_through(stage)
	verify("the other stages %s" % [reached.slice(-2)], reached.slice(-2) == [4, 5])
	var arrival: Variant = world.chalet.arrival
	var trips := []
	arrival.arrived.connect(func(trip: RefCounted) -> void: trips.append(trip))
	var place: Dictionary = world.chalet.start()
	world.placement._set_all_down(place)
	await wait_for_scenery()
	await happens_within(6.0, func() -> bool: return arrival.stage == arrival.PLAYING)
	verify("stopping at the door ends the journey", trips.size() == 1 and not voyage.under_way() and voyage.past.size() == 1)
	if trips.is_empty():
		return
	verify("from %s to %s, %.1f km" % [trips[0].from, trips[0].to, trips[0].distance / 1000.0],
		trips[0].from == "Grenoble" and trips[0].to == "Le chalet" and trips[0].distance > 61000.0)
	verify("seven stages behind", voyage.past[0].passed.size() == 7)
	await seconds(3.0)
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return arrival._card != null)
	await seconds(0.5)
	await photo("arrival")
	await gestures.tap_key(KEY_ENTER)
	await happens_within(2.0, func() -> bool: return arrival.stage == arrival.WAITING)
	voyage.read()
	verify("it is kept in the file", voyage.past.size() == 1 and voyage.past[0].trip.distance > 61000.0 and not voyage.under_way())


func _leave_once_more() -> void:
	await seconds(1.0)
	menu._remember_position()
	menu.at_home = true
	menu.open("pause")
	await photo("home_after")
	await gestures.tap_key(KEY_DOWN)
	verify("another one can begin", root.gui_get_focus_owner() == button_saying("The journey to the chalet"))
	await gestures.tap_key(KEY_ENTER)
	await frames(3)
	await photo("departure_page_again")
	await gestures.tap_key(KEY_ENTER)
	await wait_for_scenery()
	verify("from Grenoble, with a film", menu.departure != null and absf(world.players[0].km() - 0.078) < 0.01 and voyage.driving() and voyage.journey.next == 0)
	await gestures.tap_key(KEY_ENTER)
