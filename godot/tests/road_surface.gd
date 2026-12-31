extends "res://tests/support/game_test.gd"
## Check the driving corridor including the left lane and the approaches to bridges.
## Append -- full for the main route to Briançon, without the side roads.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/road_surface.gd

const ACROSS := [-0.74, -0.37, 0.0, 0.37, 0.74]  ## fractions of the half width
const HEIGHT := 2.35  ## clearance above the road (m)
const TOLERANCE := 0.105  ## allowable difference from the height of the axis (m)
const GROUP := 60  ## route points checked at each stop
## Lane samples counted from the Grenoble end of each traffic path, grouped by the nearest road marker.
const INWARD := {288: [26, 150], 960: [265, 356], 2664: [808, 905], 4008: [1315, 1335],
	4416: [1460, 1497], 4452: [1534, 1560], 6816: [2294, 2322], 7230: [2440, 2454], 7542: [2538, 2559],
	12828: [4300, 4345], 17064: [5698, 5758]}
const OUTWARD := {3834: [1262, 1298], 4182: [1388, 1400], 4530: [1475, 1520], 17064: [5656, 5705]}
const LANES := {252: [-1.86], 3912: [-5.97, -1.96, 1.96], 4050: [-2.72, 1.83], 4464: [-3.49, 0.0, 3.49], 4896: [-5.93, -1.96, 1.96],
	5358: [1.68, 5.05, 8.40], 6498: [1.68, 5.05, 8.40], 6912: [1.68, 5.05, 8.40],
	7506: [1.68, 5.05], 7884: [-1.96], 8604: [-3.55, 0, 3.55], 11694: [-2.06, 2.06],
	12048: [-3.55, 0, 3.55], 12540: [-3.55, 0, 3.55], 12906: [-1.96, 1.96], 13530: [-3.55, 0, 3.55],
	13920: [-3.55, 0, 3.55], 15420: [-3.53, 0.0, 3.53], 15720: [-3.53, -0.45, 0.45, 3.53],
	15834: [-3.53, 3.53], 17016: [0.0, 3.55], 17118: [-3.55, 0.0, 3.55]}  ## distances to the right (m)


