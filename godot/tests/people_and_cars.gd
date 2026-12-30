extends "res://tests/support/game_test.gd"
## The people in the streets and the cars: nobody gets run over, they wait before crossing, and the traffic lets them cross.
## GAME_TEST=1 TRAFFIC=2 PASSERS_BY=2 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/people_and_cars.gd

const PLACE := 101.3  ## Le Monêtier (km)
const SPEEDS: Array[float] = [4.0, 9.0, 14.0, 22.0]  ## of a car on the pavement (m/s)
const RUN_UP := 26.0  ## m
const WALKING := 0
const WAITING := 1
const FLEEING := 3
const ZEBRA := 2

var people: Node3D
var car: Node3D
var _trials := 0
var _ran := 0
var _above := Vector3.ZERO


func run() -> void:
	open_world(PLACE)
	people = world.passers_by
	car = world.car
	car.keyboard = false
	people._random.seed = 7
	world.traffic._random.seed = 7
	for speed in SPEEDS:
		world.placement.go_to(PLACE)
		await wait_for_scenery()
		await frames(30)
		await _drive_at_someone(speed)
	verify("%d people out of %d had to run" % [_ran, _trials], _trials >= 8 and _ran >= _trials * 0.7)
	await _check_the_crossing()
	await _check_the_traffic()


func _drive_at_someone(speed: float) -> void:
	var trials := 0
	var struck := 0
	var ran := 0
	for candidate: Variant in people.people.duplicate():
		if trials == 5:
			break
		if not is_instance_valid(candidate):
			continue
		var person: Node3D = candidate
		if person.way.length < 12.0 or person.position.distance_to(car.global_position) > 160.0:
			continue
		var ahead: Vector3 = person.way.forward(person.s)
		var start: Vector3 = person.position - ahead * RUN_UP * minf(speed / 14.0, 1.0)
		var ground := _ground(start)
		if ground.is_empty() or absf(ground.position.y - person.position.y) > 1.5 or not _is_free(ground.position, person.position):
			continue
		trials += 1
		car.global_transform = Transform3D(Basis.looking_at(-ahead), ground.position + Vector3.UP * 0.35)
		car.reset_physics_interpolation()
		var frightened := false
		for i in int(60.0 * minf(2.0 * RUN_UP / speed, 5.0)):
			if i < 40.0 * RUN_UP / speed:
				car.linear_velocity = ahead * speed + Vector3.UP * minf(car.linear_velocity.y, 0.0)
				car.angular_velocity = Vector3.ZERO
			await process_frame
			if is_instance_valid(person):
				frightened = frightened or person.state == FLEEING
			struck += int(i > 10 and _struck())  # before, those who were standing where the car has been put
		ran += int(frightened)
	_trials += trials
	_ran += ran
	verify("at %d km/h on the pavement, %d out of %d people run away, none is hit (%d)" % [speed * 3.6, ran, trials, struck],
			struck == 0)


func _ground(p: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 4.0, 1))


## No wall in the way of a car.
func _is_free(from: Vector3, to: Vector3) -> bool:
	var right := (to - from).cross(Vector3.UP).normalized() * 1.1
	return [-right, Vector3.ZERO, right].all(func(aside: Vector3) -> bool:
		var ray := PhysicsRayQueryParameters3D.create(from + aside + Vector3.UP * 0.6, to + aside + Vector3.UP * 0.6, 1)
		return world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())


## Someone is inside the player's car, beyond what it has moved since they last stepped aside.
func _struck() -> bool:
	var frame: Basis = car.global_basis
	var middle: Vector3 = car.global_position + frame.z * car.middle
	if frame.y.y < 0.9:  # turning over: its place on the ground is another one
		return false
	var late: float = 0.05 + car.linear_velocity.length() / 60.0
	return people.people.any(func(person: Node3D) -> bool:
		var gap := person.position - middle
		return absf(gap.y) < 1.5 and absf(gap.dot(frame.x)) < car.half_size.x - late and absf(gap.dot(frame.z)) < car.half_size.y - late)


