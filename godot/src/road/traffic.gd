class_name Traffic
extends Node3D
## Traffic along the route, both ways. The cars (traffic_car.gd) follow their lanes (traffic_lanes.gd), keep their
## distances, brake behind the players and turn into real physics objects when hit.

signal accident(car: TrafficCar)  ## a car has just been hit

const FAR := 900.0  ## beyond this, a car leaves the road and starts again further on (m)
const APPEAR := 480.0  ## minimum distance for a car to appear while driving (m)
const ROOM := 40.0  ## no car appears closer than this to another one that drives freely (m)
const BETWEEN_REVIEWS := 0.25  ## of who comes and goes (s)
const CYCLE := 32.0  ## traffic lights: 17 s of green, 3 s of amber, then red, as in traffic_light.gdshader (s)
const GREEN_END := 17.0
const AMBER_END := 20.0
const ALERT := 3.4  ## facing the player, a driver gets alarmed when less time than this is left before the crash (s)


const GRID_ROOM := 35.0  ## before the start of a race, the others stop this much further from the cars on the grid (m)

## A player or a crashed car, as seen by the cars of a lane.
class Obstacle:
	var s: float  ## place along the lane (m)
	var speed: float  ## along the lane (m/s)
	var facing: float  ## 1: goes the way of the lane; -1: comes head-on
	var blocks: bool  ## would be hit
	var clearance: float  ## from the lane centre to the near edge of the obstacle
	var half_length: float  ## along the lane (m)


var traffic_cars: Array[TrafficCar] = []
var clock := 0.0  ## of the traffic lights (s)
var held_back := false:  ## nobody comes up behind the first player, parked in the lane for the film of a departure
	set(yes):
		held_back = yes
		for car: TrafficCar in traffic_cars.duplicate() if yes else []:
			if _is_held_back(car.lane, car.s):
				_remove(car)
var lanes := TrafficLanes.new()
var buses: BusService
var _turns: TurnOffs
var _zebras := ZebraStops.new()
var _world: World
var _darkness: Array[bool] = [false, false]  ## enough for headlights; enough for them to light up the road
var _cars: Array[Car] = []  ## the players', then those of the opponents in a race
var _players := 1  ## how many belong to players
var _route_users: Array = []  ## see _note_route_users
var _here: Array[PackedInt32Array] = []  ## for each of them, the nearest point of each lane
var _search := true  ## the places of the cars are unknown: they are looked for along all the lanes
var _filling := true  ## next placement: the road fills up at once, even very close
var _wait := 0.0
var _random := RandomNumberGenerator.new()


func install(world: World) -> void:
	GrenobleTraffic.align(lanes, world.points, world.route.step)
	_world = world
	_turns = TurnOffs.new(lanes, _may_take)
	buses = BusService.new(world, lanes)
	for stretch in world.stretches:
		if stretch.is_branch():
			_add_lanes(stretch)
	world.branches.joined.connect(_add_lanes)
	count_cars()
	_random.randomize()
	world.recentred.connect(func(d: Vector3) -> void:
		for car in traffic_cars:
			car.global_position -= d
			car.reset_physics_interpolation())


func _add_lanes(stretch: Stretch) -> void:
	_turns.add(stretch, lanes.read(Branches.folder(stretch.key) + "traffic.bin"))
	count_cars()


## Nobody drives up a road that the snow has shut.
func _may_take(stretch: Stretch) -> bool:
	return not (stretch.winter_gate > 0.0 and _world.season.winter)


## Empties the road; it fills up again around the player (start, jump on the map).
func restart() -> void:
	for car in traffic_cars:
		car.queue_free()
	traffic_cars.clear()
	_search = true
	_filling = true
	_wait = 0.0


## One more or one fewer player or opponent: the list is rebuilt.
func count_cars() -> void:
	_cars = _world.cars()
	_players = _world.players.size()
	_here.clear()
	for car in _cars:
		var nowhere := PackedInt32Array()
		nowhere.resize(lanes.points.size())
		_here.append(nowhere)
	_search = true
	_wait = 0.0


## Removes the cars too close to a place where a player's is about to be set down.
func clear_way(p: Vector3, radius: float) -> void:
	for car: TrafficCar in traffic_cars.duplicate():
		if car.global_position.distance_to(p - _world.offset) < radius:
			_remove(car)
	_wait = 0.0