## Independent ramp surveys. Unlike the markers on the straight motorway,
## these coordinates follow each branch for 100 m from the tie-in, around the
## curve. x is forward, y is height, z is towards the right shoulder.
const RAMPS := {
	3900: [Vector3(-69.19, -4.65, -26.42), Vector3(-63.5, -4.63, -24.55), Vector3(-55.9, -4.31, -22.04),
		Vector3(-50.2, -3.83, -20.16), Vector3(-44.5, -3.23, -18.28), Vector3(-33.1, -1.84, -14.55),
		Vector3(-27.39, -1.16, -12.71), Vector3(-21.6, -0.58, -11.10), Vector3(-15.79, -0.13, -9.56),
		Vector3(-9.92, 0.12, -8.18), Vector3(-4.05, 0.14, -6.83), Vector3(2, 0.02, -5.46),
		Vector3(9, -0.05, -4.37), Vector3(18, -0.04, -3.78), Vector3(24, 0.04, -3.02),
		Vector3(30, 0.16, -1.82), Vector3(36, 0.28, 0.03), Vector3(48, 0.52, 2.13)],
	4008: [Vector3(-3, -0.03, 4), Vector3(-3.2, -0.25, 13), Vector3(-3, -0.3, 18),
		Vector3(-3.8, -0.4, 22), Vector3(-6, -0.4, 25), Vector3(-10, -0.37, 26.4),
		Vector3(-24, -0.35, 25.8), Vector3(-40, -0.5, 23.2), Vector3(-64, -0.73, 18.1),
		Vector3(-86, -0.85, 13.4)],
	4158: [Vector3(0, -0.25, 5.25), Vector3(16, -0.19, 5.2), Vector3(32, -0.4, 5.1),
		Vector3(56, -0.36, 5.1), Vector3(64, -0.35, 5.7), Vector3(72, -0.34, 8.9),
		Vector3(76, -0.3, 13.3), Vector3(78.6, -0.31, 18.4), Vector3(79.5, -0.29, 26.2),
		Vector3(81.8, -0.33, 30.4), Vector3(91, -0.56, 32.4)],
	4650: [Vector3(0, -0.29, 7.7), Vector3(-7, -0.49, 10), Vector3(-17.5, -0.65, 15.5),
		Vector3(-27, -0.71, 23), Vector3(-35.2, -0.75, 31.7), Vector3(-47.8, -0.84, 47.5),
		Vector3(-55.6, -0.96, 56.6), Vector3(-65, -1.13, 64), Vector3(-75.6, -1.33, 69.6),
		Vector3(-79.4, -1.39, 70.9)],
	5388: [Vector3(0, -0.16, 8.56), Vector3(11.5, -0.40, 10.7), Vector3(23, -0.73, 14.1),
		Vector3(33.7, -1.12, 19.4), Vector3(43.3, -1.56, 26.5), Vector3(51.7, -1.97, 34.9),
		Vector3(59.4, -2.28, 44.2), Vector3(67.2, -2.50, 53.3), Vector3(75.2, -2.63, 62.2), Vector3(80.7, -2.68, 68.1)],
	6570: [Vector3(0, -0.17, 8.4), Vector3(12.8, -0.38, 10.6), Vector3(23.9, -0.62, 14.4),
		Vector3(33.1, -0.88, 21.8), Vector3(39.9, -1.17, 31.4), Vector3(44.6, -1.46, 42.2),
		Vector3(47.3, -1.75, 53.8), Vector3(47.2, -2.0, 65.7), Vector3(44.4, -2.21, 77.1), Vector3(41.7, -2.33, 83.9)],
	6954: [Vector3(0, -0.11, 9.24), Vector3(13.4, 0, 12.4), Vector3(25.1, 0.20, 15.6),
		Vector3(36.7, 0.36, 18.8), Vector3(48.4, 0.55, 21.4), Vector3(60.4, 0.79, 23),
		Vector3(72.4, 1.09, 23.6), Vector3(84.4, 1.43, 23.7), Vector3(100.5, 1.89, 23.4)],
	7446: [Vector3(0, -0.09, 9), Vector3(-16, -0.17, 9.1), Vector3(-32, -0.23, 8.9),
		Vector3(-48, -0.27, 8.4), Vector3(-64, -0.27, 7.7), Vector3(-80, -0.32, 6.8),
		Vector3(-102, -0.43, 5.45)],
	7932: [Vector3(0, 0.27, -6.2), Vector3(16, 0.4, -8.4), Vector3(32, 0.55, -10.4),
		Vector3(48, 0.61, -12.1), Vector3(64, 0.67, -13.6), Vector3(80, 0.73, -14.5),
		Vector3(102, 0.76, -15.5)],
	13524: [Vector3(0, 0.06, -6.35), Vector3(24, 0.17, -8.15), Vector3(56, 0.27, -11),
		Vector3(72, 0.31, -12.25), Vector3(102, 0.44, -13.95)],
	13608: [Vector3(0, -0.03, 7.15), Vector3(8, 0.12, 7.45), Vector3(17, 0.28, 7.7),
		Vector3(24, -0.08, 7.85), Vector3(36, -0.14, 8.25), Vector3(72, -0.01, 9.35),
		Vector3(102, 0.1, 10.3)],
	15510: [Vector3(0, -0.33, 7), Vector3(-16, -0.26, 7.8), Vector3(-32, -0.35, 9.4),
		Vector3(-44, -0.64, 10.9), Vector3(-56, -1.15, 12.4), Vector3(-72, -1.91, 14.05),
		Vector3(-80, -2.12, 14.1), Vector3(-88, -2.16, 12.8), Vector3(-102, -1.9, 7.9)],
	15756: [Vector3(0, 0.05, -6.15), Vector3(-24, -0.05, -6.75), Vector3(-48, -0.24, -7.8),
		Vector3(-64, -0.34, -9.15), Vector3(-80, -0.4, -11.05), Vector3(-102, -0.48, -14.6)],
}


const MOUNTAIN_LINES := {
	18162: [-3.55, 0, 3.55], 22974: [-2.55, 2.55], 27522: [-2.8, 0, 2.8], 37038: [-3.55, 0, 3.55],
	64740: [-2.95, 0, 2.95], 87564: [-5.25, -1.75, 1.75, 5.25], 89064: [-5.25, -1.75, 1.75, 5.25],
}
## Incoming lanes on a ring still need their give-way line. Exits and
## approaches to parallel carriageways must be free of transverse dashes.
const GIVE_WAY := [30162, 48597, 50013, 102288, 106959, 110082, 111822, 114276, 115668]
const THROUGH := [18165, 19814, 19820, 22973, 27521, 30219, 37035, 48498, 49912, 50064, 108261, 110124, 114339]
## Atlas X coordinates at the lower left of the face, for each direction.
const BOUNDARIES := {19806: [1206, 0], 25902: [1496, 1711], 30105: [1926, 2101],
	88041: [309, 584], 106056: [1102, 1420], 108597: [1420, 1102]}


