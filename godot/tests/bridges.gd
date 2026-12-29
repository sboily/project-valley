extends "res://tests/support/game_test.gd"
## The bridges of the route: from one railing to the other, there is something under the wheels everywhere.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/bridges.gd -- 106.78 107.63
## Arguments: the middle of each bridge (km).

const AROUND := 24.0  ## looked at before and after the middle (m)
const ALONG := 1.0  ## between two looks (m)
const ACROSS := 0.1  ## between two rays, narrower than a wheel (m)
const WIDEST := 12.0  ## from the axis of the route to a railing (m)
const RAILS := [0.44, 0.72, 1.04]  ## heights at which it is looked for: the middle of its bars (m)
const DEEPEST := 0.35  ## what is lower than this under the road is a hole (m)
const FEWEST := 5  ## looks between two railings, for a bridge to have been seen


func run() -> void:
	open_world(float(arguments[0]))
	for place in arguments:
		world.placement.go_to(float(place))
		await wait_for_scenery()
		_check_bridge(float(place))


func _check_bridge(km: float) -> void:
	var holes: Array[String] = []
	var looks := 0
	for step in range(-roundi(AROUND / ALONG), roundi(AROUND / ALONG) + 1):
		var at := km + step * ALONG / 1000.0
		var i := int(at / 0.006)
		var here: Vector3 = world.points[i].lerp(world.points[i + 1], at / 0.006 - i)
		var right: Vector3 = (world.points[i + 1] - world.points[i]).cross(Vector3.UP).normalized()
		var left_edge := -_to_railing(here, -right)
		var right_edge := _to_railing(here, right)
		if maxf(-left_edge, right_edge) >= WIDEST:
			continue
		looks += 1
		for k in range(1, int((right_edge - left_edge) / ACROSS)):
			var place := here + right * (left_edge + k * ACROSS)
			if _hit(place + Vector3.UP * RAILS[0], place - Vector3.UP * DEEPEST).is_empty():
				holes.append("km %.3f, %.1f m to the right" % [at, left_edge + k * ACROSS])
	verify("km %.2f: %d looks between two railings" % [km, looks], looks >= FEWEST)
	verify("km %.2f: %d holes %s" % [km, holes.size(), "; ".join(holes.slice(0, 4))], holes.is_empty())


## Distance from this place of the road to the first railing in this direction, WIDEST if there is none (m).
func _to_railing(here: Vector3, direction: Vector3) -> float:
	var closest := WIDEST
	for height: float in RAILS:
		var from := here + Vector3.UP * height
		var hit := _hit(from, from + direction * WIDEST)
		if hit:
			closest = minf(closest, (hit.position + world.offset - from).length())
	return closest


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from - world.offset, to - world.offset, 0xFFFFFFFF, [world.car.get_rid()])
	return world.get_world_3d().direct_space_state.intersect_ray(ray)
