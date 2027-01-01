extends "res://tests/support/game_test.gd"
## Lower town: a complete lap in the player's car, from the station to the centre and back.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/briancon.gd

var lane := PackedVector3Array()


func run() -> void:
	open_world(115.0)
	if not world.route.has("briancon"):
		print("Briançon town survey absent from this scenery pack")
		return
	var town: Dictionary = world.route.briancon
	for p: Array in town.lane:
		lane.append(Vector3(p[0], p[1], p[2]))
	verify("station, shops and stops", town.shops.size() > 100 and town.stops.size() > 25)
	verify("a closed loop from the station to the centre", lane.size() > 1600 and lane[-1].distance_to(lane[0]) < 1.3)
	_check_map()
	world.car.keyboard = false
	world.placement.set_down({position = lane[0], heading = (lane[4] - lane[0]).normalized(), half_width = 0.0})
	await wait_for_scenery()
	await steps(30)
	_check_road()
	_check_wheels()
	_check_railway()
	await _drive()
	await _shuttle()
	await _crossings()


func _crossings() -> void:
	# Check the middle of the decks. At a short culvert both endpoints are on the approach roads.
	settings.adjust("traffic", 0)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [world.car.get_rid()])
	# At a steep approach it is the continuity across the joint that matters.
	for joint: Array in [
		[Vector3(49550.5, 1205.53, 14561.795), Vector3(1, 0, 0.054)],
		[Vector3(50048.7, 1210.18, 14608.195), Vector3(0.41, 0, 0.91)],  # Rue Centrale
		[Vector3(49562.85, 1205.34, 14659.59), Vector3(-0.84, 0, 0.54)],  # Avenue Maurice Petsche
		[Vector3(50132.34, 1212.78, 14560.77), Vector3(0.54, 0, 0.84)],
	]:
		var centre: Vector3 = joint[0]
		if not world.scenery.ground_ready(centre):
			world.placement.set_down(world.network.nearest(centre, 20.0))
			await wait_for_scenery()
			await steps(5)
		var previous := INF
		var worst := 0.0
		for i in range(-20, 21):
			var p: Vector3 = centre + joint[1] * (i * 0.1) - world.offset
			ray.from = p + Vector3.UP * 1.6
			ray.to = p - Vector3.UP * 2.0
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				worst = INF
				break
			if is_finite(previous):
				worst = maxf(worst, absf(hit.position.y - previous))
			previous = hit.position.y
		verify("deck joint at %s, step %.3f m" % [centre, worst], worst < 0.08)
	for p: Vector3 in [
		Vector3(49816.9, 1203.50, 14871.94),  # level crossing
		Vector3(49424, 1198.44, 15956.2),  # road underneath the railway
		Vector3(50148, 1228.72, 14866.5),  # hillside on Avenue du Col de l'Izoard
		Vector3(50147.92, 1228.51, 14863.5),
		Vector3(50148.14, 1229.69, 14881.24),
		Vector3(50503.96, 1308.4, 14828.39),
		Vector3(48393.8, 1175.34, 17088.5),  # Route de Gap
		Vector3(48312.45, 1174.5, 17128.65),
		Vector3(48471.25, 1176.15, 17042.9),
		Vector3(48231.35, 1173.66, 17167.35),
	]:
		if not world.scenery.ground_ready(p):
			world.placement.set_down(world.network.nearest(p, 20.0))
			await wait_for_scenery()
			await steps(5)
		ray.from = p - world.offset + Vector3.UP * 1.6
		ray.to = p - world.offset - Vector3.UP * 2.0
		var hit := space.intersect_ray(ray)
		verify("road surface at %s" % p, not hit.is_empty() and absf(hit.position.y + world.offset.y - p.y) < 0.2)


func _check_map() -> void:
	var landmarks: Dictionary = load("res://src/menu/map/aerial_map.gd").BRIANCON
	world.menu.open("map")
	var map: Control = world.menu.map
	var offered: Array[String] = []
	for button: Button in map._list.get_children():
		if landmarks.has(button.text):
			offered.append(button.text)
			button.pressed.emit()
			verify("start at " + button.text, map.choice.is_open() and map.choice.position.distance_to(landmarks[button.text]) < 24)
	verify("all four town destinations", offered.size() == 4 and offered.has("Gare de Briançon"))
	world.menu.close()