func run() -> void:
	open_world(0.078)
	_check_style_change()
	var step := float(world.route.step)
	_check_turns(step)
	var last := roundi(21000.0 / step)
	var crossings: Dictionary = load("res://src/world/grenoble/pedestrian_crossings.gd").KERBS.duplicate()
	var lines := LANES.duplicate()
	var median := PackedFloat32Array()
	if "full" in arguments:
		last = int(world.stretches[0].last) - 1
		median.resize(last + 1)
		for strip: Array in world.route.medians:
			for j in strip[1].size():
				median[int(strip[0]) + j] = strip[1][j]
		lines.merge(MOUNTAIN_LINES)
		var details := load("res://src/world/route_details.gd")
		for m: int in details.CROSSINGS:
			var width := float(world.route.width[roundi(m / step)]) * 0.5
			crossings[m] = details.KERBS.get(m, [-width, width])
	var defects: Array[String] = []
	var samples := 0
	for start in range(roundi(60.0 / step), last + 1, GROUP):
		var end := mini(start + GROUP, last + 1)
		world.placement.go_to((start + end - 1) * 0.5 * step / 1000.0)
		await frames(24)  # let the scenery update its list of tiles after the jump
		await wait_for_scenery()
		# A visible tile can still be waiting for its collision bodies. The group is
		# wider than the player's loading zone, so wait for both ends as well.
		var ready := func() -> bool:
			return world.scenery.ground_ready(world.points[start]) and world.scenery.ground_ready(world.points[end - 1])
		if not await loads_within(PATIENCE, ready):
			verify("ground around %d m" % (start * step), false)
			return
		await frames(2)
		for m: int in INWARD:
			if start * step <= m and m < end * step:
				_traffic(m, 1, INWARD[m][0], INWARD[m][1])
		for m: int in OUTWARD:
			if start * step <= m and m < end * step:
				_traffic(m, 0, OUTWARD[m][0], OUTWARD[m][1])
		for m: int in crossings:
			if start * step <= m and m < end * step:
				_check_crossing(m, m / step, crossings[m])
		for m: int in RAMPS:
			if start * step <= m and m < end * step:
				_check_branch(m, roundi(m / step))
		if start * step <= 3810 and 3810 < end * step:
			_check_chardonnet(roundi(3810 / step))
		if start * step <= 3900 and 3900 < end * step:
			_check_rondeau(roundi(3900 / step))
		if start * step <= 15822 and 15822 < end * step:
			_check_signal(roundi(15822 / step))
		if start * step <= 17064 and 17064 < end * step:
			_check_bypass(step)
		for m: int in GIVE_WAY + THROUGH:
			if start * step <= m and m < end * step:
				_check_priority(m, m / step, m in GIVE_WAY)
		for m: int in BOUNDARIES:
			if start * step <= m and m < end * step:
				_check_boundary(m, roundi(m / step))
		for m: int in lines:
			if start * step <= m and m < end * step:
				_check_lines(m, roundi(m / step), lines[m])
		var space := world.get_world_3d().direct_space_state
		for i in range(start, end):
			var right: Vector3 = (world.points[i + 1] - world.points[i - 1]).cross(Vector3.UP).normalized()
			var m := roundi(i * step)
			if m >= 5322 and m <= 5376 or m >= 6468 and m <= 6558 or m >= 6894 and m <= 6942 or m >= 7488 and m <= 7530:
				_check_slip(m, world.points[i] - world.offset, right, space)
			for fraction: float in ACROSS:
				var across := float(world.route.width[i]) * 0.5 * fraction
				if m > 21000:
					# Probe the driving lanes on either side of any central island.
					if fraction == 0:
						continue
					across = signf(fraction) * lerpf(median[i], float(world.route.width[i]) * 0.5, absf(fraction))
				var p: Vector3 = world.points[i] - world.offset + right * across
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * HEIGHT, p - Vector3.UP * TOLERANCE, 0xFFFFFFFF, [world.car.get_rid()])
				var hit := space.intersect_ray(ray)
				samples += 1
				if hit.is_empty() or hit.position.y - p.y > TOLERANCE:
					var obstacle := "no ground" if hit.is_empty() else str(hit.collider.get_path())
					defects.append("km %.3f, offset %.2f m, %s" % [i * step / 1000.0, across, obstacle])
	verify("%d defects in %d samples %s" % [defects.size(), samples, ", ".join(defects.slice(0, 4))], defects.is_empty())


