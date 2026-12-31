extends "res://tests/support/game_test.gd"
## Check the full driving corridor including the left lane and the approaches to bridges.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/road_surface.gd

const ACROSS := [-0.74, -0.37, 0.0, 0.37, 0.74]  ## fractions of the half width
const HEIGHT := 2.35  ## clearance above the road (m)
const TOLERANCE := 0.105  ## allowable difference from the height of the axis (m)
const GROUP := 60  ## route points checked at each stop
const LANES := {4464: [-3.49, 0.0, 3.49], 4896: [-5.93, -1.96, 1.96], 7884: [-1.96]}  ## distances to the right (m)


func run() -> void:
	open_world(0.078)
	var step := float(world.route.step)
	var last := roundi(21000.0 / step)
	var crossings: Dictionary = load("res://src/world/grenoble/pedestrian_crossings.gd").KERBS
	var defects: Array[String] = []
	var samples := 0
	for start in range(roundi(60.0 / step), last + 1, GROUP):
		var end := mini(start + GROUP, last + 1)
		world.placement.go_to((start + end - 1) * 0.5 * step / 1000.0)
		await frames(24)  # let the scenery update its list of tiles after the jump
		await wait_for_scenery()
		for m: int in crossings:
			if start * step <= m and m < end * step:
				_check_crossing(m, m / step, crossings[m])
		for m: int in LANES:
			if start * step <= m and m < end * step:
				_check_lines(m, roundi(m / step), LANES[m])
		var space := world.get_world_3d().direct_space_state
		for i in range(start, end):
			var right: Vector3 = (world.points[i + 1] - world.points[i - 1]).cross(Vector3.UP).normalized()
			for fraction: float in ACROSS:
				var across := float(world.route.width[i]) * 0.5 * fraction
				var p: Vector3 = world.points[i] - world.offset + right * across
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * HEIGHT, p - Vector3.UP * TOLERANCE, 0xFFFFFFFF, [world.car.get_rid()])
				var hit := space.intersect_ray(ray)
				samples += 1
				if hit.is_empty() or hit.position.y - p.y > TOLERANCE:
					var obstacle := "no ground" if hit.is_empty() else str(hit.collider.get_path())
					defects.append("km %.3f, offset %.2f m, %s" % [i * step / 1000.0, across, obstacle])
	verify("%d defects in %d samples %s" % [defects.size(), samples, ", ".join(defects.slice(0, 4))], defects.is_empty())


## A single set of markings must remain after joining the carriageways. On the Rondeau bridge
## the motorway markings directly underneath belong to a different road and must stay there.
func _check_lines(m: int, i: int, expected: Array) -> void:
	var along: Vector3 = (world.points[i + 1] - world.points[i - 1]).slide(Vector3.UP).normalized()
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), world.points[i] - world.offset)
	var seen := PackedFloat32Array()
	var old := 0
	for pattern in ["*road_marking", "LaneMarkings"]:
		for part: MeshInstance3D in world.find_children(pattern, "MeshInstance3D", true, false):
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


## Look along the crossing in the loaded meshes, including the next tile and service roads.
## Between kerbs a missing band leaves a gap wider than either a stripe or the space between stripes.
func _check_crossing(m: int, at: float, edges: Array) -> void:
	var i := floori(at)
	var p: Vector3 = world.points[i].lerp(world.points[i + 1], at - i) - world.offset
	var along: Vector3 = world.points[i + 1] - world.points[i - 1]
	along = along.lerp(world.points[i + 2] - world.points[i], at - i).slide(Vector3.UP).normalized()
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), p)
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
