class_name TripRecorder
extends Node
## Writes down what a player does with their car, step after step, in the trip under way (trip.gd). What the car does by itself
## does not count: on the lorry, or once the finish line of a race is crossed.

const MOVING := 0.5  ## below this speed, the car is standing (m/s)
const HARD := 6.0  ## slowing down more than this is a hard braking: things slide off the seats (m/s²)
const EASED := 3.0  ## the braking is over (m/s²)
const HELD := 0.3  ## for at least so long (s)
const SMOOTHING := 0.1  ## of the measured braking (s)
const BUMP := 2.0  ## a climb counts from this height on (m)

var player: Player
var trip := Trip.new()
var _world: World
var _speed := 0.0  ## at the previous step (m/s)
var _braking := 0.0  ## (m/s²)
var _held := 0.0  ## how long it has been hard (s)
var _height := INF  ## from which the present climb is measured (m)
var _stranded := false


func install(world: World, player_: Player) -> void:
	_world = world
	player = player_
	process_mode = Node.PROCESS_MODE_PAUSABLE
	player.car.struck.connect(_note_blow)
	player.fuel.paid.connect(_note_expense)
	begin()


## A new trip starts from here.
func begin(race := "") -> void:
	trip = Trip.new()
	trip.seat = player.seat
	trip.car = player.car.spec.key
	trip.race = race
	_speed = 0.0
	_height = INF


## Where the trip has got to, for whoever wants to read it now.
func settle() -> Trip:
	if trip.distance > 0.0:
		trip.to = _place()
	return trip


func _physics_process(delta: float) -> void:
	var car := player.car
	if car.spec.key != trip.car:
		_note_other_car()
	if car.freeze or car.driver or _world.towing.holds(car):
		_speed = 0.0
		_height = INF
		return
	var v := car.linear_velocity.length()
	_note_fuel(v, delta)
	_note_braking(v, delta)
	_speed = v
	if v < MOVING:
		return
	if trip.distance == 0.0:
		trip.began = Time.get_datetime_string_from_system()
		trip.from = _place()
	var height := player.world_position().y
	trip.sample(height, v)
	trip.distance += v * delta
	trip.duration += delta
	trip.top_speed = maxf(trip.top_speed, v)
	_note_climb(height)


## The logbook has one trip for each car.
func _note_other_car() -> void:
	_world.logbook.turn_page(self)


func _note_fuel(v: float, delta: float) -> void:
	var car := player.car
	if car.drivetrain.is_turning():
		trip.litres += player.fuel.litres_per_hour(v) / 3600.0 * delta
	var stranded := player.assistance.reason() != Assistance.NONE
	if stranded and not _stranded:
		trip.breakdowns += 1.0
	_stranded = stranded


## The brakes must be on: running into a wall is something else.
func _note_braking(v: float, delta: float) -> void:
	_braking = lerpf(_braking, (_speed - v) / delta, 1.0 - exp(-delta / SMOOTHING))
	if _braking < EASED or player.car.brake < 0.3:
		_held = 0.0
	elif _braking > HARD and _held < HELD:
		_held += delta
		if _held >= HELD:
			trip.brakings += 1.0


## Small ups and downs are left out.
func _note_climb(height: float) -> void:
	if _height == INF or height < _height - BUMP:
		_height = height
	elif height > _height + BUMP:
		trip.climb += height - _height
		_height = height


func _note_blow(blow: Blow) -> void:
	if blow.change > Damage.HARMLESS:
		trip.impacts += 1.0
		trip.hardest = maxf(trip.hardest, blow.change)


func _note_expense(amount: float) -> void:
	trip.spent += amount


## Name of the nearest village, or the kilometre of the route.
func _place() -> String:
	var here := _world.place_name_at(player.world_position())
	return here if here != "" else "km %d" % roundi(player.road_km())
