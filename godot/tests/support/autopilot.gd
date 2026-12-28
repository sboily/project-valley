extends RefCounted
## A simple autopilot for the tests of the road: it drives a player's car along the centre line, shifted into the
## right-hand lane, in the direction the car is facing, and says what goes wrong. It deliberately owes nothing to the
## autopilot of the game (src/road/driver.gd), whose mistakes it would share.

const LANE := 0.22  ## offset from the centre line, as a share of the width of the road
const SIDEWAYS := 3.6  ## lateral acceleration it accepts in the bends (m/s²)
const BRAKING := 3.0  ## what it counts on before them (m/s²)
const STRAIGHT := 0.0005  ## below this curvature, a bend no longer counts (1/m)
const BEND_BEHIND := 3  ## it looks at the bends from this many points back: the current one counts too
const BENDS_AHEAD := 14  ## and up to this many points ahead

var player: Variant
var top_speed := 25.0  ## (m/s)
var tolerance := 2.0  ## how far beyond the edge of the road it may go (m)
var patience := 5.0  ## how long it may stand still (s)
var speed := 0.0  ## forwards (m/s)
var _world: Node3D
var _still_for := 0.0  ## (s)


func _init(world: Node3D, its_player: Variant) -> void:
	_world = world
	player = its_player


## Holds the wheel and pedals for one physics step.
func drive() -> void:
	var car: RigidBody3D = player.car
	var here: int = player.index
	var points: PackedVector3Array = _world.points
	var direction := 1 if car.global_basis.z.dot(points[here + 1] - points[here]) > 0.0 else -1
	speed = car.linear_velocity.dot(car.global_basis.z)
	var aim: Vector3 = car.global_basis.inverse() * (_aim(direction) - player.world_position())
	car.keyboard = false
	car.steer_input = clampf(atan2(aim.x, aim.z) * 2.2 * (1.0 + maxf(speed, 0.0) * 0.07), -1.0, 1.0)
	var allowed := _allowed_speed(direction)
	car.gas = clampf((allowed - speed) * 0.5, 0.0, 1.0)
	car.brake = clampf((speed - allowed) * 0.25, 0.0, 1.0)


## The point to steer for: 4 m ahead at a standstill, further while driving.
func _aim(direction: int) -> Vector3:
	var points: PackedVector3Array = _world.points
	var spacing: float = _world.route.step
	var i: int = player.index
	var road := (points[i + 1] - points[i]).normalized() * direction
	var remaining: float = 4.0 + speed * 0.45 + (player.world_position() - points[i]).dot(road)
	while remaining > spacing and i + 2 * direction >= 0 and i + 2 * direction < points.size() - 1:
		remaining -= spacing
		i += direction
	road = (points[i + direction] - points[i]).normalized()
	return points[i] + road * remaining + road.cross(Vector3.UP) * float(_world.route.width[i]) * LANE


## The speed that lets it take every bend in sight.
func _allowed_speed(direction: int) -> float:
	var points: PackedVector3Array = _world.points
	var spacing: float = _world.route.step
	var allowed := top_speed
	for ahead in range(-BEND_BEHIND, BENDS_AHEAD):
		var i: int = player.index + ahead * direction
		var last := i + 4 * direction
		if mini(i, last) < 0 or maxi(i, last) >= points.size():
			continue
		var before := points[i + 2 * direction] - points[i]
		var after := points[last] - points[i + 2 * direction]
		var curvature := absf(Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))) / (2.0 * spacing)
		var braking_distance := maxf(0.0, (ahead - 1) * spacing)
		allowed = minf(allowed, sqrt(SIDEWAYS / maxf(curvature, STRAIGHT) + 2.0 * BRAKING * braking_distance))
	return allowed


## What is wrong after this physics step, or an empty string.
func trouble(step: float) -> String:
	_still_for = _still_for + step if speed < 1.0 and not player.car.freeze else 0.0
	var what := _look_for_trouble()
	if what != "":
		_still_for = 0.0
	return what


func _look_for_trouble() -> String:
	if player.world_position().y < _world.points[player.index].y - 2.5:
		return "fall"
	if player.car.global_basis.y.y < 0.4:
		return "rolled over"
	if offset() > float(_world.route.width[player.index]) / 2.0 + tolerance:
		return "off the road"
	return "blocked" if _still_for > patience else ""


## Distance from the car to the nearest point of the centre line (m).
func offset() -> float:
	var gap: Vector3 = player.world_position() - _world.points[player.index]
	return Vector2(gap.x, gap.z).length()
