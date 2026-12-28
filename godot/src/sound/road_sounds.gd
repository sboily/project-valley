class_name RoadSounds
extends Node
## The other cars: the traffic, the opponents of a race, the horns of alarmed drivers and distant crashes. The pitch
## rises as they approach and drops as they move away.
##
## They are played only once, even with two players: Godot makes them heard from both cameras.

const BUS := "Ambience"  ## player 1's, see mixer.gd
const PASSERS := 8  ## traffic cars heard at the same time
const RIVALS := 5  ## and opponents of a race
const HORNS := 3
const REACH := 150.0  ## beyond this they can no longer be heard (m)
const SOUND_SPEED := 340.0  ## (m/s)
const CLOSE := 7.0  ## a crash closer than this to a player is their own (m)


## A sound that follows a car, for as long as it is among the nearest.
class Follower extends AudioStreamPlayer3D:
	var followed: RigidBody3D
	var engine_speed := 1.0  ## at which the loop was recorded (rpm)


var _world: World
var _passers: Array[Follower] = []
var _rivals: Array[Follower] = []
var _horns: Array[Follower] = []
var _engines := {}  ## type of engine -> [loop, engine speed]
var _crash: AudioStreamPlayer3D


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in HORNS:
		_horns.append(_add("horn_car", 20.0, 450.0))
	for i in PASSERS:
		_passers.append(_add("pass_by"))
	for i in RIVALS:
		_rivals.append(_add("pass_by", 5.0))
	_crash = _add("impact_2", 14.0)
	world.traffic.accident.connect(_play_crash)


func _add(sound: String, unit_size := 7.0, reach := REACH) -> Follower:
	var player := Follower.new()
	player.stream = Voice.load_sound(sound)
	player.bus = BUS
	player.unit_size = unit_size
	player.max_distance = reach
	player.attenuation_filter_cutoff_hz = 20500.0
	add_child(player)
	return player


## Everything stops before quitting, otherwise Godot reports sounds still playing.
func _exit_tree() -> void:
	for player in get_children():
		player.stop()


func is_horn_heard() -> bool:
	return _horns.any(func(player: Follower) -> bool: return player.playing)


func is_opponent_heard() -> bool:
	return _rivals.any(func(player: Follower) -> bool: return player.playing)


func _process(delta: float) -> void:
	_play_traffic()
	_play_opponents()
	_play_horns(delta)


func _play_crash(car: RigidBody3D) -> void:
	var is_far := func(player: Player) -> bool: return car.global_position.distance_to(player.car.global_position) > CLOSE
	if _world.players.all(is_far):
		_crash.global_position = car.global_position
		_crash.play()


# ------------------------------------------------------------------ who is heard, and how

## The player nearest to a car: they are the one who mostly hears it.
func _listener(car: RigidBody3D) -> Player:
	var players := _world.players
	var from := func(player: Player) -> float: return car.global_position.distance_squared_to(player.camera.global_position)
	return players[0] if players.size() == 1 or from.call(players[0]) <= from.call(players[1]) else players[1]


## Change of pitch caused by the speed of a car, relative to whoever hears it.
func _doppler(car: RigidBody3D, velocity: Vector3) -> float:
	var player := _listener(car)
	var away := (velocity - player.car.linear_velocity).dot((car.global_position - player.camera.global_position).normalized())
	return SOUND_SPEED / maxf(SOUND_SPEED + away, 200.0)


## Gives the nearest cars to the players of sounds. Those already followed keep theirs. Returns the players that have
## just changed car.
func _share_out(cars: Array, players: Array[Follower]) -> Array[Follower]:
	var distances := {}
	for car: RigidBody3D in cars:
		var distance := car.global_position.distance_to(_listener(car).camera.global_position)
		if distance < REACH:
			distances[car] = distance
	var nearest: Array = distances.keys()
	nearest.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return distances[a] < distances[b])
	nearest.resize(mini(nearest.size(), players.size()))
	for player in players:
		if is_instance_valid(player.followed) and player.followed in nearest:
			nearest.erase(player.followed)
		else:
			player.followed = null
	var changed: Array[Follower] = []
	for player in players:
		if player.followed == null and not nearest.is_empty():
			player.followed = nearest.pop_front()
			changed.append(player)
	return changed


func _play_traffic() -> void:
	_share_out(_world.traffic.traffic_cars, _passers)
	for player in _passers:
		var car := player.followed as TrafficCar
		if car == null:
			Voice.hold(player, 0.0, 1.0)
			continue
		var velocity := car.current_velocity()
		var v := velocity.length()
		player.global_position = car.global_position + Vector3.UP * 0.5
		var pitch := (0.62 + v / 50.0) * (0.86 if car.model == TrafficCar.VAN else 1.0)
		Voice.hold(player, clampf(v / 18.0, 0.0 if car.has_crashed() else 0.07, 1.3), pitch * _doppler(car, velocity))


## A loop of their own engine, tuned to its speed.
func _play_opponents() -> void:
	for player in _share_out(_world.race.cars(), _rivals):
		player.stop()
		var loop := _middle_loop((player.followed as Car).spec.sound)
		player.stream = loop[0]
		player.engine_speed = loop[1]
	for player in _rivals:
		var car := player.followed as Car
		if car == null:
			Voice.hold(player, 0.0, 1.0)
			continue
		player.global_position = car.global_position + Vector3.UP * 0.5
		Voice.hold(player, 0.45 + 0.55 * car.gas, car.drivetrain.rpm / player.engine_speed * _doppler(car, car.linear_velocity))


## The loop under load at medium speed, for a type of engine: [sound, engine speed].
func _middle_loop(engine: String) -> Array:
	if not _engines.has(engine):
		var speeds := Voice.engine_speeds(engine)
		var middle := speeds[speeds.size() * 3 / 5]
		_engines[engine] = [Voice.load_sound("%s_%d_on" % [engine, middle]), float(middle)]
	return _engines[engine]


## Alarmed drivers (traffic.gd): each one keeps the horn it was given until it falls silent.
func _play_horns(delta: float) -> void:
	for car in _world.traffic.traffic_cars:
		if car.horn and _horns.all(func(player: Follower) -> bool: return player.followed != car):
			for player in _horns:
				if player.followed == null:
					player.followed = car
					break
	for player in _horns:
		if not is_instance_valid(player.followed):
			player.followed = null
			Voice.honk(player, false, 0.0, 1.0, delta)
			continue
		var car := player.followed as TrafficCar
		player.global_position = car.global_position + Vector3.UP * 0.6
		var pitch := 0.82 if car.model == TrafficCar.VAN else 0.94 + 0.05 * car.model
		Voice.honk(player, car.horn, 1.0, pitch * _doppler(car, car.global_basis.z * car.v), delta)
		if not car.horn and not player.playing:
			player.followed = null
