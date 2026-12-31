class_name Assistance
extends Control
## A player who is stranded, because their car has broken down or has run out of fuel: they can call the breakdown lorry
## (towing.gd). Where it cannot come, in a race, with two players or far from any garage, someone helps them on the spot,
## which takes a while.

enum {NONE, OUT_OF_FUEL, BROKEN_DOWN}

const STOPPED := 0.6  ## below this speed, someone can come (m/s)
const IN_RACE := 12.0  ## what a breakdown costs in a race (s)
const ON_THE_SPOT := 6.0  ## otherwise (s)
const RHYTHM := 0.1  ## between two drawings (s)

var remaining := 0.0  ## until the car can drive on, when the lorry cannot come (s)
var _world: World
var _player: Player
var _last := NONE
var _wait := 0.0


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Why they are stranded. A breakdown comes first: fuel would be of no use.
func reason() -> int:
	if _player.car.damage.broken_down():
		return BROKEN_DOWN
	return OUT_OF_FUEL if _player.fuel.is_stranded() else NONE


func is_stopped() -> bool:
	return _player.car.linear_velocity.length() < STOPPED


func _physics_process(delta: float) -> void:
	var now := reason()
	if now != _last:
		_last = now
		_player.car.signals.hazard = now != NONE
		remaining = IN_RACE if _world.race.active() else ON_THE_SPOT
	if now == NONE or _player.aloft() or _world.towing.busy() or _world.towing.possible() or not is_stopped():
		return
	remaining -= delta
	if remaining > 0.0:
		return
	if now == BROKEN_DOWN:
		_player.car.damage.patch_up()
	else:
		_player.fuel.pour_jerrycan()


## The key of the filling stations calls the lorry as well. True if they are stranded: nothing else can be done with it.
func act() -> bool:
	if reason() == NONE:
		return false
	if is_stopped():
		_world.towing.call_lorry(_player)
	return true


## What the driver must read: [key, text], or nothing.
func instruction() -> Array:
	var now := reason()
	if now == NONE or _world.towing.busy():
		return []
	var broken := now == BROKEN_DOWN
	if not is_stopped():
		return ["", tr("Breakdown: coast to a safe place") if broken else tr("Out of fuel: coast to a safe place")]
	if _world.towing.possible():
		var call := tr("Breakdown: call the breakdown lorry") if broken else tr("Out of fuel: call the breakdown lorry (%d litres)") % int(Fuel.BACKUP)
		return [Settings.controls.hint("refuel", _player.seat), call]
	return ["", (tr("Repair on the spot: %d s") if broken else tr("A jerrycan is on its way: %d s")) % ceili(remaining)]


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = RHYTHM
		queue_redraw()


func _draw() -> void:
	var words := instruction()
	if not words.is_empty():
		KeyPlate.draw(self, words[0], words[1])