func _shuttle() -> void:
	world.day_cycle.hour = 11
	var service: Node = world.scenery.get_node("BrianconShuttle")
	verify("traffic off", service._fleet.is_empty())
	world.placement.set_down({position = lane[165], heading = (lane[169] - lane[165]).normalized(), half_width = 0.0})
	await wait_for_scenery()
	settings.adjust("traffic", 2)
	await steps(STEPS_PER_SECOND)
	verify("both shuttles in service", service._fleet.size() == 2 and service._halts.size() >= 4)
	if service._fleet.is_empty():
		return
	var bus: Node3D = service._fleet[0]
	var start := bus.position
	await steps(3 * STEPS_PER_SECOND)
	verify("waiting for passengers at the station", bus.visible and bus.position.is_equal_approx(start))
	await steps(10 * STEPS_PER_SECOND)
	verify("left the station", bus.position.distance_to(start) > 9.0)
	world.day_cycle.hour = 23
	await steps(STEPS_PER_SECOND)
	verify("end of service", service._fleet.is_empty())


func _check_road() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [world.car.get_rid()])
	var uneven: Array[int] = []
	var blocked: Array[int] = []
	for i in lane.size():
		var at: Vector3 = lane[i] - world.offset
		ray.from = at + Vector3.UP * 1.4
		ray.to = at - Vector3.UP * 2.0
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y - at.y) > 0.46:
			uneven.append(i)
		ray.from = at + Vector3.UP * 0.65
		ray.to = lane[(i + 1) % lane.size()] - world.offset + Vector3.UP * 0.65
		if not space.intersect_ray(ray).is_empty():
			blocked.append(i)
	verify("ground along the shuttle line %s" % str(uneven.slice(0, 10)), uneven.is_empty())
	verify("nothing across the shuttle line %s" % str(blocked.slice(0, 10)), blocked.is_empty())


# A kerb across the end of a bridge can hide between two centreline probes.
func _check_wheels() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [world.car.get_rid()])
	var worst := 0.0
	var where := Vector3.ZERO
	for side in [-0.74, 0.74]:
		var last := INF
		for i in lane.size() + 1:
			var across := (lane[(i + 3) % lane.size()] - lane[i - 3]).cross(Vector3.UP).normalized()
			var start := lane[i % lane.size()]
			var end := lane[(i + 1) % lane.size()]
			for step in 4:
				var p: Vector3 = start.lerp(end, step * 0.25) + across * side
				ray.from = p - world.offset + Vector3.UP * 1.4
				ray.to = p - world.offset - Vector3.UP * 2.0
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					verify("ground under wheel at %s" % p, false)
					return
				var y: float = hit.position.y
				if is_finite(last) and absf(y - last) > worst:
					worst = absf(y - last)
					where = p
				last = y
	verify("largest wheel step %.3f m at %s" % [worst, where], worst < 0.08)


func _check_railway() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [world.car.get_rid()])
	# The road runs obliquely to the rails. Test the driveable width on both sides.
	var centre: Vector3 = Vector3(49816.9, 1203.5, 14871.94) - world.offset
	var along := Vector3(0.87, 0, -0.49).normalized()
	for side in [-1.6, 1.6]:
		var wheel: Vector3 = centre + along.cross(Vector3.UP) * side
		ray.from = wheel - along * 6 + Vector3.UP * 0.64
		ray.to = wheel + along * 6 + Vector3.UP * 0.64
		verify("clear of level crossing barriers at %s" % side, space.intersect_ray(ray).is_empty())
		for i in range(-16, 17):
			var sample := wheel + along * (i * 0.25)
			ray.from = sample + Vector3.UP
			ray.to = sample - Vector3.UP
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf(hit.position.y - centre.y) > 0.085:
				verify("level surface across rails at %s" % (sample + world.offset), false)
				return
	verify("flush with the rails in both directions", true)


func _drive() -> void:
	var car: RigidBody3D = world.car
	var next := 0
	var last := 0
	var worst := 0.0
	for tick in 430 * STEPS_PER_SECOND:
		var here: Vector3 = world.world_position()
		while next < lane.size() and lane[next].slide(Vector3.UP).distance_to(here.slide(Vector3.UP)) < 5.2:
			next += 1
			last = tick
		if next == lane.size() or tick - last > 6 * STEPS_PER_SECOND:
			break
		var aim := (lane[next] - here).slide(Vector3.UP)
		var turn := car.global_basis.z.signed_angle_to(aim, Vector3.UP)
		car.steer_input = clampf(turn * 2.25, -1.0, 1.0)
		var wanted := lerpf(7.5, 3.9, smoothstep(0.06, 0.31, absf(turn)))
		var speed := car.linear_velocity.dot(car.global_basis.z)
		car.gas = clampf((wanted - speed) * 0.5, 0.0, 0.6)
		car.brake = clampf((speed - wanted) * 0.3, 0.0, 1.0)
		worst = maxf(worst, aim.length())
		await physics_frame
	verify("driven %d of %d m, at %s" % [next, lane.size(), world.world_position()], next == lane.size())
	verify("stayed on the road, still upright", worst < 8 and car.global_basis.y.y > 0.9)