func _remove(car: TrafficCar) -> void:
	traffic_cars.erase(car)
	car.queue_free()


func _process(_delta: float) -> void:
	Materials.named("lights").set_shader_parameter("clock", fposmod(clock, CYCLE * 100.0))


func _physics_process(delta: float) -> void:
	clock += delta
	_review_night()
	var wanted := _wanted_cars()
	if wanted == 0 and traffic_cars.is_empty():
		return
	_wait -= delta
	var review := _wait <= 0.0
	_locate_cars(review)
	if _players > 1:  # two players far apart: more road to fill
		wanted = roundi(wanted * (1.0 + minf(absf(_here[0][0] - _here[1][0]) * TrafficLanes.SPACING / (2.0 * FAR), 1.0)))
	if review:
		_wait = BETWEEN_REVIEWS
		_remove_lost_cars(wanted)
		buses.tell_time(BETWEEN_REVIEWS)
		if wanted > 0:
			_add_buses()
		_add_cars(wanted)
		_zebras.review(lanes, _world.passers_by.crossings_in_use())
	var obstacles := []
	for lane in lanes.points.size():
		obstacles.append(_obstacles(lane))
	_note_route_users()
	for lane in lanes.points.size():
		_drive_lane(lane, obstacles[lane], delta)
	for car in traffic_cars:
		if car.has_crashed():
			car.settle(delta, _world.weather.grip(car.global_position, car.linear_velocity.length()))


## The nearest point of each lane. A car far from a lane is only looked for along it on the road where the players are.
func _locate_cars(review: bool) -> void:
	for n in _cars.size():
		var its_lanes := _turns.first_lane(_world.players[mini(n, _players - 1)].road())
		for lane in lanes.points.size():
			var search := _search or review and (lane == its_lanes or lane == its_lanes + 1)
			_here[n][lane] = lanes.follow(lane, _here[n][lane], _cars[n].global_position + _world.offset, search)
	_search = false


func _review_night() -> void:
	var night := _world.day_cycle.lamps_on > 0.15
	var darkness: Array[bool] = [night or _world.weather.is_dim(), night]
	if darkness != _darkness:
		_darkness = darkness
		for car in traffic_cars:
			car.set_night(darkness[0], darkness[1])


func _wanted_cars() -> int:
	if _world.race.active() and not _world.race.with_traffic:  # road closed
		return 0
	var wanted: int = Settings.TRAFFICS[Settings.value("traffic")][1]
	return ceili(wanted * lerpf(1.0, 0.4, _world.day_cycle.night))  # fewer people at night


# ------------------------------------------------------------------ who is on the road

## Distance along the lane between a place and the player nearest to it (m).
func _distance_to_players(lane: int, s: float) -> float:
	return absf(s - _here[_closest_player(lane, s)][lane] * TrafficLanes.SPACING)


func _closest_player(lane: int, s: float) -> int:
	var closest := 0
	for n in range(1, _players):
		if absf(s - _here[n][lane] * TrafficLanes.SPACING) < absf(s - _here[closest][lane] * TrafficLanes.SPACING):
			closest = n
	return closest


## Those too far away, at the end of the road, on a closed section, too many, or crashed long ago.
func _remove_lost_cars(wanted: int) -> void:
	var too_many := _count_cars() > wanted
	for car: TrafficCar in traffic_cars.duplicate():
		var gap := _distance_to_players(car.lane, car.s)
		var at_end := car.s > (lanes.points[car.lane].size() - 6) * TrafficLanes.SPACING and not _turns.goes_on(car.lane)
		var gone := gap > FAR or at_end or _is_away(car.global_position + _world.offset) or gap > 300.0 and ((wanted == 0 or (car as TrafficBus).has_finished()) if car is TrafficBus else too_many)
		if car.has_crashed():
			gone = gone or car.crashed_for() > 25.0 and gap > 120.0 or car.global_position.y < -500.0
		else:
			gone = gone or not _world.closures.is_open(car.global_position + _world.offset)
		if gone:
			_remove(car)


## Far from all the players, even as the crow flies: they have taken another road.
func _is_away(p: Vector3) -> bool:
	return range(_players).all(func(n: int) -> bool: return (_cars[n].global_position + _world.offset).distance_to(p) > FAR)


