class_name FuelStations
extends RefCounted
## The filling stations of the route, as a player sees them: the pump within reach, the next one to go to. They come
## from route.json, written by the workshop.

const REACH := 2.6  ## length of the hose, from the side of the car to the pump (m)


class Pump:
	var spot: Vector3  ## in the world, see World.offset
	var side: float  ## of the car: 1 on the left, -1 on the right


var _world: World
var _player: Player


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player


func _all() -> Array:
	return _world.route.get("stations", [])


static func _place(pump: Array) -> Vector3:
	return Vector3(pump[0], pump[1], pump[2])


## The pump nearest to the side of the car, if the hose reaches it; otherwise nothing.
func pump_in_reach() -> Pump:
	var car := _player.car
	var to_car := car.global_transform.affine_inverse()
	var found: Pump = null
	var shortest := REACH
	for station: Dictionary in _all():
		for pump: Array in station.pumps:
			var spot := _place(pump)
			if spot.distance_squared_to(_player.world_position()) > 100.0:
				continue
			var p := to_car * (spot - _world.offset)
			var distance := Vector2(maxf(absf(p.x) - car.half_size.x, 0.0), maxf(absf(p.z - car.middle) - car.half_size.y, 0.0)).length()
			if distance < shortest and absf(p.y) < 2.0:
				shortest = distance
				found = Pump.new()
				found.spot = spot
				found.side = 1.0 if p.x >= 0.0 else -1.0
	return found


## The player is driving past one.
func is_close() -> bool:
	return _all().any(func(station: Dictionary) -> bool: return _place(station.pumps[0]).distance_squared_to(_player.world_position()) < 1600.0)


## There is none along the side roads: the one of the route nearest to where this one starts.
func _from_side_road() -> Dictionary:
	var found := {}
	for station: Dictionary in _all():
		var distance := _player.road_km() + absf(float(station.km) - _player.route_km())
		if found.is_empty() or distance < found.km:
			found = {name = station.name, km = distance, behind = false}
	return found


## Station to go to: the next one ahead, or the one just passed if the other is too far for what is left.
## {name, km: distance by road, behind}, or nothing.
func upcoming() -> Dictionary:
	if _player.road().is_branch():
		return _from_side_road()
	var road := _world.road_path.forward(_player.index)
	var direction := signf(road.dot(_player.car.global_basis.z))
	var found := {}
	var lowest := INF
	for station: Dictionary in _all():
		var ahead := (float(station.km) - _player.km()) * direction
		var score := ahead if ahead > -0.02 else 1000.0 - ahead
		if absf(ahead) > _player.fuel.range_km() * 0.9:
			score += 2000.0
		if score < lowest:
			lowest = score
			found = {name = station.name, km = absf(ahead), behind = ahead <= -0.02}
	return found