## Someone at the edge of a zebra crossing of the route, about to cross.
func _put_at_a_crossing() -> Node3D:
	var here: Vector3 = world.world_position()
	var zebras: Array = people.ways.ways.filter(func(way: RefCounted) -> bool:
		if way.kind != ZEBRA or way.points[0].distance_to(here) > 170.0:
			return false
		var middle: Vector3 = way.place(way.length / 2.0)
		return world.points[world.nearest_point(middle)].distance_to(middle) < 3.0)
	for zebra: RefCounted in zebras:
		for way: RefCounted in people.ways.leaving(zebra.start, zebra):
			if way.kind == 0:
				var person: Node3D = people._add()
				person.set_down(way, way.length if way.end == zebra.start else 0.0, 1.0 if way.end == zebra.start else -1.0, world.offset)
				person.next = zebra
				person.state = WAITING
				return person
	return null


func _check_the_crossing() -> void:
	settings.adjust("traffic", 0)
	world.traffic.restart()
	world.placement.go_to(PLACE)
	await wait_for_scenery()
	await frames(30)
	var person := _put_at_a_crossing()
	verify("there is a zebra crossing on the road", person != null)
	if person == null:
		return
	var zebra: RefCounted = person.next
	var i: int = world.nearest_point(zebra.place(zebra.length / 2.0))
	var ahead: Vector3 = (world.points[i + 1] - world.points[i - 1]).normalized()
	var crossing: Vector3 = zebra.place(zebra.length / 2.0) - world.offset
	var on_road := false
	for step in 100:  # the car comes from 25 m away at 14 m/s: it takes 1.8 s to go past
		car.global_transform = Transform3D(Basis.looking_at(-ahead), crossing + ahead * (-25.0 + step * 14.0 / 60.0) + Vector3.UP * 0.1)
		car.linear_velocity = ahead * 14.0
		await process_frame
		on_road = on_road or person.state == WALKING
	verify("they wait while a car is coming", not on_road)
	_above = car.global_position + Vector3.UP * 50.0
	settings.adjust("self_return", false)
	process_frame.connect(_hold_the_car)
	verify("they cross once it has gone", await happens_within(3.0, func() -> bool: return person.way == zebra and person.state == WALKING))
	verify("and reach the other side", await happens_within(zebra.length / 0.8 + 3.0, func() -> bool: return person.way != zebra))


## Out of the way of the walkers and of the traffic: above them.
func _hold_the_car() -> void:
	car.global_position = _above
	car.linear_velocity = Vector3.ZERO


func _check_the_traffic() -> void:
	var person: Node3D
	var let_cross := 0
	var stopped := 0
	var left := 0
	var struck := [0]
	settings.adjust("traffic", settings.TRAFFICS.size() - 1)
	world.traffic.restart()
	await seconds(1.0)
	for trial in 4:
		person = _put_at_a_crossing()
		var zebra: RefCounted = person.next
		var middle: Vector3 = zebra.place(zebra.length / 2.0) - world.offset
		var lane := trial % 2
		var lanes: RefCounted = world.traffic.lanes
		world.traffic._create(lane, lanes.follow(lane, 0, middle + world.offset, true) * lanes.SPACING - 60.0)
		var state := {crossed = false, stopped = null}
		await happens_within(25.0, func() -> bool:
			state.crossed = state.crossed or person.way == zebra
			for other: Node3D in world.traffic.traffic_cars:
				var gap := other.global_position.distance_to(middle)
				if gap < 20.0 and other.v < 2.0:
					state.stopped = other
				if person.way == zebra:
					var from: Vector3 = person.position - other.global_position
					struck[0] += int(absf(from.dot(other.global_basis.x)) < other.half_size.x and absf(from.dot(other.global_basis.z)) < other.half_size.y)
			return state.crossed and person.way != zebra)
		let_cross += int(state.crossed)
		if state.stopped != null:
			var driver: Node3D = state.stopped
			stopped += 1
			left += int(await happens_within(8.0, func() -> bool: return driver.v > 1.5))
	verify("in the traffic, %d people out of 4 cross, %d times a driver makes way, nobody is hit (%d)" % [let_cross, stopped, struck[0]],
			let_cross >= 3 and stopped >= 3 and struck[0] == 0)
	process_frame.disconnect(_hold_the_car)
	verify("and drives on afterwards (%d times)" % left, left >= stopped - 1)