## One of the lanes that pass near this player, at random; -1 without any.
func _pick_lane(n: int) -> int:
	var near := _turns.lanes_of(_world.players[n].road()).filter(func(lane: int) -> bool:
		return lanes.points[lane][_here[n][lane]].distance_to(_cars[n].global_position + _world.offset) < FAR / 2.0)
	return near[_random.randi_range(0, near.size() - 1)] if not near.is_empty() else -1


func _add_cars(wanted: int) -> void:
	for trial in 60 if _filling else 3:
		if _count_cars() >= wanted:
			break
		var player := _random.randi_range(0, _players - 1)
		var lane := _pick_lane(player)
		if lane < 0:
			continue
		var distance := _random.randf_range(45.0, FAR - 60.0) if _filling else _random.randf_range(APPEAR, FAR - 60.0)
		var s := _here[player][lane] * TrafficLanes.SPACING + (distance if _random.randf() < 0.62 else -distance)
		if _may_appear(lane, s):
			_create(lane, s)
	if not traffic_cars.is_empty():
		_filling = false


func _may_appear(lane: int, s: float) -> bool:
	if s < 30.0 or s > (lanes.points[lane].size() - 10) * TrafficLanes.SPACING:
		return false
	if _turns.in_first_junction(lane, s) or held_back and _is_held_back(lane, s):
		return false
	if not _filling and _distance_to_players(lane, s) < APPEAR - 1.0:  # nor in full view of the other player
		return false
	for here in _here:
		if absf(s - here[lane] * TrafficLanes.SPACING) < ROOM:
			return false
	if not _world.closures.is_open(lanes.points[lane][int(s / TrafficLanes.SPACING)]):
		return false
	return traffic_cars.all(func(car: TrafficCar) -> bool: return car.lane != lane or absf(car.s - s) >= 38.0)


## In the lane that leads to the last kilometre, before the first player.
func _is_held_back(lane: int, s: float) -> bool:
	return lane == 0 and not _here.is_empty() and s < _here[0][0] * TrafficLanes.SPACING


## The buses come over and above the number of cars that the player has chosen.
func _count_cars() -> int:
	return traffic_cars.reduce(func(sum: int, car: TrafficCar) -> int: return sum + int(not car is TrafficBus), 0)


## Those whose timetable brings them near a player.
func _add_buses() -> void:
	var due := buses.due()
	for run in due:
		if _distance_to_players(run.lane, due[run]) < FAR - 60.0 and _may_appear(run.lane, due[run]) \
				and not _is_away(lanes.position_at(run.lane, due[run])):
			_set_off(buses.create(run, _random), run.lane, due[run])


func _create(lane: int, s: float) -> void:
	_set_off(TrafficCar.new(TrafficModels.pick(_random), _random), lane, s)


func _set_off(car: TrafficCar, lane: int, s: float) -> void:
	car.lane = lane
	car.s = s
	car.v = lanes.pace_at(lane, s) * car.temper
	# New arrivals may have only a few metres to stop. Give them the speed
	# they would have reached by braking before they entered the loaded area.
	var room := INF
	for here in _here:
		var ahead := here[lane] * TrafficLanes.SPACING - s
		if ahead > 0.0:
			room = minf(room, ahead - 25.0)
	for line in lanes.stop_lines[lane]:
		var gap := line.x - s - car.half_size.y
		if gap >= -1.0 and gap <= 110.0 and _light_time(line) >= GREEN_END:
			room = minf(room, gap - 0.7)
	if is_finite(room):
		car.v = minf(car.v, sqrt(2.0 * 1.6 * maxf(room, 0.0)))
	car.set_night(_darkness[0], _darkness[1])
	add_child(car)
	traffic_cars.append(car)
	car.set_down(lanes, _world.offset)
	car.reset_physics_interpolation()


# ------------------------------------------------------------------ driving

## What blocks a lane: first the players, then the opponents, wrecks and merging traffic.
func _obstacles(lane: int) -> Array[Obstacle]:
	var found: Array[Obstacle] = []
	var on_the_grid := _world.race.state in [Race.GRID, Race.INTRO, Race.COUNTDOWN]
	for n in _cars.size():
		var car := _cars[n]
		var o := _obstacle(lane, _here[n][lane], car.global_position + car.global_basis.z * car.middle, car, car.half_size)
		o.half_length += GRID_ROOM if on_the_grid else 0.0
		found.append(o)
	for car in traffic_cars:
		if car.has_crashed():
			car.lane_points[lane] = _nearest_to_wreck(car, lane)
			found.append(_obstacle(lane, car.lane_points[lane], car.global_position, car, car.half_size))
		elif lane < 2 and car.lane >= 2:
			var merge := _turns.joining_at(lane, car)
			if is_finite(merge):
				var entering := Obstacle.new()
				entering.s = merge
				entering.half_length = car.half_size.y
				entering.speed = car.v
				found.append(entering)
	return found


