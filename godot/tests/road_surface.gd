extends "res://tests/support/game_test.gd"
## Check the full driving corridor including the left lane and the approaches to bridges.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/road_surface.gd

const ACROSS := [-0.74, -0.37, 0.0, 0.37, 0.74]  ## fractions of the half width
const HEIGHT := 2.35  ## clearance above the road (m)
const TOLERANCE := 0.105  ## allowable difference from the height of the axis (m)
const GROUP := 60  ## route points checked at each stop


func run() -> void:
	open_world(0.078)
	var step := float(world.route.step)
	var last := roundi(21000.0 / step)
	var defects: Array[String] = []
	var samples := 0
	for start in range(roundi(60.0 / step), last + 1, GROUP):
		var end := mini(start + GROUP, last + 1)
		world.placement.go_to((start + end - 1) * 0.5 * step / 1000.0)
		await frames(24)  # let the scenery update its list of tiles after the jump
		await wait_for_scenery()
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
