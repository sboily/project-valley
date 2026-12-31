extends Node3D
## A local circulator, separate from the valley coaches that follow the main road.
## The workshop samples the right lane every metre, in driving order, starting at the station loop.

const SERVICE_AREA := Vector3(49800, 1206, 14850)
const SPEED := 8.3
const DWELL := 9.0
const BRAKING := 2.5
const GAP := 11.0
var _world: World
var _lane := PackedVector3Array()
var _halts := PackedFloat32Array()
var _fleet: Array[TrafficBus] = []
var _waiting := PackedFloat32Array()
var _random := RandomNumberGenerator.new()
var _next_check := 0.0


func install(world: World) -> void:
	_world = world
	_world.placement.departed.connect(_clear)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_random.seed = 5023
	for p: Array in world.route.briancon.lane:
		_lane.append(Vector3(p[0], p[1], p[2]))
	# At the terminus the driver waits at the entrance. Elsewhere only call on the correct side.
	_halts.append(_nearest(Vector3(49796, 1203.6, 15241)))
	for stop: Array in world.route.briancon.stops:
		var p: Array = stop[0]
		var post := Vector3(p[0], p[1], p[2])
		var i := _nearest(post)
		var towards := (_at(i + 2) - _at(i - 2)).normalized()
		var distance := post - _lane[i]
		if distance.length() < 5.2 and distance.dot(towards.cross(Vector3.UP)) > 1.0:
			_halts.append(i - 3.5)


func _nearest(p: Vector3) -> int:
	var best := INF
	var at := 0
	for i in _lane.size():
		var d := _lane[i].distance_squared_to(p)
		if d < best:
			best = d
			at = i
	return at


func _at(s: float) -> Vector3:
	var d := fposmod(s, _lane.size())
	var i := floori(d)
	return _lane[i].lerp(_lane[(i + 1) % _lane.size()], d - i)


func _physics_process(delta: float) -> void:
	_next_check -= delta
	if _next_check <= 0.0:
		_next_check = 0.6
		_review()
	for i in _fleet.size():
		_move(i, delta)


func _clear() -> void:
	for bus in _fleet:
		bus.collision_layer = 0
		bus.queue_free()
	_fleet.clear()
	_waiting.clear()
	_next_check = 0.0


func _review() -> void:
	var open: bool = Settings.value("traffic") > 0 and not (_world.race.active() and not _world.race.with_traffic)
	var nearby := _world.players.any(func(j: Player) -> bool: return j.world_position().distance_to(SERVICE_AREA) < 1250.0)
	var running: bool = open and nearby and _world.day_cycle.hour >= 6.0 and _world.day_cycle.hour < 22.0
	if not running:
		if not _fleet.is_empty():
			_clear()
		return
	if _fleet.is_empty():
		for start: float in [_halts[0], _lane.size() * 0.47]:
			_spawn(start)
	var night := _world.day_cycle.lamps_on > 0.15
	for bus in _fleet:
		bus.set_night(night or _world.weather.is_dim(), night)


func _spawn(start: float) -> void:
	var run := BusLines.Run.new()
	run.line = {vehicle = "city_bus", number = "N", ends = ["GARE • CENTRE"]}
	var bus := TrafficBus.new(run, _world.traffic.buses, _random)
	bus.s = start
	for player in _world.players:
		if player.world_position().distance_to(_at(bus.s)) < 14:
			bus.s -= 24
	_pose(bus)
	_fleet.append(bus)
	_waiting.append(DWELL if is_equal_approx(bus.s, _halts[0]) else 0.0)
	add_child(bus)


func _move(index: int, delta: float) -> void:
	var bus := _fleet[index]
	if _waiting[index] > 0.0:
		_pose(bus)
		bus.animate(delta, 0.0)
		_waiting[index] -= delta
		return
	var halt := INF
	for stop in _halts:
		var ahead := fposmod(stop - bus.s, _lane.size())
		if ahead > 0.01:
			halt = minf(halt, ahead)
	var free := INF
	for other in _fleet:
		if other != bus:
			free = minf(free, fposmod(other.s - bus.s, _lane.size()) - GAP - 3)
	for player in _world.players:
		var to_car := player.world_position() - bus.position
		var forward := to_car.dot(bus.basis.z)
		if forward > 0 and forward < 32 and absf(to_car.y) < 4 and absf(to_car.dot(bus.basis.x)) < 2.48:
			free = minf(free, forward - 9.0)
	var turn := (_at(bus.s + 13) - _at(bus.s + 5)).normalized().dot(bus.basis.z)
	var target := lerpf(3.0, SPEED, smoothstep(0.75, 0.998, turn))
	target = minf(target, sqrt(2.0 * BRAKING * maxf(0.0, minf(halt, free) - 0.12)))
	var before := bus.v
	bus.v = move_toward(bus.v, target, delta * (BRAKING if target < bus.v else 1.65))
	bus.s += minf(bus.v * delta, maxf(0.0, free))
	if halt < 0.25 and free > halt:
		bus.s += halt - bus.v * delta
		bus.v = 0.0
		_waiting[index] = DWELL
	bus.s = fposmod(bus.s, _lane.size())
	_pose(bus)
	bus.animate(delta, (bus.v - before) / delta)


func _pose(bus: TrafficBus) -> void:
	var front := _at(bus.s + 2.70)
	var back := _at(bus.s - 2.60)
	var z := (front - back).normalized()
	var x := Vector3.UP.cross(z).normalized()
	bus.transform = Transform3D(Basis(x, z.cross(x), z), (front + back) * 0.5)
	bus.visible = _world.scenery.covers(bus.position) and _world.scenery.ground_ready(bus.position)
	bus.collision_layer = Car.CARS_LAYER if bus.visible else 0
