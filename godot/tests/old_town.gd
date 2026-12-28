extends "res://tests/support/game_test.gd"
## The old town of Briançon: nothing stands across its streets, the ground is under each of them, and a car goes down the
## Grande Rue from the Pignerol gate to the lower gate.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/old_town.gd

const RAMPARTS := Rect2(50380.0, 13970.0, 370.0, 340.0)  ## east and south (m)
const MAIN_STREET := "Grande Rue"
const PACE := 7.0  ## (m/s)
const AHEAD := 6.0  ## the car aims at the point of the street this far in front of it (m)
const LONGEST := 90.0  ## for the way down (s)
const BUMPER := 0.7  ## height of the rays above the street (m)
const TALLEST_STEP := 0.6  ## between the street of the map and the ground (m)

var car: RigidBody3D


func run() -> void:
	open_world(1.0)
	car = world.car
	car.keyboard = false
	var way := _way_down()
	world.placement.set_down({position = way[0], heading = (way[4] - way[0]).normalized(), half_width = 1.5})
	await wait_for_scenery()
	_check_streets()
	await _drive_down()


## The points of the main street, from the highest to the lowest: it never climbs.
func _way_down() -> PackedVector3Array:
	var points: Array[Vector3] = []
	for number in range(1, world.network.names.size()):
		if world.network.names[number] == MAIN_STREET:
			for i in range(world.network.starts[number], world.network.starts[number + 1]):
				if RAMPARTS.has_point(Vector2(world.network.points[i].x, world.network.points[i].z)):
					points.append(world.network.points[i])
	points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	return PackedVector3Array(points)


func _check_streets() -> void:
	var blocked: Array[String] = []
	var uneven: Array[String] = []
	var count := 0
	for s: int in world.network.around(RAMPARTS.get_center(), RAMPARTS.size.x):
		var a: Vector3 = world.network.points[s]
		var b: Vector3 = world.network.points[s + 1]
		var number: int = world.network.road(s)
		if world.network.is_private(number) or not (RAMPARTS.has_point(Vector2(a.x, a.z)) and RAMPARTS.has_point(Vector2(b.x, b.z))):
			continue
		count += 1
		var place := "%s (%.0f, %.0f, %.0f)" % [world.network.names[number], a.x, a.y, a.z]
		if _hit(a + Vector3.UP * BUMPER, b + Vector3.UP * BUMPER) or _hit(b + Vector3.UP * BUMPER, a + Vector3.UP * BUMPER):
			blocked.append(place)
		var ground := _hit(a + Vector3.UP * 1.6, a - Vector3.UP * 3.0)
		if ground.is_empty() or absf(ground.position.y + world.offset.y - a.y) > TALLEST_STEP:
			uneven.append(place)
	verify("%d pieces of street inside the ramparts" % count, count > 300)
	verify("nothing across them %s" % ", ".join(blocked), blocked.is_empty())
	verify("ground under each of them %s" % ", ".join(uneven), uneven.is_empty())


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from - world.offset, to - world.offset, 0xFFFFFFFF, [car.get_rid()])
	return world.get_world_3d().direct_space_state.intersect_ray(ray)


func _drive_down() -> void:
	var way := _way_down()
	var next := 0
	var most_aside := 0.0
	for i in roundi(LONGEST * STEPS_PER_SECOND):
		var here: Vector3 = car.global_position + world.offset
		while next < way.size() - 1 and Vector2(way[next].x - here.x, way[next].z - here.z).length() < AHEAD:
			next += 1
		if next == way.size() - 1:
			break
		var wanted := (way[next] - here) * Vector3(1, 0, 1)
		car.steer_input = clampf(car.global_basis.z.signed_angle_to(wanted, Vector3.UP) * 2.0, -1.0, 1.0)
		var speed: float = car.linear_velocity.dot(car.global_basis.z)
		car.gas = clampf((PACE - speed) * 0.4, 0.0, 0.6)
		car.brake = clampf((speed - PACE) * 0.3, 0.0, 1.0)
		most_aside = maxf(most_aside, world.network.nearest(here, 30.0, true).get("distance", 30.0))
		await physics_frame
	verify("down the %s, %.0f m: %d points out of %d" % [MAIN_STREET, way[0].distance_to(way[-1]), next + 1, way.size()], next == way.size() - 1)
	verify("never further than %.1f m from the middle, still on its wheels" % most_aside, most_aside < 2.0 and car.global_basis.y.y > 0.9)
