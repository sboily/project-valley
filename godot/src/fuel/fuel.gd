class_name Fuel
extends Node3D
## Fuel: what the engine burns, the gauge, the pumps of the filling stations, running dry and roadside assistance.
##
## Fuel use comes from the power the engine really delivers (drivetrain.gd): it goes up on climbs and at high speed, and
## stops downhill with the throttle closed. The "Fuel" setting leaves it as it is, speeds it up so that the trip takes a
## refill, or does without it. Each car keeps its own level, remembered from one game to the next.

signal noise(sound: String)  ## sound to play once, see car_sounds.gd
signal paid(amount: float)  ## at a pump (€)

enum {DRIVING, REFUELLING, WAITING, STARTING}  ## driving, nozzle in the tank, assistance on its way, starter

const PRICE := {"SP98": 1.879, "SP95-E10": 1.799, "Diesel": 1.719}  ## the same as on the signs of the stations (workshop, village/)
const ENERGY := {"SP98": 3.3, "SP95-E10": 3.2, "Diesel": 4.2}  ## work delivered by the engine per litre burnt, its own friction included (kWh)
const IDLING := {"SP98": 500.0, "SP95-E10": 500.0, "Diesel": 900.0}  ## torque of the engine (N·m) that burns a litre per hour when idling
const FLOW := 3.2  ## litres per second: five times faster than a real pump
const RESERVE := 0.12  ## share of the tank at which the warning lamp comes on
const FULL := 0.995  ## share of the tank above which there is no point in refuelling
const BACKUP := 10.0  ## litres brought by the assistance
const ASSISTANCE_DELAY := 3.5  ## (s)
const STARTER_TIME := 0.75  ## (s)
const TICKET_TIME := 7.0  ## (s)
const RHYTHM := 0.1  ## between two looks for a pump (s)
const STOPPED := 0.6  ## below this speed one can refuel (m/s)

var litres := 30.0
var state := DRIVING
var served := 0.0  ## litres taken since the nozzle went in
var average := 12.0  ## real fuel use over the last kilometres (L per 100 km), before the setting speeds it up
var pump: FuelStations.Pump  ## within reach, or nothing
var stations: FuelStations
var player: Player
var _world: World
var _car: Car
var _key := ""  ## car whose level this is
var _action_time := 0.0  ## time left before the assistance or the starter has done its work (s)
var _wait := 0.0
var _ticket := ""  ## last refill, shown for a few seconds
var _ticket_time := 0.0
var _warned := false
var _hose := PumpHose.new()
var _display: FuelDisplay


func install(world: World, player_: Player) -> void:
	_world = world
	player = player_
	_car = player.car
	process_mode = Node.PROCESS_MODE_PAUSABLE
	stations = FuelStations.new(world, player)
	world.scenery.add_child(_hose)
	_display = FuelDisplay.new(self)
	player.hud.add_child(_display)
	_car.stopped_car.connect(func() -> void:  # moved elsewhere with the nozzle in
		if state == REFUELLING:
			_hang_up())
	Settings.change.connect(_review)
	_review()


## Player 2 leaves: so does their hose.
func _exit_tree() -> void:
	if is_instance_valid(_hose):
		_hose.queue_free()


## Name of the tank in the settings: each player has their own.
func _tank_name() -> String:
	return _key if player.seat == 0 else _key + "_2"


## Share of the real fuel use kept by the setting; 0: fuel does not count, as during a race.
func factor() -> float:
	return 0.0 if _world.race.active() else Settings.FUEL_RATES[Settings.value("fuel_use")][1]


func share() -> float:
	return litres / float(_car.spec.tank)


## Kilometres left at the rate of the last ones.
func range_km() -> float:
	return litres / maxf(average * factor(), 0.5) * 100.0


func broken_down() -> bool:
	return litres <= 0.0


func fuel_type() -> String:
	return _car.spec.fuel_type


## Price of what has been taken (€).
func amount() -> float:
	return served * float(PRICE[fuel_type()])


## The player changed car or setting.
func _review() -> void:
	var spec := _car.spec
	if spec.key != _key:
		_put_away()
		_key = spec.key
		litres = clampf(float(Settings.tanks.get(_tank_name(), spec.tank * 0.5)), 0.0, spec.tank)
		average = spec.consumption
		_ticket_time = 0.0  # of the other car
		_warned = share() < RESERVE
	if factor() == 0.0:
		_put_away()
		_car.drivetrain.running = true
	_display.visible = factor() > 0.0


