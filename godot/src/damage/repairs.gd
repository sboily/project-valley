class_name Repairs
extends Node
## A player whose car has broken down: the lorry can be called (towing.gd); in a race, with two players or far from any garage,
## someone repairs the car on the spot, which takes a while.

const STOPPED := 0.6  ## below this speed, someone can come (m/s)
const IN_RACE := 12.0  ## what a breakdown costs in a race (s)
const ON_THE_SPOT := 6.0  ## otherwise (s)

var player: Player
var remaining := 0.0  ## until the car is repaired on the spot (s)
var _world: World
var _broken := false


func install(world: World, player_: Player) -> void:
	_world = world
	player = player_
	process_mode = Node.PROCESS_MODE_PAUSABLE
	player.hud.add_child(DamageDisplay.new(self))


func damage() -> Damage:
	return player.car.damage


func is_stopped() -> bool:
	return player.car.linear_velocity.length() < STOPPED


func _physics_process(delta: float) -> void:
	var broken := damage().broken_down()
	if broken != _broken:
		_broken = broken
		player.car.signals.hazard = broken
		remaining = IN_RACE if _world.race.active() else ON_THE_SPOT
	if not broken or _world.towing.busy() or _world.towing.possible() or not is_stopped():
		return
	remaining -= delta
	if remaining <= 0.0:
		damage().patch_up()


## The key of the filling stations calls the lorry as well. True if there is something to repair before anything else.
func act() -> bool:
	if not damage().broken_down():
		return false
	if is_stopped():
		_world.towing.call_lorry(player)
	return true


## What the driver must read: [key, text], or nothing.
func instruction() -> Array:
	if not damage().broken_down() or _world.towing.busy():
		return []
	if not is_stopped():
		return ["", tr("Breakdown: coast to a safe place")]
	if _world.towing.possible():
		return [Settings.controls.hint("refuel", player.seat), tr("Breakdown: call the breakdown lorry")]
	return ["", tr("Repair on the spot: %d s") % ceili(remaining)]