func _nearest_to_wreck(car: TrafficCar, lane: int) -> int:
	var p := car.global_position + _world.offset
	if car.lane_points.has(lane):
		return lanes.nearest(lane, car.lane_points[lane], p, 40)
	var start := int(car.s / TrafficLanes.SPACING) if lane == car.lane else _here[_closest_player(car.lane, car.s)][lane]
	return lanes.nearest(lane, start, p, 400)


## here: nearest point of the lane; middle: centre of the body, in the scene.
func _obstacle(lane: int, here: int, middle: Vector3, body: RigidBody3D, half_size: Vector2) -> Obstacle:
	var points := lanes.points[lane]
	var i := clampi(here, 0, points.size() - 2)
	var forward := (points[i + 1] - points[i]).normalized()
	var from_point := middle + _world.offset - points[i]
	var side := forward.cross(Vector3.UP).normalized()
	var aside := absf(from_point.dot(side))
	var o := Obstacle.new()
	o.s = i * TrafficLanes.SPACING + from_point.dot(forward)
	o.speed = body.linear_velocity.dot(forward)
	o.facing = body.global_basis.z.dot(forward)
	# Project both axes of the body, as in _will_touch. At an oblique junction
	# interpolating width and length misses the corner of a stopped car.
	var half_width := absf(body.global_basis.x.dot(side)) * half_size.x + absf(body.global_basis.z.dot(side)) * half_size.y
	o.clearance = aside - half_width if absf(from_point.y) < 3.0 else INF
	o.blocks = o.clearance < 0.95
	o.half_length = absf(body.global_basis.x.dot(forward)) * half_size.x + absf(o.facing) * half_size.y
	return o


## Who may be about to pass a junction: [lane of the route, place, speed].
func _note_route_users() -> void:
	_route_users.clear()
	for lane in 2:
		for n in _cars.size():
			if lanes.points[lane][_here[n][lane]].distance_to(_cars[n].global_position + _world.offset) < 6.0:
				_route_users.append([lane, _here[n][lane] * TrafficLanes.SPACING, _cars[n].linear_velocity.dot(lanes.heading(lane, _here[n][lane]))])
	for car in traffic_cars:
		if car.lane < 2:
			_route_users.append([car.lane, car.s, car.v])


func _drive_lane(lane: int, obstacles: Array[Obstacle], delta: float) -> void:
	var line := traffic_cars.filter(func(car: TrafficCar) -> bool: return car.lane == lane and not car.has_crashed())
	line.sort_custom(func(a: TrafficCar, b: TrafficCar) -> bool: return a.s < b.s)
	for i in line.size():
		_advance(line[i], line[i + 1] if i + 1 < line.size() else null, obstacles, delta)


## Share of their usual pace that the drivers keep on snow, in the rain or in the fog.
func _caution(p: Vector3) -> float:
	var clear := lerpf(0.75, 1.0, smoothstep(100.0, 600.0, _world.weather.air.sight(p.y)))
	return (1.0 - 0.32 * _world.season.road_snow(p)) * (1.0 - 0.14 * _world.weather.road_water(p)) * clear