func _check_priority(m: int, at: float, expected: bool) -> void:
	var i := floori(at)
	var frame: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, i, world.offset)
	frame.origin = world.points[i].lerp(world.points[i + 1], at - i) - world.offset
	var count := 0
	for part: MeshInstance3D in world.find_children("*road_marking", "MeshInstance3D", true, false):
		if not part.visible:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var vertices: PackedVector3Array = (frame.inverse() * part.global_transform) * arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in range(0, indices.size(), 3):
			var color := colors[indices[k]]
			if absf(color.r - 0.5) < 0.01 and absf(color.b - 0.05) < 0.005:
				var p := (vertices[indices[k]] + vertices[indices[k + 1]] + vertices[indices[k + 2]]) / 3.0
				if absf(p.x) < 2.2 and absf(p.z) < 3.6 and absf(p.y) < 0.35:
					count += 1
	verify("priority at %d m (%d triangles)" % [m, count], count >= 6 if expected else count == 0)


func _check_boundary(m: int, i: int) -> void:
	var road: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, i, world.offset)
	var found := [false, false]
	for part: MeshInstance3D in world.find_children("*_signs", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh
		for j in mesh.get_surface_count():
			if mesh.surface_get_name(j) != "signs":
				continue
			var data := mesh.surface_get_arrays(j)
			var points: PackedVector3Array = (road.inverse() * part.global_transform) * data[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
			for k in data[Mesh.ARRAY_INDEX]:
				var p := points[k]
				if absf(p.x) < 3.5 and absf(p.z) < 7 and absf(p.y - 1.7) < 0.6:
					var direction := 0 if p.z > 0 else 1
					if roundi(uv[k].x * 4096) == BOUNDARIES[m][direction]:
						found[direction] = true
	verify("town panels at %d m" % m, found[0] and (found[1] or BOUNDARIES[m][1] == 0))


func _check_turns(step: float) -> void:
	var largest := 0.0
	for i in range(roundi(3780 / step), roundi(4572 / step)):
		var before: Vector3 = world.points[i] - world.points[i - 1]
		var after: Vector3 = world.points[i + 1] - world.points[i]
		largest = maxf(largest, rad_to_deg(before.angle_to(after)))
	verify("largest change of heading at the Rondeau %.1f degrees" % largest, largest < 30.0)
	for m in [3810, 4470]:
		var i := roundi(m / step)
		var point: Vector3 = world.points[i]
		var k: int = world.traffic.lanes.nearest(0, 0, point, 1600)
		var car: Vector3 = world.traffic.lanes.points[0][k]
		var right: Vector3 = world.road_path.right(i)
		var expected := 3.38 if m == 3810 else -1.73
		var start: Dictionary = world.placement.on_route(i)
		verify("traffic in turn lane at %d m" % m, absf(right.dot(car - point) - expected) < 0.35)
		verify("player in turn lane at %d m" % m, absf(right.dot(start.position - point) - expected) < 0.35 and start.half_width == 0)
		verify("assisted turn at %d m" % m, absf(world.road_path.offset_at(world.road_path.OUTBOUND, i) - expected) < 0.35)


## Both wheel tracks need asphalt. A horizontal ray also catches the old
## guardrail, which used to stand in the middle of the added lane.
func _check_slip(m: int, centre: Vector3, right: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var from := centre + Vector3.UP * 0.52
	var ray := PhysicsRayQueryParameters3D.create(from, from + right * 8.28, 0xFFFFFFFF, [world.car.get_rid()])
	var clear := space.intersect_ray(ray).is_empty()
	for offset: float in [5.92, 7.64]:
		var point := centre + right * offset
		ray.from = point + Vector3.UP * 1.0
		ray.to = point - Vector3.UP * 0.18
		var hit := space.intersect_ray(ray)
		clear = clear and not hit.is_empty() and hit.collider.get_parent().name == "SlipRoad"
	verify("clear exit lane at %d m" % m, clear)


func _check_branch(m: int, i: int) -> void:
	var space := world.get_world_3d().direct_space_state
	var road: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, i, world.offset)
	var ramp := Curve3D.new()
	for p: Vector3 in RAMPS[m]:
		ramp.add_point(road * p)
	var clear := true
	var length := floori(ramp.get_baked_length()) if m == 3900 else 100
	for distance in range(0, length + 1, 2):
		var at := ramp.sample_baked(distance)
		var right := (ramp.sample_baked(distance + 1) - ramp.sample_baked(distance - 1)).cross(Vector3.UP).normalized()
		for z in [-0.92, 0.92]:
			var p: Vector3 = at + right * z
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * HEIGHT, p - Vector3.UP * 0.28, 1, [world.car.get_rid()])
			var hit := space.intersect_ray(ray)
			var surface := "" if hit.is_empty() else str(hit.collider.get_parent().name)
			var asphalt := surface.ends_with("_streets") or surface.ends_with("_road") or surface == "SlipRoad"
			if hit.is_empty() or absf(hit.position.y - p.y) > 0.28 or (m == 3900 and not asphalt):
				clear = false
				print("  ramp %d + %d m offset %.2f: %s" % [m, distance, z, "no ground" if hit.is_empty() else hit.collider.get_path()])
	verify("%d m of clear roadway on branch %d" % [length, m], clear and ramp.get_baked_length() >= 100)


## The playable route turns right. Check the boulevard independently so a
## misplaced island or a dip at the bridge cannot hide outside the turn.
func _check_chardonnet(i: int) -> void:
	var space := world.get_world_3d().direct_space_state
	var road: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, i, world.offset)
	var lane: PackedVector3Array = world.traffic.lanes.points[0]
	var approach: Vector3 = road.inverse() * (lane[1276] - world.offset)
	var exit: Vector3 = road.inverse() * (lane[1282] - world.offset)
	verify("traffic stays in the right-turn lane before the crossing", absf(approach.z - 3.44) < 0.23)
	verify("traffic meets the centre of the ramp after the turn", absf(exit.x - 29.30) < 0.30)
	for z: float in [-3.45, 0, 3.45]:
		var previous := 0.25
		var defects := PackedFloat32Array()
		for half_metre in range(34, 86):
			var x := half_metre * 0.5
			var p := road * Vector3(x, 0, z)
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * HEIGHT, p - Vector3.UP, 1, [world.car.get_rid()])
			var hit := space.intersect_ray(ray)
			var surface := "" if hit.is_empty() else str(hit.collider.get_parent().name)
			var y: float = previous if hit.is_empty() else hit.position.y - p.y
			if not (surface.ends_with("_streets") or surface.ends_with("_road")) or absf(y - previous) > 0.12:
				defects.append(x)
			previous = y
		verify("Chardonnet lane %.2f m, obstructions or steps at %s" % [z, defects], defects.is_empty())


