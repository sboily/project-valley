extends "res://tests/support/game_test.gd"
## Assisted driving, outside a race: full throttle and nothing else, with traffic.
## GAME_TEST=1 TRAFFIC=2 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/assisted_driving.gd -- KM DIRECTION SECONDS

const TOO_WIDE := 1.0  ## over the edge of the road, a failure from this far (m)
const TOO_LONG := 20.0  ## stopped, a failure from this long (s)
const WORTH_EXPLAINING := 5.0  ## stopped for this long, the reason is printed (s)
const BETWEEN_CRASHES := 3.0  ## a contact sooner than this belongs to the same crash (s)

var driver: Variant  ## of the assisted car
var over_edge := 0.0  ## at the worst (m)
var stopped := 0.0  ## (s)
var longest_stop := 0.0
var crashes := 0
var _since_crash := BETWEEN_CRASHES


func run() -> void:
	var km := float(arguments[0])
	var direction := float(arguments[1])
	var duration := float(arguments[2])
	settings._values.assisted = true
	open_world(km)
	if direction < 0.0:
		world.placement.go_to(km, -1.0)
	await wait_for_scenery()
	driver = world.car.assisted
	var start: float = driver.u
	Input.action_press("accelerate")
	for i in roundi(duration * STEPS_PER_SECOND):
		await physics_frame
		let_scenery_load()
		_watch_the_road()
		_watch_for_crashes()
	var covered: float = absf(driver.u - start) * driver.road_path.spacing / 1000.0
	print("km %s towards %s: %.1f km in %.0f s (%.0f km/h), over the edge by %.1f m, longest stop %.0f s, %d crash(es) with a car" % [
		arguments[0], "Briançon" if direction > 0.0 else "Grenoble", covered, duration, covered / duration * 3600.0, over_edge, longest_stop, crashes])
	failures += int(over_edge > TOO_WIDE or longest_stop > TOO_LONG)


func _watch_the_road() -> void:
	over_edge = maxf(over_edge, absf(driver.n) - world.road_path.half_width(driver.u))
	var before := stopped
	stopped = stopped + STEP if driver.v < 0.5 else 0.0
	longest_stop = maxf(longest_stop, stopped)
	if before <= WORTH_EXPLAINING and stopped > WORTH_EXPLAINING:
		_explain_stop()


func _explain_stop() -> void:
	print("  stopped: km %.2f, offset %.1f of %.1f, shifted %.1f towards %.1f, limit %.1f, clear %.1f" % [
		world.players[0].km(), driver.n, world.road_path.half_width(driver.u), driver.shifted, driver.wanted_shift, driver.ceiling, driver.free_speed])
	for other: Variant in load("res://src/road/road_view.gd").around(driver):
		print("    a car %.0f m away, offset %.1f, %.0f km/h" % [other.distance, other.n, other.speed * 3.6])


func _watch_for_crashes() -> void:
	_since_crash += STEP
	if _since_crash < BETWEEN_CRASHES or world.car.get_contact_count() == 0:
		return
	if world.car.get_colliding_bodies().any(func(body: Node) -> bool: return body is RigidBody3D):
		crashes += 1
		_since_crash = 0.0
