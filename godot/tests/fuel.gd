extends "res://tests/support/game_test.gd"
## Fuel: consumption, refill at each station, running dry and the breakdown lorry, "never" setting.
## GAME_TEST=1 FUEL=2 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/fuel.gd --
## [FOLDER: screenshots, with a window]

const FROM_PUMP := 1.15  ## between the side of the car and the pump (m)
const ON_SAME_ISLAND := 3.0  ## between two pumps (m)
const STRAIGHT := 45.0  ## kilometre of a straight line: nobody holds the wheel here

var car: RigidBody3D
var fuel: Node3D  ## player 1's


func run() -> void:
	folder = picture_folder()
	open_world(48.1)
	car = world.car
	fuel = world.players[0].fuel
	await _settle()
	car.keyboard = false
	await steps(120)
	verify("start with half a tank", absf(fuel.share() - 0.5) < 0.01 and car.drivetrain.running)
	for station: Dictionary in world.route.stations:  # on both sides of a pump, both ways
		await _refuel_at(station, 0, 1.0)
		await _refuel_at(station, station.pumps.size() - 1, -1.0)
	await _drive_off_while_refuelling()
	await _jump_while_refuelling()
	await _press_key_far_from_pumps()
	await _run_dry()
	await _call_assistance()
	await _drive_for_nothing()


## With pictures to take, all the scenery has to be there.
func _settle() -> void:
	if folder == "":
		await wait_for_ground()
	else:
		await wait_for_scenery()


## Counted in physics steps, like everything here: the same with or without a window.
func _press_fuel_key() -> void:
	gestures.hold_key(KEY_E)
	await steps(4)
	gestures.release_key(KEY_E)
	await steps(4)


func _hold_with_handbrake() -> void:
	car.gas = 0.0
	car.brake = 0.0  # the foot brake would engage reverse at a standstill
	car.handbrake = 1.0


func _full_throttle() -> void:
	car.handbrake = 0.0
	car.brake = 0.0
	car.gas = 1.0


func _speed() -> float:
	return car.linear_velocity.length()


## The nozzle is back on the pump and the engine runs.
func _is_driving() -> bool:
	return fuel.state == fuel.DRIVING and car.drivetrain.running and not fuel._hose.visible


func _pump_place(station: Dictionary, pump: int) -> Vector3:
	var place: Array = station.pumps[pump]
	return Vector3(place[0], place[1], place[2])


## Direction of the island of a pump: towards the other pump that stands on it or, if it is alone, along the road.
func _along_island(station: Dictionary, pump: int) -> Vector3:
	var place := _pump_place(station, pump)
	for other: int in station.pumps.size():
		var along := _pump_place(station, other) - place
		if other != pump and along.length() < ON_SAME_ISLAND:
			return along.normalized() * signf(other - pump)
	var here := roundi(float(station.km) * 1000.0 / float(world.route.step))
	return (world.points[here + 1] - world.points[here]).slide(Vector3.UP).normalized()


## Parks the car next to a pump: side = 1 or -1, on one side of the island or the other.
func _park(station: Dictionary, pump: int, side: float) -> void:
	var heading := _along_island(station, pump) * side
	var right := heading.cross(Vector3.UP).normalized()
	var place: Vector3 = _pump_place(station, pump) + right * (car.half_size.x + FROM_PUMP) - heading * car.middle + Vector3.UP * 0.15
	world.placement.set_down({position = place, heading = heading, half_width = 1.0})
	await _settle()
	_hold_with_handbrake()
	await steps(180)


# ------------------------------------------------------------------ at the pump

func _refuel_at(station: Dictionary, pump: int, side: float) -> void:
	var full: float = car.spec.tank
	await _park(station, pump, side)
	fuel.litres = full * 0.9
	await steps(40)
	var near: bool = fuel.pump != null and car.global_basis.y.y > 0.97
	if not near:
		var seen: Vector3 = car.global_transform.affine_inverse() * (_pump_place(station, pump) - world.offset)
		print("         failed: pump seen from the car ", seen, ", upright ", car.global_basis.y.y, ", speed ", _speed())
	await _press_fuel_key()
	await steps(40)
	var flows: bool = fuel.state == fuel.REFUELLING and not car.drivetrain.running and fuel._hose.visible
	if pump == 0:
		await photo("refuel_%d" % roundi(station.km))
	await happens_within(15.0, func() -> bool: return fuel.state == fuel.DRIVING)
	verify("%s, pump %d: within reach (%s), fuel flows (%s), stops when full (%.1f L), the engine starts again (%s)" % [
		station.name, pump + 1, near, flows, fuel.litres, car.drivetrain.running],
		near and flows and absf(fuel.litres - full) < 0.05 and car.drivetrain.running)
	if pump == 0:
		await photo("receipt_%d" % roundi(station.km))


func _drive_off_while_refuelling() -> void:
	fuel.litres = 10.0
	await steps(40)
	await _press_fuel_key()
	await steps(120)
	var before: float = fuel.litres
	_full_throttle()
	await steps(300)
	verify("accelerating hangs up the nozzle and the car sets off (%.1f L, %.0f km/h)" % [fuel.litres, _speed() * 3.6],
		before > 11.0 and _is_driving() and _speed() > 1.0)


func _jump_while_refuelling() -> void:
	await _park(world.route.stations[1], 1, 1.0)
	fuel.litres = 20.0
	await steps(40)
	await _press_fuel_key()
	await steps(80)
	var was_refuelling: bool = fuel.state == fuel.REFUELLING
	world.placement.go_to(30.0)
	await _settle()
	await steps(180)
	verify("leaving through the map while refuelling hangs up the nozzle", was_refuelling and _is_driving())


func _press_key_far_from_pumps() -> void:
	_hold_with_handbrake()
	world.placement.go_to(STRAIGHT)
	await _settle()
	await steps(120)
	var before: float = fuel.litres
	await _press_fuel_key()
	verify("far from the pumps, the key does nothing", fuel.state == fuel.DRIVING and fuel.litres <= before)


# ------------------------------------------------------------------ out of fuel

func _run_dry() -> void:
	fuel.litres = car.spec.tank * 0.06
	await photo("reserve")
	_full_throttle()
	await steps(480)
	fuel.litres = 0.02
	await steps(180)
	var before := _speed()
	await steps(240)
	verify("out of fuel: the engine stops and the car slows down (%.0f then %.0f km/h)" % [before * 3.6, _speed() * 3.6],
		not car.drivetrain.running and fuel.broken_down() and _speed() < before and car.drivetrain.rpm < 50.0)


func _call_assistance() -> void:
	_hold_with_handbrake()
	await happens_within(10.0, func() -> bool: return _speed() < 0.3)
	await photo("out_of_fuel")
	await _press_fuel_key()
	verify("the key calls the breakdown lorry", world.towing.busy())
	await happens_within(20.0, func() -> bool: return not world.towing.busy())
	await steps(120)
	verify("which brings 10 litres, and the engine starts again", absf(fuel.litres - fuel.BACKUP) < 0.2 and car.drivetrain.running)


func _drive_for_nothing() -> void:
	settings.adjust("fuel_use", 0)
	world.placement.go_to(STRAIGHT)
	await _settle()
	fuel.litres = 5.0
	_full_throttle()
	await steps(600)
	verify("\"never\" setting: nothing is used (%.2f L), no gauge, the car drives (%.0f km/h, km %.2f)" % [fuel.litres, _speed() * 3.6, world.players[0].km()],
		fuel.litres == 5.0 and not fuel._display.visible and _speed() > 5.0)
