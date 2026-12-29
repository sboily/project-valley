extends "res://tests/support/game_test.gd"
## Crashes with the traffic, seven situations in a row: no car may sink into the road. A violent crash can leave one
## perched on a guardrail or a bank: this is reported, not counted as a failure.
## GAME_TEST=1 TRAFFIC=2 CAR=0 Godot --headless --path godot --fixed-fps 60 --script res://tests/impacts.gd -- KM

enum From { BEHIND, AHEAD, SIDE }  ## where the player's car comes from
## speed: added to that of the car being hit when coming from behind, otherwise the player's own (m/s). aside: how far
## from the middle of the car being hit (m). distance: at which the player starts from the car ahead (m).
const SITUATIONS: Array[Dictionary] = [
	{name = "rear", from = From.BEHIND, speed = 11.0, aside = 0.0},
	{name = "rear, hard", from = From.BEHIND, speed = 28.0, aside = 0.0},
	{name = "ahead", from = From.AHEAD, speed = 14.0, distance = 28.0},
	{name = "side", from = From.SIDE, speed = 13.0},
	{name = "at an angle", from = From.BEHIND, speed = 16.0, aside = 1.1},
	{name = "pile-up", from = From.BEHIND, speed = 20.0, aside = 0.0, pile_up = true},
	{name = "head-on, hard", from = From.AHEAD, speed = 25.0, distance = 45.0},
]
const DURATION := 6.5  ## of the watch after each crash (s)
const REACTION := 0.15  ## the player brakes after this (s)
const SUNK := 0.05  ## a wheel deeper than this is in the road (m)
const NEAR := 280.0  ## of the player: the traffic may remove a car beyond 300 m
const MAY_SINK_FOR := 1.5  ## while rolling over and settling (s)


## Height of the wheels of all the cars above the ground, during a crash (m).
class Wheels:
	var lowest := 0.0
	var highest := 0.0
	var sunk_for := 0.0  ## (s)

	func note(heights: Vector2) -> void:
		lowest = minf(lowest, heights.x)
		highest = maxf(highest, heights.y)
		sunk_for += STEP if heights.x < -SUNK else 0.0


var car: RigidBody3D
var hit: RigidBody3D  ## the car that gets hit
var next_one: RigidBody3D  ## the one in front of it, for the pile-up


func run() -> void:
	open_world(float(argument(0, "92")))
	car = world.car
	await wait_for_ground()
	car.keyboard = false
	for situation in SITUATIONS:
		await seconds(0.5)
		if not await _find_cars(situation):
			verify("no car to hit", false)
			return
		_launch_at(situation)
		await _watch(situation)
		world.traffic.restart()
	print("  with the car: ", car.spec.name)


## Waits for a car that drives normally, not too far; false if none comes.
func _find_cars(situation: Dictionary) -> bool:
	return await happens_within(60.0, _choose_cars.bind(situation))


func _choose_cars(situation: Dictionary) -> bool:
	hit = null
	next_one = null
	var lane := 1 if situation.from == From.AHEAD else 0
	var same_lane: Array = world.traffic.traffic_cars.filter(func(other: Variant) -> bool: return other.lane == lane and not other.has_crashed())
	var within_reach := same_lane.filter(func(other: Variant) -> bool:
		return other.v > 9.0 and car.global_position.distance_to(other.global_position) < NEAR)
	if within_reach.is_empty():
		return false
	if situation.has("pile_up"):
		same_lane.erase(within_reach[0])
		if same_lane.is_empty():
			return false
		next_one = same_lane[0]
	hit = within_reach[0]
	return true


