class_name Voyage
extends Node
## The journey to the chalet: from Grenoble, one stage after the other (stages.gd), at one's own pace. It can be left at any moment, to quit the
## game, race or drive elsewhere: it is taken up again where the car stood, with the same car, hour, season, weather and tank. For someone who
## plays alone. Its end is in chalet_arrival.gd.

signal begun
signal resumed
signal reached(stage: int)

enum {NONE, DRIVING, ASIDE}  ## no journey under way; under way; waiting while the player does something else

const FILE_PATH := "user://journey.json"
const BETWEEN_LOOKS := 0.5  ## (s)
const BETWEEN_SAVES := 60.0  ## in case the game stops all of a sudden (s)
const SAME_PLACE := 40.0  ## the car is where the journey stopped (m)
const PAST := 24  ## journeys kept once they are over

var path := "" if OS.has_environment("GAME_TEST") else FILE_PATH  ## tests do not touch the player's
var state := NONE
var journey: VoyageLog  ## of the journey under way, or nothing
var past: Array[VoyageLog] = []  ## those that are over, the most recent first
var photos := PhotoScene.new()
var _at_the_chalet := false  ## the last one has just ended, and the car is still there
var _world: World
var _recorder := VoyageRecorder.new()
var _wait := 0.0
var _unsaved := 0.0  ## for how long (s)


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_recorder)
	_recorder.install(world, world.players[0])
	add_child(photos)
	photos.install(world)
	read()
	world.placement.departed.connect(set_aside)
	world.placement.departed.connect(func() -> void: _at_the_chalet = false)
	world.race.started.connect(set_aside)
	world.towing.paid.connect(func(_player: Player, amount: float) -> void:
		if driving():
			journey.trip.spent += amount)


# ------------------------------------------------------------------ what the game asks

func driving() -> bool:
	return state == DRIVING


func under_way() -> bool:
	return state != NONE


## The journey whose notebook a picture taken at this place goes into, or nothing: there is none under way, or it has one from there.
func album_for(place: String) -> VoyageLog:
	var one := journey if driving() else null
	if place == ChaletSite.NAME:
		one = past[0] if _at_the_chalet and not past.is_empty() else null
	return one if one and not one.has_photo(place) else null


## For someone who plays alone, outside a race, with their wheels on the ground, and if the chalet is ahead of the first open place.
func possible() -> bool:
	return not _world.two_players() and not _world.race.active() and not _world.players[0].aloft() and _world.placement.departure_km() < ChaletSite.KM - 1.0


# ------------------------------------------------------------------ from one step to the next

## The car has just been set down where the journey begins: as good as new, with a full tank.
func begin() -> void:
	var player := _world.players[0]
	player.car.damage.repair()
	player.fuel.top_up(1.0)
	_recorder.begin()
	journey = VoyageLog.new()
	journey.trip = _recorder.trip
	journey.start_km = player.km()
	journey.from = _world.place_name_at(player.world_position())
	journey.next = Stages.after(journey.start_km)
	state = DRIVING
	_remember()
	save()
	begun.emit()


## The player does something else. To be called before the car is moved.
func set_aside() -> void:
	if state == DRIVING:
		state = ASIDE
		save()
		if not _world.race.active():
			_world.players[0].camera.caption.announce(tr("The journey waits for you here: %s") % journey.here)


## Another one is about to begin. The pictures of this one stay in the notebook, even if it did not get to the chalet.
func forget() -> void:
	if journey and not journey.photos.is_empty():
		_keep(journey)
	journey = null
	state = NONE


## Back to where the journey stopped. The player may have chosen another car on the home screen: then it is kept.
func resume() -> void:
	if journey == null:
		return
	var was_aside := state == ASIDE
	if was_aside:
		_bring_back()
	if not is_here():
		state = NONE  # being set down there is not leaving the journey
		_world.placement.set_down(journey.spot)
	if was_aside:
		_world.players[0].fuel.litres = clampf(journey.litres, 0.0, _world.car.spec.tank)
	state = DRIVING
	save()
	resumed.emit()


## The car is where the journey stopped: nothing to load.
func is_here() -> bool:
	return _world.world_position().distance_to(journey.spot.position) < SAME_PLACE


## The car, the season, the weather and the hour of the journey.
func _bring_back() -> void:
	Settings.note("season", journey.season)
	Settings.note("weather", journey.weather)
	if not _world.day_cycle.is_live():
		_world.day_cycle.adjust(journey.hour)
	Settings.adjust("car", journey.car)


## The car is at the door of the chalet. Returns the journey, or nothing if there was none.
func finish() -> VoyageLog:
	if state != DRIVING:
		return null
	_recorder.settle()
	var done := journey
	done.note(Stages.LIST.size() - 1, _world.day_cycle.hour)
	done.km = ChaletSite.KM
	done.trip.from = done.from
	_keep(done)
	_at_the_chalet = true
	journey = null
	state = NONE
	_recorder.begin()
	save()
	return done


func _keep(one: VoyageLog) -> void:
	past.push_front(one)
	past.resize(mini(past.size(), PAST))


func _physics_process(delta: float) -> void:
	if state != DRIVING:
		return
	_wait -= delta
	_unsaved += delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_LOOKS
	if _world.two_players():
		set_aside()
		return
	_remember()
	_look_for_stages()
	if _unsaved > BETWEEN_SAVES:
		save()


## Where the car is and how it goes, as long as it is on its wheels.
func _remember() -> void:
	var player := _world.players[0]
	if player.aloft() or _world.towing.busy() or photos.busy():
		return
	var place := player.way_back.find()
	if not place.is_empty():
		journey.spot = {position = place.position, heading = place.heading, half_width = place.half_width}
		var village := _world.place_name_at(place.position)
		journey.here = village if village != "" else tr("km %d") % roundi(player.road_km())
	journey.km = player.route_km()
	journey.car = player.car.spec.key
	journey.litres = player.fuel.litres
	journey.hour = _world.day_cycle.hour
	journey.season = Settings.value("season")
	journey.weather = Settings.value("weather")


## The last stage is reached when the car stops at the door: see finish().
func _look_for_stages() -> void:
	if _world.players[0].road().is_branch():
		return
	var arrived := -1
	while journey.next < Stages.LIST.size() - 1 and journey.km >= Stages.LIST[journey.next].km:
		arrived = journey.next
		journey.note(arrived, journey.hour)
	if arrived >= 0:
		save()
		reached.emit(arrived)


# ------------------------------------------------------------------ the file

func save() -> void:
	_unsaved = 0.0
	if path == "":
		return
	var content := {driving = driving(), past = past.map(func(one: VoyageLog) -> Dictionary: return one.to_dictionary())}
	if journey:
		content.journey = journey.to_dictionary()
	SafeFile.write(path, JSON.stringify(content))


func read() -> void:
	journey = null
	past.clear()
	state = NONE
	var json := JSON.new()
	if path == "" or not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	if saved.get("journey") is Dictionary:
		journey = VoyageLog.from_dictionary(saved.journey)
	if journey and journey.spot.is_empty():
		journey = null
	if journey:
		_recorder.trip = journey.trip
		state = DRIVING if saved.get("driving") is bool and saved.driving else ASIDE
	for d: Variant in saved.past if saved.get("past") is Array else []:
		var one := VoyageLog.from_dictionary(d) if d is Dictionary else null
		if one and past.size() < PAST:
			past.append(one)
