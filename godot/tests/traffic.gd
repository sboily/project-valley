extends "res://tests/support/game_test.gd"
## Test of the traffic. GAME_TEST=1 TRAFFIC=2 Godot --headless --fixed-fps 60 --path godot --script
## res://tests/traffic.gd -- KM [KM…]
## At each place the car waits in the right-hand lane; the others must drive on the ground, without touching each
## other, and stop behind it.

const DURATION := 45.0  ## at each place (s)
const SETTLING := 3.0  ## before the first look (s)
const RHYTHM := 12  ## physics steps between two looks
const AXLE := 1.3  ## from the middle of a car, where its height above the ground is measured (m)
const TOO_HIGH := 0.25  ## above or below the ground (m)
const HALF_CAR := 0.9  ## half width of most cars (m)


## What has been seen at one place.
class Summary:
	var fewest := 999  ## cars around
	var most := 0
	var heights: Array[float] = []  ## of the cars above the ground (m)
	var smallest_gap := 999.0  ## between two cars of a lane (m)
	var queue := 0  ## cars stopped behind the player, at the most
	var closest := 999.0  ## to the player (m)
	var crashes := 0
	var speeds := 0.0
	var speed_count := 0
	var stops_at_lights := 0
	var passes_at_lights := 0
	var passes_on_red := 0
	var badly_placed := {}  ## where, on what, by how much -> number of times

	func problems() -> int:
		return crashes + passes_on_red + int(smallest_gap < 1.0)


var summary: Summary


func run() -> void:
	open_world(float(arguments[0]))
	_check_medians()
	for place in arguments:
		await _watch_place(float(place))


## Where a lane for turning left, or hatching, separates both directions, the traffic must stay on its side of it.
func _check_medians() -> void:
	for median: Array in world.route.medians:
		var closest := INF
		for k in median[1].size():
			var i: int = int(median[0]) + k
			var here: Vector3 = world.points[i]
			var ahead: Vector3 = ((world.points[i + 1] - world.points[i - 1]) * Vector3(1, 0, 1)).normalized()
			var right := ahead.cross(Vector3.UP)
			for lane in 2:
				var points: PackedVector3Array = world.traffic.lanes.points[lane]
				var beside := points[world.traffic.lanes.nearest(lane, 0, here, points.size())] - here
				closest = minf(closest, beside.dot(right) * (1.0 if lane == 0 else -1.0) - float(median[1][k]))
		verify("km %.2f: the traffic keeps %.1f m from the median" % [median[0] * 0.006, closest], closest > HALF_CAR)


func _watch_place(km: float) -> void:
	summary = Summary.new()
	world.placement.go_to(km)
	await wait_for_scenery()
	world.car.keyboard = false
	for i in roundi(DURATION * STEPS_PER_SECOND):
		await physics_frame
		let_scenery_load()
		world.car.handbrake = 1.0
		if i * STEP > SETTLING and i % RHYTHM == 0:
			_look()
	_report(km)
	failures += summary.problems()


func _report(km: float) -> void:
	var heights := summary.heights
	heights.sort()
	if heights.is_empty():
		heights.append(0.0)
	print("km %.1f: %d to %d cars; height above the ground median %.2f m, extremes %.2f and %.2f; smallest gap between two %.1f m; " % [
		km, summary.fewest, summary.most, heights[heights.size() / 2], heights[0], heights[-1], summary.smallest_gap],
		"stopped behind the player %d; closest %.1f m; crashes %d; average speed %.0f km/h; " % [
		summary.queue, summary.closest, summary.crashes, summary.speeds / maxf(summary.speed_count, 1.0) * 3.6],
		"lights: %d stops, %d passes, %d on red %s" % [
		summary.stops_at_lights, summary.passes_at_lights, summary.passes_on_red, summary.badly_placed])


# ------------------------------------------------------------------ one look at everyone

func _look() -> void:
	var cars: Array = world.traffic.traffic_cars
	summary.fewest = mini(summary.fewest, cars.size())
	summary.most = maxi(summary.most, cars.size())
	var stopped := 0
	for car: RigidBody3D in cars:
		var distance: float = car.global_position.distance_to(world.car.global_position)
		summary.speeds += car.v
		summary.speed_count += 1
		summary.crashes += int(car.has_crashed())
		summary.closest = minf(summary.closest, distance)
		stopped += int(car.v < 0.2 and distance < 60.0)
		_look_at_lights(car)
		_look_at_gaps(car, cars)
		if distance < 420.0:  # further away, the ground has no collisions
			_look_at_ground(car, cars)
	summary.queue = maxi(summary.queue, stopped)


## Whether it stops at the traffic lights, or passes them, and on which colour.
func _look_at_lights(car: Variant) -> void:
	var traffic: Variant = world.traffic
	var nose: float = car.s + car.half_size.y
	# Distances on two lanes have independent origins. At a junction a car
	# can switch from a branch to the main road between consecutive samples.
	var same_lane: bool = car.get_meta("nose_lane", -1) == car.lane
	var previous: float = car.get_meta("nose", INF) if same_lane else INF
	for line: Vector2 in traffic.lanes.stop_lines[car.lane]:  # place along the lane, offset of the cycle
		var time: float = fposmod(traffic.clock / traffic.CYCLE + line.y, 1.0) * traffic.CYCLE
		if previous <= line.x + 0.3 and nose > line.x + 0.3:
			summary.passes_at_lights += 1
			summary.passes_on_red += int(time > traffic.AMBER_END + 0.3 and time < traffic.CYCLE - 0.1)
		var remaining := line.x - nose
		if remaining > -0.3 and remaining < 6.0 and car.v < 0.2 and not car.has_meta("at_the_lights"):
			car.set_meta("at_the_lights", true)
			summary.stops_at_lights += 1
	car.set_meta("nose_lane", car.lane)
	car.set_meta("nose", nose)


func _look_at_gaps(car: Variant, cars: Array) -> void:
	for other: Variant in cars:
		if other != car and other.lane == car.lane and other.s > car.s:
			summary.smallest_gap = minf(summary.smallest_gap, other.s - car.s - car.half_size.y - other.half_size.y)


func _look_at_ground(car: RigidBody3D, cars: Array) -> void:
	var bodies: Array = cars.map(func(other: RigidBody3D) -> RID: return other.get_rid()) + [world.car.get_rid()]
	for axle: float in [AXLE, -AXLE]:
		var place := car.global_position + car.global_basis.z * axle
		var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 1.2, place - Vector3.UP * 2.0, 1, bodies)
		var ground := world.get_world_3d().direct_space_state.intersect_ray(ray)
		if ground.is_empty():
			continue
		var height: float = place.y - ground.position.y
		summary.heights.append(height)
		if absf(height) > TOO_HIGH:
			var what := "km %.2f %s %.1f" % [world.players[0].km(), ground.collider.get_parent().name, height]
			summary.badly_placed[what] = summary.badly_placed.get(what, 0) + 1