## Driving of a car: pace of the road, distance to the one in front or to the player ("intelligent driver" model).
func _advance(car: TrafficCar, ahead: TrafficCar, obstacles: Array[Obstacle], delta: float) -> void:
	var nose := car.s + car.half_size.y
	var free_speed := maxf(lanes.pace_at(car.lane, car.s) * car.temper * _caution(car.global_position), 3.0)
	var acceleration := 1.7 * (1.0 - pow(car.v / free_speed, 4.0))
	if ahead:
		acceleration = minf(acceleration, _follow(car.v, free_speed, ahead.s - ahead.half_size.y - nose, ahead.v))
	for o in obstacles:
		if o.clearance < car.half_size.x + 0.20 and o.s > car.s and o.s - car.s < 160.0:
			acceleration = minf(acceleration, _follow(car.v, free_speed, o.s - o.half_length - nose, o.speed))
	var free_road := minf(_zebras.headway(car.lane, nose, car.v), car.headway())
	if is_finite(free_road):
		acceleration = minf(acceleration, _follow(car.v, free_speed, free_road + 1.8, 0.0))
	var limits := _turns.limits(car, _random, _route_users)
	if car.v > limits.x:
		acceleration = minf(acceleration, -2.0 * TurnOffs.BRAKING)
	if is_finite(limits.y):
		acceleration = minf(acceleration, _follow(car.v, free_speed, limits.y + 1.8, 0.0))
	acceleration = maxf(minf(acceleration, _at_light(car, free_speed)), -8.0)
	if _sees_crash_coming(car, ahead, obstacles.slice(0, _players)):
		car.frighten()
	car.sound_alarm(delta)
	car.v = maxf(0.0, car.v + acceleration * delta)
	car.s += car.v * delta
	_turns.pass_on(car)
	if _is_hit(car, delta):
		car.crash()
		accident.emit(car)
		return
	car.set_down(lanes, _world.offset, clampf(-acceleration * 0.006, -0.012, 0.03))
	car.animate(delta, acceleration)


## Acceleration that keeps a safe distance. headway: free road ahead (m); other: speed of what is in front (m/s).
static func _follow(v: float, free_speed: float, headway: float, other: float) -> float:
	var wish := 2.5 + maxf(0.0, v * 1.4 + v * (v - other) / (2.0 * sqrt(1.7 * 2.6)))
	return 1.7 * (1.0 - pow(v / free_speed, 4.0) - pow(wish / maxf(headway, 0.3), 2.0))


func _light_time(line: Vector2) -> float:
	return fposmod(clock / CYCLE + line.y, 1.0) * CYCLE


## Braking required by an amber or red light; on amber, the car goes through if it is too late to stop gently.
func _at_light(car: TrafficCar, free_speed: float) -> float:
	var acceleration := INF
	for line in lanes.stop_lines[car.lane]:
		var headway := line.x - car.s - car.half_size.y
		if headway < -1.0 or headway > 110.0:
			continue
		var t := _light_time(line)
		if t < GREEN_END or (t < AMBER_END and car.v * car.v / 7.0 > headway):
			continue
		acceleration = minf(acceleration, _follow(car.v, free_speed, headway + 1.8, 0.0))
	return acceleration


## A player comes head-on, far enough into their lane to hit them, with no other car in between.
func _sees_crash_coming(car: TrafficCar, ahead: TrafficCar, players: Array[Obstacle]) -> bool:
	for player in players:
		if player.facing < -0.35 and player.s > car.s and (ahead == null or ahead.s > player.s):
			var headway := player.s - car.s - car.half_size.y - player.half_length
			var approach := car.v - player.speed
			if headway < 170.0 and approach > 3.0 and headway / approach < ALERT and player.blocks:
				return true
	return false


# ------------------------------------------------------------------ crashes

## True if a player's car, or a crashed car still moving, is about to touch this one: it then becomes a physics object.
func _is_hit(car: TrafficCar, delta: float) -> bool:
	var here := car.global_position
	for other in _cars:
		if other.global_position.distance_squared_to(here) < 100.0 and _will_touch(car, other, other.middle, other.half_size, delta):
			return true
	for other in traffic_cars:
		if other.has_crashed() and not other.sleeping and other.global_position.distance_squared_to(here) < 80.0 \
				and _will_touch(car, other, 0.0, other.half_size, delta):
			return true
	return false


## True if the other body, whose centre is "middle" metres ahead of its origin, touches the car within the next two
## steps: no axis separates their two rectangles.
static func _will_touch(car: TrafficCar, other: RigidBody3D, middle: float, half_size: Vector2, delta: float) -> bool:
	var a := car.global_basis
	var b := other.global_basis
	var gap := other.global_position + b.z * middle + (other.linear_velocity - a.z * car.v) * delta * 2.0 - car.global_position
	for axis: Vector3 in [a.x, a.z, b.x, b.z]:
		var reach := absf(a.x.dot(axis)) * car.half_size.x + absf(a.z.dot(axis)) * car.half_size.y
		var other_reach := absf(b.x.dot(axis)) * half_size.x + absf(b.z.dot(axis)) * half_size.y
		if absf(gap.dot(axis)) > reach + other_reach + 0.06:
			return false
	return absf(gap.y) < 2.2
