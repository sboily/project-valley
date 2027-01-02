extends "res://tests/support/game_test.gd"
## Survey every public street of the Briançon scenery, including both wheel tracks.
## Optional argument: output file for a JSON report. Coordinates are in the game's world frame.

const TOWN := preload("res://src/world/briancon/directions.gd").AREA
const SPACING := 0.2  # m between vertical rays
const TRACK := 0.76  # m between the car centre and either wheel
const STEP_LIMIT := 0.08  # m after subtracting the surveyed grade
# Anchor on the street, first and last samples relative to the anchor, trial speed in m/s.
# Anchor positions survive a renumbering of the network. Test two-way streets in both directions.
const DRIVES := [
	[Vector3(49932.8, 1213.6, 14496.8), -13, 13, 5.5],  # Rue Centrale
	[Vector3(50041.8, 1234.6, 14376.7), -4, 3, 5.5],  # Avenue de la République
	[Vector3(50043.9, 1234.2, 14382.1), -4, 3, 5.5],  # Rue Général Rostolland
	[Vector3(50631.1, 1344.3, 14064.1), -4, 3, 5.5],  # both sides of the retaining wall
	[Vector3(50636.8, 1347.5, 14064.9), -3, 3, 5.5],  # Chemin de Ronde
	[Vector3(50204.5, 1284.3, 14026.5), -5, 4, 5.5],  # Chemin de la Tour
	[Vector3(50188.3, 1258.8, 14253.2), -5, 4, 5.5],
	[Vector3(49510.9, 1206.6, 14315.7), -6, 5, 3.2],  # Prorel
	[Vector3(49435.9, 1221, 14169.7), -8, 8, 3.2],
	[Vector3(50112.2, 1227.7, 15610.95), -4, 4, 4.5],  # Pont de Cervières
]

var _ray: PhysicsRayQueryParameters3D
var _space: PhysicsDirectSpaceState3D
var _issues: Array[Dictionary] = []
var _length := 0.0
var _samples := 0
var _missing := 0
var _blocked := 0
var _segments := 0
var _worst := 0.0
var _worst_at := Vector3.ZERO
var _lateral := 0


func run() -> void:
	open_world(115)
	if not world.route.has("briancon"):
		verify("Briançon scenery installed", false)
		return
	world.car.keyboard = false
	_ray = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [world.car.get_rid()])
	_space = world.get_world_3d().direct_space_state
	var streets: RoadNetwork = world.network
	var cells := {}
	for road in streets.types.size():
		if streets.is_private(road):
			continue
		for i in range(streets.starts[road], streets.starts[road + 1] - 1):
			var p := streets.points[i].lerp(streets.points[i + 1], 0.5)
			if TOWN.has_point(Vector2(p.x, p.z)):
				var cell := Vector2i(floori(p.x / 512), floori(p.z / 512))
				cells.get_or_add(cell, []).append(i)
	for cell: Vector2i in cells:
		var segments: Array = cells[cell]
		for i: int in segments:
			var a := streets.points[i]
			var b := streets.points[i + 1]
			if not world.scenery.ground_ready(a) or not world.scenery.ground_ready(b):
				await _visit(a.lerp(b, 0.5))
				if not await loads_within(PATIENCE, func() -> bool: return _loaded(a) and _loaded(b)):
					verify("loaded both ends of segment %d" % i, false)
					return
			_survey(streets, i, a, b)
		print("Cell ", cell, " surveyed ", _segments, " segments, ", _issues.size(), " findings")
	if not arguments.is_empty():
		var file := FileAccess.open(arguments[0], FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify({metres = _length, segments = _segments, samples = _samples, issues = _issues}))
			file.close()
		else:
			verify("write survey to " + arguments[0], false)
	verify("%d segments, %.1f km and %d samples" % [_segments, _length / 1000, _samples], _length > 75000)
	verify("%d missing ground samples" % _missing, _missing == 0)
	verify("%d blocked centre lines" % _blocked, _blocked == 0)
	# The main route (road 0) has raised splitter islands. On side streets
	# a sharp rise of a full kerb height across a tyre track is a regression.
	var kerbs := 0
	for issue: Dictionary in _issues:
		if issue.kind == "step" and issue.value >= 0.115 and streets.road(issue.segment) != 0:
			kerbs += 1
	verify("%d kerb-height steps on side streets" % kerbs, kerbs == 0)
	verify("largest abrupt step %.3f m near %s" % [_worst, _worst_at], _worst < 0.18)
	verify("%d lateral contacts" % _lateral, _lateral == 0)
	await _drive_bends(streets)


func _drive_bends(streets: RoadNetwork) -> void:
	for drive: Array in DRIVES:
		var anchor: Vector3 = drive[0]
		var spot := streets.nearest(anchor, 6, true)
		if spot.is_empty():
			verify("street near %s" % anchor, false)
			continue
		var road: int = spot.road
		var first := streets.starts[road]
		var end := streets.starts[road + 1]
		var at := first
		for i in range(first + 1, end):
			if streets.points[i].distance_to(anchor) < streets.points[at].distance_to(anchor):
				at = i
		var line := streets.points.slice(maxi(first, at + drive[1]), mini(end, at + drive[2] + 1))
		if line.size() < 5:
			verify("enough room for a drive near %s" % anchor, false)
			continue
		await _drive(line, drive[3])
		if not streets.one_way(road):
			line.reverse()
			await _drive(line, drive[3])