## Probe from below the decks. The six lanes of the N87 must stay clear of
## each pier, and the carriageways on top must still support a vehicle.
func _check_rondeau(i: int) -> void:
	var space := world.get_world_3d().direct_space_state
	var road: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, i, world.offset)
	var lower := road.rotated_local(Vector3.UP, -atan(1.0 / 3.0))
	for x: float in [-80, -75, -67, -63, -59]:
		var clear := true
		for z: float in [-25.4, -22.1, -18.8, -15.4, -12.1, -8.8, -3.2]:
			var p := lower * Vector3(x, 0, z)
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p - Vector3.UP * 0.8, p - Vector3.UP * 5.0))
			var deck := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p - Vector3.UP * 0.4))
			if floor_hit.is_empty() or deck.is_empty() or deck.position.y - floor_hit.position.y < 4.35:
				clear = false
				print("  Rondeau clearance at x=%.1f z=%.1f" % [x, z])
		for z: float in [-17.1, -6.06, -0.5, 0]:
			var p := lower * Vector3(x, 0, z)
			var deck := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p - Vector3.UP * 0.4))
			if deck.is_empty() or not str(deck.collider.get_parent().name).ends_with("_streets"):
				clear = false
				print("  Rondeau support above deck at x=%.1f z=%.1f" % [x, z])
		verify("two road levels at the Rondeau, x=%.1f" % x, clear)


