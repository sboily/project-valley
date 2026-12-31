extends "res://tests/support/game_test.gd"
## Nothing solid stands on the route where the cars drive: a flower tub once did, in the middle of Le Monêtier. Looks along the
## road on its whole width, from one kilometre to another. To be run on every stretch whose scenery has been built again.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --script res://tests/clear_road.gd -- 98 115.5

const REACH := 0.6  ## looked at from one place (km)
const EDGE := 0.5  ## not looked at, on each side: kerbs, posts, guardrails (m)
const ACROSS := 6
const HEIGHTS: Array[float] = [0.4, 0.8, 1.3]  ## (m)
const UPRIGHT := 0.6  ## a surface that faces more upwards than this can be driven on

var found := {}


func run() -> void:
	var km := float(arguments[0])
	open_world(km)
	var last := float(arguments[1])
	while km < last:
		world.placement.go_to(minf(km + REACH / 2.0, last))
		await frames(3)
		await wait_for_scenery()
		await frames(20)
		_look(km, minf(km + REACH, last))
		km += REACH
	for title: String in found:
		print("     ", found[title])
	verify("nothing stands on the road from km %s to %.1f" % [arguments[0], last], found.is_empty())


func _look(from: float, to: float) -> void:
	var road: Variant = world.road_path
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for i in range(int(from * 1000.0 / road.spacing), int(to * 1000.0 / road.spacing)):
		var wide: float = maxf(road.half_width(i) - EDGE, 0.5)
		for k in ACROSS + 1:
			var n := lerpf(-wide, wide, float(k) / ACROSS)
			for height in HEIGHTS:
				var up: Vector3 = Vector3.UP * height - world.offset
				var ray := PhysicsRayQueryParameters3D.create(road.point_at(i, n) + up, road.point_at(i + 1, n) + up)
				var hit := space.intersect_ray(ray)
				if not hit.is_empty() and hit.collider is StaticBody3D and absf(hit.normal.y) < UPRIGHT:
					var where: Array = [i * road.spacing / 1000.0, n, height]
					found["%s %d" % [hit.collider.name, i / 10]] = "km %.2f, %.1f m from the middle, %.1f m high" % where