func _drive(line: PackedVector3Array, wanted: float) -> void:
	var car: RigidBody3D = world.car
	car.brake = 0
	car.gas = 0
	car.steer_input = 0
	world.placement.set_down({position = line[0], heading = (line[1] - line[0]).normalized(), half_width = 0.0})
	await frames(24)
	await wait_for_scenery()
	await steps(35)
	var next := 1
	var last := 0
	for tick in 30 * STEPS_PER_SECOND:
		var here: Vector3 = world.world_position()
		while next < line.size() and here.distance_to(line[next]) < 2.1:
			next += 1
			last = tick
		if next >= line.size() or tick - last > 6 * STEPS_PER_SECOND:
			break
		# Aim a fixed distance ahead on the actual polyline. Skipping a whole four-metre
		# segment in a tight bend makes the driver cut across the inside pavement.
		var target := line[next]
		var closest := Geometry3D.get_closest_point_to_segment(here, line[next - 1], target)
		var remaining := closest.distance_to(target)
		if remaining > 3.6:
			target = closest.move_toward(target, 3.6)
		elif next + 1 < line.size():
			target = target.move_toward(line[next + 1], 3.6 - remaining)
		var aim := (target - here).slide(Vector3.UP)
		var yaw := car.global_basis.z.signed_angle_to(aim, Vector3.UP)
		car.steer_input = clampf(yaw * 1.72, -1, 1)
		var speed := car.linear_velocity.dot(car.global_basis.z)
		car.gas = clampf((wanted - speed) * 0.45, 0.0, 0.75)
		car.brake = clampf((speed - wanted) * 0.4, 0.0, 0.87)
		await physics_frame
	verify("drove from %s to %s, reached %s" % [line[0], line[-1], world.world_position()], next == line.size() and car.global_basis.y.y > 0.9)


# ground_ready also checks neighbouring tiles up to 90 m away. A ray needs only its own tile.
func _loaded(p: Vector3) -> bool:
	var cell: Vector2i = world.scenery.cell_at(p)
	return world.scenery.tiles.has(cell) and not world.scenery._bodies.has(cell)


func _visit(p: Vector3) -> void:
	world.placement.set_down(world.network.nearest(p, 10.0, true))
	await frames(24)
	await wait_for_scenery()
	await steps(5)


func _hit(a: Vector3, b: Vector3) -> Dictionary:
	_ray.from = a - world.offset
	_ray.to = b - world.offset
	return _space.intersect_ray(_ray)


func _survey(streets: RoadNetwork, i: int, a: Vector3, b: Vector3) -> void:
	var road := streets.road(i)
	var right := (b - a).cross(Vector3.UP).normalized()
	var length := a.distance_to(b)
	if length < 0.01:
		return
	_length += length
	_segments += 1
	var lane := 0.0 if streets.one_way(road) else clampf(streets.half_widths[road] - 1.45, 0.0, 1.55)
	var offsets := [0.0, lane + TRACK, lane - TRACK]
	if lane > 0.0:
		offsets.append_array([-lane + TRACK, -lane - TRACK])
	for offset: float in offsets:
		var side := right * offset
		var bumper := side + Vector3.UP * 0.72
		var obstacle := _hit(a + bumper, b + bumper)
		if obstacle.is_empty():
			obstacle = _hit(b + bumper, a + bumper)
		if not obstacle.is_empty():
			if offset == 0.0:
				_blocked += 1
			else:
				_lateral += 1
			_record(i, "obstacle", obstacle.position + world.offset, offset, 0.0)
		_profile(i, a + side, b + side, offset, ceili(length / SPACING))


func _profile(i: int, a: Vector3, b: Vector3, offset: float, count: int) -> void:
	var previous := INF
	var worst := STEP_LIMIT
	var where := Vector3.ZERO
	var deviation := 0.6
	var high := Vector3.ZERO
	_samples += count + 1
	for j in count + 1:
		var p := a.lerp(b, clampf(float(j) / count, 0.002, 0.998))
		var hit := _hit(p + Vector3.UP * 1.6, p - Vector3.UP * 3.0)
		if hit.is_empty():
			_missing += 1
			_record(i, "gap", p, offset, 0.0)
			previous = INF
			continue
		var error: float = hit.position.y + world.offset.y - p.y
		if absf(error) > deviation:
			deviation = absf(error)
			high = p
		if is_finite(previous) and absf(error - previous) > worst:
			worst = absf(error - previous)
			where = p
		previous = error
	if worst > STEP_LIMIT:
		if worst > _worst:
			_worst = worst
			_worst_at = where
		_record(i, "step", where, offset, worst)
	if deviation > 0.6:
		_record(i, "height", high, offset, deviation)


func _record(i: int, kind: String, p: Vector3, offset: float, value: float) -> void:
	var streets: RoadNetwork = world.network
	_issues.append({segment = i, street = streets.names[streets.road(i)], kind = kind, offset = offset,
			x = p.x, y = p.y, z = p.z, value = value})