func _launch_at(situation: Dictionary) -> void:
	if next_one:
		next_one.s = hit.s + 7.5
		next_one.v = hit.v
		next_one.set_down(world.traffic.lanes, world.offset)
	var forward := hit.global_basis.z
	var left := hit.global_basis.x
	var place := hit.global_position + Vector3.UP * 0.03
	match situation.from:
		From.BEHIND:
			var gap: float = 4.5 + car.half_size.y
			car.global_transform = Transform3D(hit.global_basis, place - forward * gap + left * situation.aside)
			# never faster than the car can go: the old truck, thrown at 170 km/h, flew off the road after the crash
			var possible := maxf(car.spec.measures[0] / 3.6 * 1.1, hit.v + 5.0)
			car.linear_velocity = forward * minf(hit.v + situation.speed, possible)
		From.AHEAD:
			car.global_transform = Transform3D(Basis(Vector3.UP, PI) * hit.global_basis, place + forward * situation.distance)
			car.linear_velocity = -forward * situation.speed
		From.SIDE:
			car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0) * hit.global_basis, place + forward * hit.v * 0.45 + left * 8.0)
			car.linear_velocity = -left * situation.speed
	for wheel: Variant in car.running_gear.wheels:
		wheel.omega = car.linear_velocity.length() / wheel.radius
	car.angular_velocity = Vector3.ZERO
	car.steering = 0.0
	car.steer_input = 0.0
	car.gas = 0.0
	car.reset_physics_interpolation()


## The cars of this crash.
func _involved() -> Array[RigidBody3D]:
	var cars: Array[RigidBody3D] = [car, hit]
	if next_one:
		cars.append(next_one)
	return cars


func _watch(situation: Dictionary) -> void:
	var wheels := Wheels.new()
	for i in roundi(DURATION * STEPS_PER_SECOND):
		await physics_frame
		if not is_instance_valid(hit):  # missed, it drove on until the traffic took it away
			print("  --      %-14s the other car was not hit and drove away" % situation.name)
			return
		var brakes := i * STEP > REACTION
		car.brake = 1.0 if brakes and car.linear_velocity.dot(car.global_basis.z) > 1.0 else 0.0
		car.handbrake = 1.0 if brakes else 0.0
		for one in _involved():
			wheels.note(_wheel_heights(one))
	var sunk := wheels.sunk_for > MAY_SINK_FOR
	var perched := false
	var ends: Array[String] = []
	for one in _involved():
		var heights := _wheel_heights(one)
		ends.append("%.2f to %.2f" % [heights.x, heights.y])
		sunk = sunk or heights.x < -0.06
		perched = perched or heights.y > 0.08 or one.global_basis.y.y < 0.85
	verify("%-14s wheels at the lowest %.2f m (%.2f s below 5 cm), at the highest %.2f m; in the end %s%s%s%s" % [
		situation.name, wheels.lowest, wheels.sunk_for, wheels.highest, " | ".join(ends),
		"" if hit.has_crashed() else " (not touched)",
		"" if next_one == null or next_one.has_crashed() else " (no pile-up)",
		" (perched)" if perched else ""], perched or not sunk)


## Height of the four wheels of a car above the ground: the lowest and the highest (m).
func _wheel_heights(one: RigidBody3D) -> Vector2:
	var lowest := INF
	var highest := -INF
	for place in _wheel_bottoms(one):
		var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 0.45, place + Vector3.DOWN * 30.0, car.GROUND_LAYER)
		var ground := world.get_world_3d().direct_space_state.intersect_ray(ray)
		if ground and ground.normal.y > 0.6:
			var height: float = (place - ground.position).dot(ground.normal)
			lowest = minf(lowest, height)
			highest = maxf(highest, height)
	return Vector2(lowest, highest) if lowest < INF else Vector2.ZERO


func _wheel_bottoms(one: Variant) -> Array[Vector3]:
	var places: Array[Vector3] = []
	if one == car:
		for i in 4:
			places.append(car.global_transform * (car._body.pivots[i].position - Vector3.UP * float(car.running_gear.wheels[i].radius)))
	else:
		for wheel: Node3D in one._wheels:
			places.append(one.global_transform * (wheel.position - Vector3.UP * wheel.basis.y.length()))
	return places
