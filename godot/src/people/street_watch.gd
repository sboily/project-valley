class_name StreetWatch
extends RefCounted
## What the passers-by see of the cars: whether one is about to run them over, whether the road is clear.

const HEED := 1.0  ## on a pavement, one gets out of the way of a car this long before it comes (s)
const HEED_ON_ROAD := 1.8  ## the same on the road or in a street (s)
const STEPS := 6  ## places where a car is imagined, up to then
const MARGIN := 0.7  ## a car that passes closer than this is frightening (m)
const BODY := 0.3  ## from the middle of someone to their shoulder (m)
const SLOWEST := 1.5  ## slower than this, a car frightens nobody, and lets people cross (m/s)
const TOO_FAR := 45.0  ## nothing to fear from there (m)
const NEAR := 25.0  ## m
const HALF_HEIGHT := 0.7  ## of a car (m)
const SPARE := 1.5  ## time to spare once across (s)


class Vehicle:
	var centre: Vector3  ## of the body, in the scene
	var frame: Basis  ## its place on the ground, seen from above: right for a car on its side too
	var half_size: Vector2
	var velocity: Vector3
	var speed: float
	var turning: float  ## rad/s, to the left

	func _init(body: RigidBody3D, middle: float, half: Vector2, moving: Vector3) -> void:
		var turned := body.global_basis
		centre = body.global_position + turned.z * middle
		var along := turned.z if absf(turned.z.y) < 0.7 else turned.y
		var z := Vector3(along.x, 0.0, along.z).normalized()
		frame = Basis(Vector3.UP.cross(z), Vector3.UP, z)
		half_size = Vector2(_reach(turned, half, frame.x), _reach(turned, half, frame.z))
		velocity = moving
		speed = moving.length()
		turning = body.angular_velocity.y

	static func _reach(turned: Basis, half: Vector2, axis: Vector3) -> float:
		return absf(turned.x.dot(axis)) * half.x + absf(turned.y.dot(axis)) * HALF_HEIGHT + absf(turned.z.dot(axis)) * half.y

	## How far inside the body a place would be, along its two axes: positive in both when it is.
	func depth(p: Vector3, margin: float) -> Vector2:
		var gap := p - centre
		if absf(gap.y) > 2.5:
			return Vector2(-1.0, -1.0)
		return half_size + Vector2(margin, margin) - Vector2(absf(gap.dot(frame.x)), absf(gap.dot(frame.z)))


var _world: World
var _cars: Array[Vehicle] = []  ## those that one has to run away from: the players', their opponents', the wrecks
var _all: Array[Vehicle] = []


func _init(world: World) -> void:
	_world = world


func look_at_cars() -> void:
	_cars.clear()
	for car in _world.cars():
		_cars.append(Vehicle.new(car, car.middle, car.half_size, car.linear_velocity))
	for car in _world.traffic.traffic_cars:
		if car.has_crashed():
			_cars.append(Vehicle.new(car, 0.0, car.half_size, car.linear_velocity))


## Every quarter of a second or so.
func look_at_traffic() -> void:
	_all = _cars.duplicate()
	for car in _world.traffic.traffic_cars:
		if not car.has_crashed():
			_all.append(Vehicle.new(car, 0.0, car.half_size, car.current_velocity()))


## A car that one could have to run away from is close.
func is_near(p: Vector3) -> bool:
	return _cars.any(func(car: Vehicle) -> bool: return car.centre.distance_squared_to(p) < NEAR * NEAR)


## The direction in which to run, or nothing: no car is coming here.
func escape(p: Vector3, on_road: bool) -> Vector3:
	for car in _cars:
		if car.speed < SLOWEST or car.centre.distance_squared_to(p) > TOO_FAR * TOO_FAR or absf(p.y - car.centre.y) > 3.0:
			continue
		var step := (HEED_ON_ROAD if on_road else HEED) / STEPS
		var here := car.centre
		var velocity := car.velocity
		for k in STEPS + 1:
			var ahead := velocity / car.speed
			var right := ahead.cross(Vector3.UP).normalized()
			var gap := p - here
			var side := gap.dot(right)
			if absf(side) < car.half_size.x + MARGIN and absf(gap.dot(ahead)) < maxf(car.half_size.y, car.speed * step / 2.0) + MARGIN:
				return right * (1.0 if side > 0.0 else -1.0)
			velocity = velocity.rotated(Vector3.UP, car.turning * step)
			here += velocity * step
	return Vector3.ZERO


## How far to step aside at once, so as not to be inside a car.
func push(p: Vector3) -> Vector3:
	for car in _cars:
		var inside := car.depth(p, BODY)
		if inside.x > 0.0 and inside.y > 0.0:
			var gap := p - car.centre
			if inside.x < inside.y or car.speed > SLOWEST:
				return car.frame.x * inside.x * signf(gap.dot(car.frame.x))
			return car.frame.z * inside.y * signf(gap.dot(car.frame.z))
	return Vector3.ZERO


## A car stands there.
func is_blocked(p: Vector3) -> bool:
	return _cars.any(func(car: Vehicle) -> bool:
		var inside := car.depth(p, BODY)
		return car.speed < SLOWEST and inside.x > 0.0 and inside.y > 0.0)


## There is time to walk from one side of the road to the other.
func is_clear(from: Vector3, to: Vector3, pace: float) -> bool:
	var middle := (from + to) / 2.0
	var half := from.distance_to(to) / 2.0
	for car in _all:
		if car.speed < SLOWEST:
			var nearest := Geometry3D.get_closest_point_to_segment(car.centre, from, to)
			var inside := car.depth(nearest, BODY)
			if inside.x > 0.0 and inside.y > 0.0:
				return false  # it stands on the crossing
			continue
		var ahead := car.velocity / car.speed
		var gap := middle - car.centre
		var distance := gap.dot(ahead)
		if distance < -half or (gap - ahead * distance).length() > half + car.half_size.x + 2.0:
			continue
		if (distance - car.half_size.y) / car.speed < 2.0 * half / pace + SPARE:
			return false
	return true