func _check_signal(i: int) -> void:
	var lanes: Variant = world.traffic.lanes
	var clear := true
	for line: Vector2 in lanes.stop_lines[0]:
		if lanes.position_at(0, line.x).distance_to(world.points[i]) < 12:
			clear = false
	verify("traffic does not stop at the Romanche merge", clear)
	var base: Vector3 = world.points[i] - world.offset
	for part: MeshInstance3D in world.find_children("*_signs", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			if part.mesh.surface_get_name(surface) != "lights":
				continue
			for p: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if (part.global_transform * p).distance_to(base) < 12:
					clear = false
	verify("no light on the Romanche merge", clear)


func _check_bypass(step: float) -> void:
	var path: Variant = world.road_path
	var clear := true
	for m in range(17028, 17100, 6):
		var i := roundi(m / step)
		var gap: float = path.offset_at(path.OUTBOUND, i)
		var place: Dictionary = world.placement.on_route(i)
		var aim: Vector3 = path.point_at(i, gap)
		clear = clear and aim.distance_to(place.position) < 0.05 and gap < path.half_width(i) - 1.1
		if m == 17064:
			verify("direct lane between island and verge", gap > 6.99 and gap < 7.94)
	verify("jump and assisted driving both follow the Vizille bypass", clear)


## Two transitions and one intentional opening between identical stripes. The latter
## must survive, even when it happens to be exactly three metres wide.
func _check_style_change() -> void:
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		paint.set_color(Color(0.12, 0.15 if k < 2 else 0.0, [0.65, 0.2165, 0.0, 0.0][k]))
		for v: int in [0, 1, 3, 0, 3, 2]:
			var x := 6.0 * k + 3.0 * (v % 2)
			var z := 0.11 if v >= 2 else -0.11
			paint.set_uv(Vector2(z, x))
			paint.add_vertex(Vector3(x, 0, z))
	paint.index()
	var original := paint.commit()
	original.surface_set_name(0, "paint")
	var part := MeshInstance3D.new()
	part.mesh = original
	var joins = load("res://src/world/road_paint.gd")
	joins.join_styles(part)
	var found: Array[float] = []
	for v: Vector3 in part.mesh.get_faces():
		found.append(v.x)
	verify("adjacent marking styles meet", 3.0 in found and 6.0 not in found and 9.0 in found and 12.0 not in found)
	verify("street opening remains", 15.0 in found and 18.0 in found)
	var once := part.mesh
	joins.join_styles(part)
	verify("a second pass leaves the paint alone", part.mesh == once and once != original)
	part.free()


## A car can be at the right height on grass. Check the actual ground under the middle
## and both wheel tracks, including the side streets and the direct slip at Vizille.
func _traffic(m: int, lane: int, first: int, end: int) -> void:
	var space := world.get_world_3d().direct_space_state
	var points: PackedVector3Array = world.traffic.lanes.points[lane]
	var defects: Array[String] = []
	for k in range(first, end):
		var i := points.size() - 1 - k if lane == 1 else k
		var right := (points[i + 1] - points[i - 1]).cross(Vector3.UP).normalized()
		for z: float in [-0.9, 0.0, 0.9]:
			var p: Vector3 = points[i] - world.offset + right * z
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * HEIGHT, p - Vector3.UP * TOLERANCE, 0xFFFFFFFF, [world.car.get_rid()])
			var hit := space.intersect_ray(ray)
			var ground := "missing" if hit.is_empty() else str(hit.collider.get_parent().name)
			if not (ground.ends_with("_streets") or ground.ends_with("_road") or ground in ["ServiceRoad", "SisteronRamp"]) or hit.position.y - p.y > TOLERANCE:
				defects.append("sample %d, %.1f m, %s" % [k, z, ground])
	verify("traffic near %d m lane %d, %d defects %s" % [m, lane, defects.size(), ", ".join(defects.slice(0, 4))], defects.is_empty())


