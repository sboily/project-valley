class_name Logbook
extends Node
## The trips that the players have made on this computer: the last ones, and the totals of each car. A trip ends when its driver goes
## elsewhere, changes car, starts or finishes a race, or quits. All this stays in a file of this computer.

const SHORTEST := 500.0  ## a shorter trip is not kept (m)
const MOST := 100  ## trips kept one by one; the totals hold them all
const BETWEEN_SAVES := 60.0  ## of the trip under way, in case the game stops all of a sudden (s)
const FILE_PATH := "user://logbook.json"

var path := "" if OS.has_environment("GAME_TEST") else FILE_PATH  ## tests do not touch the player's
var trips: Array[Trip] = []  ## the most recent first
var _totals: Dictionary[String, Trip] = {}  ## "0/concept" -> all the trips of player 1 in this car
var _world: World
var _wait := BETWEEN_SAVES


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	read()
	world.placement.departed.connect(_depart)
	world.race.started.connect(_depart_in_race)
	world.race.completed.connect(_note_results)
	world.race.left.connect(_depart)
	world.towing.paid.connect(func(player: Player, amount: float) -> void: player.recorder.trip.spent += amount)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		save_under_way()


# ------------------------------------------------------------------ from one trip to the next

func _depart(race := "") -> void:
	for player in _world.players:
		turn_page(player.recorder, race)


func _depart_in_race() -> void:
	var race := _world.race
	_depart(race.courses.recorded(race.spec.key).name if race.spec.choice == Courses.CUSTOM else race.spec.name)


## Files the trip of this player, and starts another one.
func turn_page(recorder: TripRecorder, race := "") -> void:
	var trip := recorder.settle()
	recorder.begin(race)  # first: filing also saves the trip under way, which must no longer be this one
	_file(trip)


## Everyone stops: the game is about to quit.
func close() -> void:
	_depart()


func _note_results() -> void:
	for player in _world.players:
		var one := _world.race.racer(player)
		var trip := player.recorder.trip
		trip.rank = one.rank
		trip.racers = _world.race.racers.size()
		trip.race_time = maxf(one.time, 0.0)
	_depart()


func _file(trip: Trip) -> void:
	if trip.distance < SHORTEST:
		return
	trips.push_front(trip)
	trips.resize(mini(trips.size(), MOST))
	_add_to_totals(trip)
	_save()


func _add_to_totals(trip: Trip) -> void:
	_totals.get_or_add("%d/%s" % [trip.seat, trip.car], Trip.total()).add(trip)


# ------------------------------------------------------------------ what can be read in it

func is_empty() -> bool:
	return _totals.is_empty()


## The total of this player.
func total(seat: int) -> Trip:
	var sum := Trip.total()
	for one: Trip in by_car(seat).values():
		sum.add(one)
	return sum


## The totals of this player: key of the car -> Trip, in the order of the garage.
func by_car(seat: int) -> Dictionary[String, Trip]:
	var found: Dictionary[String, Trip] = {}
	for model: Dictionary in Garage.MODELS:
		var key := "%d/%s" % [seat, model.key]
		if _totals.has(key):
			found[model.key] = _totals[key]
	return found


func erase() -> void:
	trips.clear()
	_totals.clear()
	for player in _world.players:
		player.recorder.begin()
	_save()


# ------------------------------------------------------------------ the files

func _save() -> void:
	if path == "":
		return
	var totals := {}
	for key in _totals:
		totals[key] = _totals[key].to_dictionary()
	SafeFile.write(path, JSON.stringify({totals = totals, trips = trips.map(func(trip: Trip) -> Dictionary: return trip.to_dictionary())}))
	save_under_way()


## In a small file of its own, quickly written: the game is running meanwhile.
func save_under_way() -> void:
	_wait = BETWEEN_SAVES
	if path != "":
		SafeFile.write(_path_under_way(), JSON.stringify(_world.players.map(func(player: Player) -> Dictionary: return player.recorder.settle().to_dictionary())))


func _path_under_way() -> String:
	return path.get_basename() + "_trip.json"


func read() -> void:
	trips.clear()
	_totals.clear()
	if path == "":
		return
	var saved: Variant = _content(path)
	if saved is Dictionary:
		for d: Variant in saved.get("trips", []) if saved.get("trips") is Array else []:
			if d is Dictionary and trips.size() < MOST:
				trips.append(Trip.from_dictionary(d))
		var totals: Dictionary = saved.totals if saved.get("totals") is Dictionary else {}
		for key: String in totals:
			if totals[key] is Dictionary:
				_totals[key] = Trip.from_dictionary(totals[key])
	_forget_twins()
	var unfinished: Variant = _content(_path_under_way())  # the last game stopped all of a sudden
	for d: Variant in unfinished if unfinished is Array else []:
		if d is Dictionary:
			_file(Trip.from_dictionary(d))


## Up to version 0.13.0, the trip that ended when the game was quit was filed twice. The totals can only be put right
## while the list still holds all the trips.
func _forget_twins() -> void:
	var counted := 0.0
	for one: Trip in _totals.values():
		counted += one.count
	var whole := is_equal_approx(counted, trips.size())
	var once: Array[Trip] = []
	for trip in trips:
		if once.is_empty() or not trip.is_twin_of(once[-1]):
			once.append(trip)
	if once.size() == trips.size():
		return
	trips = once
	if whole:
		_totals.clear()
		for trip in trips:
			_add_to_totals(trip)


## What a file holds; nothing if it is missing or damaged.
static func _content(file: String) -> Variant:
	var json := JSON.new()
	var readable := FileAccess.file_exists(file) and json.parse(FileAccess.get_file_as_string(file)) == OK
	return json.data if readable else null
