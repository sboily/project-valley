class_name SnowGates
extends Node3D
## The barriers of the side roads: in winter, one stands where the snow is no longer cleared (Stretch.winter_gate), as
## every year from the first snow to May; and there is always one where the scenery stops before the road (Stretch.goes_on).
## The winter one opens for those who are already up there, or who race there.

const FROM_END := 12.0  ## from the other barrier to the last point (m)
const CLEAR := 12.0  ## a barrier does not come down closer than this to a car (m)
const BETWEEN_REVIEWS := 0.5  ## s

var _world: World
var _gates: Dictionary[Stretch, RoadBarrier] = {}  ## the winter ones
var _wait := 0.0


func install(world: World) -> void:
	_world = world
	for stretch in world.stretches:
		if stretch.is_branch():
			_add(stretch)
	world.branches.joined.connect(_add)


func _add(stretch: Stretch) -> void:
	if stretch.goes_on:
		add_child(barrier_at(_world, stretch.last - ceili(FROM_END / float(_world.route.step)), 1.0))
	if stretch.winter_gate > 0.0:
		_gates[stretch] = barrier_at(_world, _point_of_gate(stretch), 1.0)
		add_child(_gates[stretch])
		_wait = 0.0


## A barrier across the road at this point; direction: 1 to stop those who come from the start of the road.
static func barrier_at(world: World, i: int, direction: float) -> RoadBarrier:
	var stretch := world.stretch_at(i)
	i = clampi(i, stretch.first + 1, stretch.last - 1)
	var forward := ((world.points[i + 1] - world.points[i - 1]) * Vector3(1, 0, 1)).normalized() * direction
	return RoadBarrier.new(world.points[i], forward, float(world.route.width[i]) + 2.0)


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_REVIEWS
	for stretch in _gates:
		var gate := _gates[stretch]
		gate.open(not is_shut(stretch) or gate.is_open() and _someone_near(gate))


func _someone_near(gate: RoadBarrier) -> bool:
	return _world.players.any(func(player: Player) -> bool: return player.car.global_position.distance_to(gate.global_position) < CLEAR)


## Nobody may go up: it is winter, and no player is there already.
func is_shut(stretch: Stretch) -> bool:
	if stretch.winter_gate <= 0.0 or not _world.season.winter:
		return false
	var gate := _point_of_gate(stretch)
	return _world.players.all(func(player: Player) -> bool: return player.index <= gate or not stretch.holds(player.index))


func _point_of_gate(stretch: Stretch) -> int:
	return stretch.first + roundi(stretch.winter_gate / float(_world.route.step))
