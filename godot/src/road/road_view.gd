class_name RoadView
extends RefCounted
## What an autopilot sees of the other cars, ahead of it or beside it.

const BEHIND := 9.0  ## it also minds those that have just been overtaken, up to this distance (m)


## Another car, as seen from the autopilot's.
class Neighbour:
	var distance: float  ## ahead, along the road (m)
	var n: float  ## offset from the centre line (m)
	var speed: float  ## in the autopilot's direction (m/s)
	var length: float  ## half lengths of the two cars, together (m)
	var width: float  ## half widths of the two cars, together (m)

	func is_oncoming() -> bool:
		return speed < -2.0

	## Speed possible at an offset from the centre line with this car around; negative: impossible to go there.
	## own_n, own_speed: those of the autopilot.
	func speed_beside(place: float, own_n: float, own_speed: float) -> float:
		var touches := absf(place - n) < width + 0.25
		if absf(distance) < length + 0.6:  # side by side: neither onto it, nor to its other side
			return -20.0 if (touches or (n - own_n) * (n - place) < 0.0) and absf(place - own_n) > 0.3 else INF
		if distance < 0.0 or not touches:
			return INF
		var headway := distance - length
		if is_oncoming():
			return -10.0 if headway < (own_speed - speed) * 3.6 + 10.0 else INF
		return speed + (headway - 2.5 - 0.25 * maxf(speed, 0.0)) / 1.3


static func around(driver: Driver) -> Array[Neighbour]:
	var found: Array[Neighbour] = []
	var world := driver.world
	if world.race.active():
		_add_racers(found, driver)
	elif world.two_players():
		_add_other_player(found, driver)
	_add_traffic(found, driver)
	return found


## How far it minds the racers (m).
static func _reach(driver: Driver) -> float:
	return 18.0 + driver.v * 2.6


static func _add(found: Array[Neighbour], driver: Driver, u: float, n: float, speed: float, half_size: Vector2, reach: float) -> void:
	var distance := (u - driver.u) * driver.direction * driver.road_path.spacing
	if distance <= -BEHIND or distance >= reach:
		return
	var other := Neighbour.new()
	other.distance = distance
	other.n = n
	other.speed = speed
	other.length = driver.car.half_size.y + half_size.y
	other.width = driver.car.half_size.x + half_size.x
	found.append(other)


static func _add_racers(found: Array[Neighbour], driver: Driver) -> void:
	for racer in driver.world.race.racers:
		if racer.car != driver.car and not racer.gone:
			_add(found, driver, racer.driver.u, racer.driver.n, racer.driver.v, racer.car.half_size, _reach(driver))


static func _add_other_player(found: Array[Neighbour], driver: Driver) -> void:
	var players := driver.world.players
	var other := players[0].car if players[1].car == driver.car else players[1].car
	if other.global_position.distance_to(driver.car.global_position) < _reach(driver):
		var place := driver.road_path.locate(other.global_position + driver.world.offset, driver.u)
		_add(found, driver, place.x, place.y, _along_road(driver, other.linear_velocity, place.x), other.half_size, _reach(driver))


## The traffic, from further away: enough to see someone coming before overtaking.
static func _add_traffic(found: Array[Neighbour], driver: Driver) -> void:
	var sight := 30.0 + driver.v * 6.0
	var me := driver.car
	var road := driver.road_path
	for other in driver.world.traffic.traffic_cars:
		var gap := other.global_position - me.global_position
		if gap.length_squared() > sight * sight or gap.dot(me.global_basis.z) < -10.0:
			continue
		var place := road.locate(other.global_position + driver.world.offset, driver.u + driver.direction * gap.length() / road.spacing)
		if absf(place.y) < road.half_width(place.x) + 1.0:
			_add(found, driver, place.x, place.y, _along_road(driver, other.current_velocity(), place.x), other.half_size, sight)


static func _along_road(driver: Driver, velocity: Vector3, u: float) -> float:
	return velocity.dot(driver.road_path.forward(u)) * driver.direction