func _physics_process(delta: float) -> void:
	_ticket_time -= delta
	if factor() == 0.0 or _car.freeze:
		return
	var v := _car.linear_velocity.length()
	_wait -= delta
	if _wait <= 0.0:
		_wait = RHYTHM
		pump = stations.pump_in_reach() if v < STOPPED else null
		Settings.tanks[_tank_name()] = snappedf(litres, 0.01)
	match state:
		DRIVING:
			_burn(delta, v)
			_warn()
		REFUELLING:
			_fill(delta, v)
		WAITING:
			_action_time -= delta
			if _action_time <= 0.0:
				litres = BACKUP
				_start_engine()
		STARTING:
			_action_time -= delta
			if _action_time <= 0.0:
				_car.drivetrain.running = true
				state = DRIVING


func _burn(delta: float, v: float) -> void:
	if not _car.drivetrain.running:
		if litres > 0.0:
			_start_engine()
		return
	var spec := _car.spec
	var burnt := minf(litres_per_hour(v) / 3600.0 * delta * factor(), litres)
	litres -= burnt
	average = clampf(average + (burnt / factor() * 1e5 - average * v * delta) / 4000.0, spec.consumption * 0.4, spec.consumption * 4.0)
	if litres <= 0.0:
		_car.drivetrain.running = false
		noise.emit("chime")


## What the engine burns at this moment, in reality.
func litres_per_hour(v: float) -> float:
	var spec := _car.spec
	var drivetrain := _car.drivetrain
	var cut_off := _car.gas < 0.03 and v > 6.0 and drivetrain.gear > 0  # engine braking: injection cuts off
	var idling: float = 0.0 if cut_off else spec.torque / float(IDLING[fuel_type()]) * drivetrain.rpm / spec.idle
	return maxf(drivetrain.power / 1000.0 / float(ENERGY[fuel_type()]), idling)


## A chime when the level reaches the reserve.
func _warn() -> void:
	var low := share() < RESERVE
	if low and not _warned and not broken_down():
		noise.emit("chime")
	_warned = low


# ------------------------------------------------------------------ at the pump

## "Refuel" key: take the nozzle, hang it up, or call for assistance when out of fuel.
func act() -> void:
	if factor() == 0.0 or _car.freeze:
		return
	if state == REFUELLING:
		_hang_up()
	elif state == DRIVING and can_refuel():
		_take_nozzle()
	elif state == DRIVING and broken_down() and _car.linear_velocity.length() < STOPPED:
		state = WAITING
		_action_time = ASSISTANCE_DELAY


## A garage has the car: at least this share of its tank is full.
func top_up(least: float) -> void:
	_put_away()
	litres = maxf(litres, least * float(_car.spec.tank))
	_car.drivetrain.running = true


func can_refuel() -> bool:
	return pump != null and share() < FULL


func _take_nozzle() -> void:
	state = REFUELLING
	served = 0.0
	_ticket = ""
	_car.drivetrain.running = false
	_hose.connect_to(_car, pump, _world.offset)
	noise.emit("clunk")


func _fill(delta: float, v: float) -> void:
	var taken := minf(FLOW * delta, float(_car.spec.tank) - litres)
	litres += taken
	served += taken
	if taken <= 0.0 or v > 0.8 or _car.gas > 0.15:  # full, or the driver sets off again
		_hang_up()


func _hang_up() -> void:
	noise.emit("clunk")
	_ticket = tr("%s L of %s: €%s") % [L10n.number(served, 2), tr(fuel_type()), L10n.number(amount(), 2)]
	_ticket_time = TICKET_TIME
	paid.emit(amount())
	_start_engine()


func _start_engine() -> void:
	_put_away()
	state = STARTING
	_action_time = STARTER_TIME
	noise.emit("starter")


func _put_away() -> void:
	state = DRIVING
	_hose.visible = false


## What the driver must read: [key, text], or nothing.
func instruction() -> Array:
	if _car.damage.broken_down():  # that comes first, see repairs.gd
		return []
	var key := Settings.controls.hint("refuel", player.seat)
	match state:
		REFUELLING:
			return [key, tr("Stop, or accelerate to drive off")]
		WAITING:
			return ["", tr("Assistance is on its way with a jerrycan…")]
		STARTING:
			return []
	if can_refuel():
		return [key, tr("Fill up with %s") % tr(fuel_type())]
	if broken_down():
		if _car.linear_velocity.length() < STOPPED:
			return [key, tr("Out of fuel: call for assistance (%d litres)") % int(BACKUP)]
		return ["", tr("Out of fuel: coast to a safe place")]
	if _ticket_time > 0.0:
		return ["", _ticket]
	if share() < 0.9 and _car.linear_velocity.length() < 14.0 and stations.is_close():
		return ["", tr("Fuel station: stop beside a pump")]
	return []
