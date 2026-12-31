extends "res://tests/support/game_test.gd"
## The guardrails: a car that leaves the road above a drop runs into something, and stays up there.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/guardrails.gd -- 57.5L 68.2R
## Arguments: places of the route (km) and the side of the drop, L or R when going towards Briançon.

const SPEED := 19.0  ## of the car when it leaves its lane (m/s)
const ANGLE := 0.38  ## at which it does (rad)
const DURATION := 2.5  ## (s)
const LOWEST := 1.0  ## a car this far under the road has fallen (m)
const FURTHEST := 1.8  ## beyond the furthest guardrail around there: the car went through it (m)
const AROUND := 24.0  ## looked at before and after the place (m)
const HEIGHT := 0.55  ## at which a guardrail is looked for (m)
const REACH := 18.0  ## from the edge of the road (m)

var car: Variant


func run() -> void:
	open_world(float(arguments[0]))
	car = world.car
	for place in arguments:
		var side := -1.0 if place.ends_with("L") else 1.0
		world.placement.go_to(float(place))
		await wait_for_scenery()
		await _leave_the_road(place, side, _look_for_gaps(place, side))


## Returns how far from the edge of the road the guardrails stand, at the most (m).
func _look_for_gaps(place: String, side: float) -> float:
	var gaps := 0
	var furthest := 0.0
	var count := roundi(AROUND)
	for step in range(-count, count + 1):
		var at := float(place) + step / 1000.0
		var here := _road_at(at)
		var from: Vector3 = here.origin + here.basis.x * side * (_half_width(at) - 0.3) + Vector3.UP * HEIGHT
		var ray := PhysicsRayQueryParameters3D.create(from, from + here.basis.x * side * REACH, 0xFFFFFFFF, [car.get_rid()])
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit:
			furthest = maxf(furthest, hit.position.distance_to(from) - 0.3)
		else:
			gaps += 1
	verify("km %s: %d m without a guardrail out of %d" % [place, gaps, 2 * count + 1], gaps == 0)
	return furthest


func _leave_the_road(place: String, side: float, guardrail: float) -> void:
	car.keyboard = false
	var here := _road_at(float(place) - 0.015)
	var forward := (-here.basis.z).rotated(Vector3.UP, -ANGLE * side)
	car.global_transform = Transform3D(Basis.looking_at(-forward), here.origin + Vector3.UP * 0.1)
	car.linear_velocity = forward * SPEED
	for wheel: Variant in car.running_gear.wheels:
		wheel.omega = SPEED / wheel.radius
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	var lowest := INF
	var furthest := 0.0
	for i in roundi(DURATION * STEPS_PER_SECOND):
		await physics_frame
		var from_axis := _from_axis(side)
		lowest = minf(lowest, from_axis.y)
		furthest = maxf(furthest, from_axis.x)
	var seen := [place, furthest, guardrail, maxf(-lowest, 0.0)]
	verify("km %s: the car went %.1f m beyond the edge of the road (guardrail: %.1f m), %.1f m under it" % seen,
		furthest < guardrail + FURTHEST and lowest > -LOWEST)


## Signed distance beyond the edge being tested, and height above the road (m).
## On a ramp the car can rebound across the other lanes without passing through the guardrail.
func _from_axis(side: float) -> Vector2:
	var p: Vector3 = car.global_position + world.offset
	var result := Vector2.ZERO
	var best := INF
	for i in range(maxi(world.players[0].index - 30, 0), mini(world.players[0].index + 60, world.points.size() - 1)):
		var a: Vector3 = world.points[i]
		var b: Vector3 = world.points[i + 1]
		var along := (b - a).slide(Vector3.UP)
		var f := clampf((p - a).dot(along) / maxf(0.001, along.length_squared()), 0.0, 1.0)
		var offset := p - a.lerp(b, f)
		var d := offset.slide(Vector3.UP).length_squared()
		if d < best:
			best = d
			var width := lerpf(world.route.width[i], world.route.width[i + 1], f)
			result = Vector2(side * offset.dot(along.cross(Vector3.UP).normalized()) - width / 2.0, offset.y)
	return result


func _half_width(km: float) -> float:
	return float(world.route.width[point_at(km)]) / 2.0


## x to the right, -z towards Briançon; in the frame of the game.
func _road_at(km: float) -> Transform3D:
	var k := km * 1000.0 / float(world.route.step)
	var a: Vector3 = world.points[int(k)]
	var b: Vector3 = world.points[int(k) + 1]
	return Transform3D(Basis.looking_at((b - a) * Vector3(1, 0, 1)), a.lerp(b, k - int(k)) - world.offset)