## A single set of markings must remain after joining the carriageways. On the Rondeau bridge
## the motorway markings directly underneath belong to a different road and must stay there.
func _check_lines(m: int, i: int, expected: Array) -> void:
	var along: Vector3 = (world.points[i + 1] - world.points[i - 1]).slide(Vector3.UP).normalized()
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), world.points[i] - world.offset)
	var seen := PackedFloat32Array()
	var old := 0
	for pattern in ["*road_marking", "LaneMarkings"]:
		for part: MeshInstance3D in world.find_children(pattern, "MeshInstance3D", true, false):
			# The original instance is hidden if the replacement covers the whole tile.
			if not part.visible:
				continue
			var faces: PackedVector3Array = (frame.inverse() * part.global_transform) * part.mesh.get_faces()
			for j in range(0, faces.size(), 3):
				var p := (faces[j] + faces[j + 1] + faces[j + 2]) / 3.0
				if absf(p.x) > 4.1 or absf(p.y) > 0.55:
					continue
				if pattern == "LaneMarkings":
					seen.append(p.z)
				elif p.z > expected[0] - 0.22 and p.z < (1.45 if m == 7884 else expected[-1] + 0.22):
					old += 1
	verify("no conflicting paint at %d m (%d triangles)" % [m, old], old == 0)
	for z: float in expected:
		var error := INF
		for mark in seen:
			error = minf(error, absf(mark - z))
		verify("lane line at %d m offset %.2f m" % [m, z], error < 0.15)


## Compare the entire triangle against the crossing, including strokes whose
## endpoints both lie outside the stripes. Omit the kerbs and raised refuges.
func _check_crossing_clear(m: int, frame: Transform3D, edges: Array) -> void:
	var bands: Array[AABB] = []
	for j in range(0, edges.size(), 2):
		bands.append(AABB(Vector3(-1.43, -0.5, edges[j] + 0.10), Vector3(2.86, 1, edges[j + 1] - edges[j] - 0.20)))
	var extra := 0
	for pattern in ["*road_marking", "LaneMarkings"]:
		for part: MeshInstance3D in world.find_children(pattern, "MeshInstance3D", true, false):
			if not part.visible:
				continue
			var local := frame.inverse() * part.global_transform
			var faces: PackedVector3Array = local * part.mesh.get_faces()
			for j in range(0, faces.size(), 3):
				var rect := AABB(faces[j], Vector3.ZERO).expand(faces[j + 1]).expand(faces[j + 2])
				for band in bands:
					if band.intersects(rect):
						extra += 1
	verify("no lane lines across pedestrians at %d m (%d triangles)" % [m, extra], extra == 0)


## Look along the crossing in the loaded meshes, including the next tile and service roads.
## Between kerbs a missing band leaves a gap wider than either a stripe or the space between stripes.
func _check_crossing(m: int, at: float, edges: Array) -> void:
	var i := floori(at)
	var p: Vector3 = world.points[i].lerp(world.points[i + 1], at - i) - world.offset
	var along: Vector3 = world.points[i + 1] - world.points[i - 1]
	along = along.lerp(world.points[i + 2] - world.points[i], at - i).slide(Vector3.UP).normalized()
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), p)
	if m in [3829, 3846]:
		# Use the surveyed kerbs on the two straight streets. The driving
		# line is already curving as it crosses the first band.
		var base := roundi(3810.0 / world.route.step)
		var road: Transform3D = load("res://src/world/grenoble/street_blocks.gd").road_frame(world.points, base, world.offset)
		frame = road.translated_local(Vector3(19.4, 0.26, 0))
		if m == 3846:
			frame = road.translated_local(Vector3(29.3, 0.17, 11.6)).rotated_local(Vector3.UP, -PI / 2)
		_check_crossing_clear(m, frame, edges)
	var marks := PackedFloat32Array()
	for paint: MeshInstance3D in world.find_children("PedestrianCrossings", "MeshInstance3D", true, false):
		var faces: PackedVector3Array = (frame.inverse() * paint.global_transform) * paint.mesh.get_faces()
		for vertex in faces:
			if absf(vertex.x) < 1.6 and absf(vertex.y) < 1.0:
				marks.append(vertex.z)
	marks.sort()
	for j in range(0, edges.size(), 2):
		var previous: float = edges[j]
		var gap := 0.0
		for z in marks:
			if z > previous and z <= edges[j + 1]:
				gap = maxf(gap, z - previous)
				previous = z
		gap = maxf(gap, edges[j + 1] - previous)
		verify("crossing at %d m, %.1f to %.1f m, largest gap %.2f m" % [m, edges[j], edges[j + 1], gap], gap < 0.85)
