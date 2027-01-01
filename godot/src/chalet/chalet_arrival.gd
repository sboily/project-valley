class_name ChaletArrival
extends Node
## The end of the journey. Once the car stops in the court of the chalet, a short film (arrival_shots.gd) shows who waits there,
## the keys, the fire and the view, then the figures of the trip (trip_card.gd). "Accept" goes to these figures, then back to the
## car. Only for someone who plays alone, outside a race, and once for each trip that comes from further away. It is also the end of the journey
## (voyage.gd): the figures are then those of all its drives.

signal arrived(trip: Trip)

enum {WAITING, DARKENING, PLAYING, LEAVING}

const AWAY := 80.0  ## one has to come from at least this far (m)
const AT_REST := 0.4  ## the car has stopped (m/s)
const PAUSE := 0.6  ## for at least so long (s)
const BETWEEN_LOOKS := 0.2  ## (s)
const SETTLING := 0.5  ## the picture stays dark while the car comes to rest (s)
const FADE := 2.4  ## of the dark, per second
const FIRE_VOLUME := 0.55
const WIND_VOLUME := 0.05
const FILL := Vector3(2.3, 2.3, -16.8)  ## a soft light on the host: the door is on the shaded side of the house
const PLACE_SHOWN := Vector2(0.9, 5.8)  ## (s)

var stage := WAITING
var time := 0.0  ## of the film (s)
var _world: World
var _site: ChaletSite
var _player: Player
var _trip: Trip
var _journey: VoyageLog  ## the one that ends here, or nothing
var _keyboard := true  ## whether the car obeyed the player before
var _host: ChaletHost
var _frame := FilmFrame.new()
var _card: TripCard
var _skip: Button
var _lines: Array[Array] = []
var _guide := ChaletGuide.new()
var _armed := false  ## the car has been far enough from here
var _still := 0.0  ## how long it has been standing in the court (s)
var _wait := 0.0
var _fire: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _thud: AudioStreamPlayer


func install(world: World, site: ChaletSite) -> void:
	_world = world
	_site = site
	name = "arrival"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var layer := CanvasLayer.new()
	layer.layer = 5  # over the displays, under the menu
	add_child(layer)
	_frame.hide()
	_frame.theme = Look.theme()
	layer.add_child(_frame)
	_skip = Look.button("", go_on, 16, 8)
	_skip.icon = MenuIcons.icon(MenuIcons.START)
	_skip.focus_mode = Control.FOCUS_NONE
	_frame.add_child(_skip)
	_fire = _add_sound("hearth")
	_wind = _add_sound("wind")
	_thud = _add_sound("clunk")
	world.placement.departed.connect(_leave_at_once)


func _add_sound(sound: String) -> AudioStreamPlayer:
	var player := Voice.create(sound, RoadSounds.BUS)
	add_child(player)
	return player


## Everything stops before quitting, otherwise Godot reports sounds still playing.
func _exit_tree() -> void:
	for player: AudioStreamPlayer in [_fire, _wind, _thud]:
		if player:
			player.stop()


# ------------------------------------------------------------------ what the game asks

func busy() -> bool:
	return stage != WAITING


## The camera shows the film.
func films(player: Player) -> bool:
	return stage in [PLAYING, LEAVING] and player == _player


func film(camera: Camera, _point: Vector3) -> void:
	ArrivalShots.film(camera, _site.global_transform, maxf(time, 0.0))


# ------------------------------------------------------------------ from one step to the next

func _physics_process(delta: float) -> void:
	if stage == WAITING:
		_wait -= delta
		if _wait <= 0.0:
			_wait = BETWEEN_LOOKS
			_watch()
		return
	if not _possible():
		_leave_at_once()
		return
	_player.hud.visible = false
	match stage:
		DARKENING:
			if _frame.dark >= 1.0:
				_open()
		PLAYING:
			time += delta
			_host.live(delta)
			_direct()
		LEAVING:
			if _frame.dark >= 1.0:
				_give_back()


func _process(delta: float) -> void:
	var dark := stage in [DARKENING, LEAVING] or stage == PLAYING and time < 0.0
	_frame.dark = move_toward(_frame.dark, 1.0 if dark else 0.0, delta * FADE)
	_frame.visible = stage != WAITING or _frame.dark > 0.0
	_frame.bars = 1.0 if films(_player) else 0.0
	if not _frame.visible:
		return
	_frame.say(_lines, PLACE_SHOWN, time if films(_player) else -1.0)
	_skip.position = _frame.size - _skip.size - Vector2(32, 10)
	_skip.visible = stage == PLAYING and _card == null and time > 0.0
	if _card:
		_card.modulate.a = 1.0 - _frame.dark
		_card.position = (_frame.size - _card.size) / 2.0
	var inside := smoothstep(ArrivalShots.FIRE - 0.1, ArrivalShots.FIRE, time) * (1.0 - smoothstep(ArrivalShots.VIEW + 1.0, ArrivalShots.END - 1.0, time))
	var heard := 1.0 - _frame.dark if films(_player) else 0.0
	Voice.hold(_fire, FIRE_VOLUME * inside * heard, 1.0)
	Voice.hold(_wind, WIND_VOLUME * (1.0 - inside) * heard, 0.68)


func _possible() -> bool:
	return not _world.two_players() and not _world.race.active() and not _world.players[0].aloft()


## Has the car arrived?
func _watch() -> void:
	var player := _world.players[0]
	var here := _site.to_local(player.car.global_position)
	if here.length() > AWAY:
		_armed = true
		_still = 0.0
		_show_the_way(player)
		return
	var stopped := ChaletGrounds.COURT.has_point(Vector2(here.x, here.z)) and player.car.linear_velocity.length() < AT_REST and not player.car.freeze
	_still = _still + BETWEEN_LOOKS if stopped else 0.0
	if (_armed or _world.voyage.driving()) and _still > PAUSE and _possible() and not _world.towing.busy() and _site.visible:
		_begin(player)


func _show_the_way(player: Player) -> void:
	if not _possible() or not _site.visible:
		return
	var advice := _guide.review(player, player.car.global_basis.z.dot(_world.road_path.forward(player.index)) > 0.0)
	if advice != "":
		player.camera.caption.announce(advice)


func _begin(player: Player) -> void:
	_player = player
	_armed = false
	_keyboard = player.car.keyboard
	player.car.keyboard = false
	player.car.retained = true
	time = -SETTLING
	stage = DARKENING


## In the dark: the trip is filed, the car parked, the host at the door.
func _open() -> void:
	_trip = _player.recorder.settle()
	_world.logbook.turn_page(_player.recorder)
	_journey = _world.voyage.finish()
	if _journey:
		_trip = _journey.trip
	var frame := ChaletSite.frame()
	_world.placement.park(_player, {position = frame * ArrivalShots.CAR, heading = frame.basis.x, half_width = 0.0})
	_host = ChaletHost.new()
	_host.position = ArrivalShots.HOST
	_site.add_child(_host)
	var fill := OmniLight3D.new()
	fill.omni_range = 6.5
	fill.light_color = Color(1.0, 0.94, 0.86)
	fill.light_energy = lerpf(1.1, 0.7, _world.day_cycle.lamps_on)
	_host.add_child(fill)
	fill.top_level = true
	fill.global_position = _site.global_transform * FILL
	_write_lines()
	_skip.text = tr("Skip")
	_frame.locate([ChaletSite.NAME.to_upper(), _world.day_cycle.text()])
	stage = PLAYING
	arrived.emit(_trip)


func _write_lines() -> void:
	var welcome := tr("Welcome! Did you have a good trip?")
	if not _player.car.damage.is_new():
		welcome = tr("Welcome! Oh dear, what happened to your car?")
	var view := tr("And here is the view we were promised.")
	if _world.day_cycle.lamps_on > 0.5:
		view = tr("Tomorrow morning, the mountains will be right there, in front of us.")
	_lines = [
		[tr("There it is, at the end of the lane: our chalet."), 1.4, 6.0],
		[welcome, ArrivalShots.DOOR + 0.6, ArrivalShots.KEYS - 0.2],
		[tr("Here are the keys. The fire is lit: make yourselves at home."), ArrivalShots.KEYS + 0.3, ArrivalShots.FIRE - 0.2],
		[tr("It smells of pine and wood smoke."), ArrivalShots.FIRE + 0.4, ArrivalShots.VIEW - 0.1],
		[view, ArrivalShots.VIEW + 1.0, ArrivalShots.END - 1.2],
	]


## What the host does, and when the figures come.
func _direct() -> void:
	var camera := Vector3(3.9, 0, -18.2) if time < ArrivalShots.KEYS else Vector3(1.25, 0, -15.6)
	var way := camera - ArrivalShots.HOST
	_host.rotation.y = atan2(way.x, way.z)
	var motion := ChaletHost.STAND
	if time > ArrivalShots.KEYS + 0.2:
		motion = ChaletHost.GIVE
	elif time > ArrivalShots.DOOR + 3.2:
		motion = ChaletHost.TALK
	elif time > ArrivalShots.DOOR + 0.3:
		motion = ChaletHost.WAVE
	if not _host.is_playing(motion):
		_host.play(motion)
	if _card == null and time > ArrivalShots.END:
		_show_card()


func _show_card() -> void:
	if _trip.distance < Logbook.SHORTEST:  # nothing to be told
		stage = LEAVING
		return
	_card = TripCard.new(_trip, _journey, _world)
	_card.closed.connect(go_on)
	_frame.add_child(_card)
	Settings.pointer.useful = true


## To the figures, then to the car.
func go_on() -> void:
	if stage != PLAYING or time < 0.0:
		return
	if _card:
		stage = LEAVING
	else:
		time = ArrivalShots.END


func _give_back() -> void:
	_clear()
	_player.camera.reposition()
	_player.camera.caption.announce(tr("You are at home here. Drive on whenever you like."))


## The player has gone elsewhere, or someone else joins in.
func _leave_at_once() -> void:
	_armed = false
	if stage != WAITING:
		_clear()
		_frame.dark = 0.0


func _clear() -> void:
	stage = WAITING
	_still = 0.0
	if _host:
		_host.queue_free()
		_host = null
	if _card:
		_card.queue_free()
		_card = null
		Settings.pointer.useful = _world.menu.is_open
	_player.car.retained = false
	_player.car.keyboard = _keyboard
	_player.hud.visible = not _world.menu.is_open


func _unhandled_input(e: InputEvent) -> void:
	if stage == PLAYING and not e.is_echo() and e.is_action_pressed("ui_accept"):
		go_on()
		get_viewport().set_input_as_handled()
