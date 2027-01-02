extends "res://tests/support/game_test.gd"
## Reversing and turning round with the keys fully down, on a dry, a wet and a white road, with every car: it must turn
## without sliding away nor spinning its wheels. The white lamps at the back, and the brake lights.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 120 --path godot --script res://tests/reversing.gd

const Bodywork := preload("res://tests/support/bodywork.gd")
const TRACK := Vector3(3000, 2, 3000)  ## (m)
const GROUNDS: Array[Array] = [["dry", 0.0, Vector2.ZERO], ["wet", 1.0, Vector2.ZERO], ["white", 0.0, Vector2(1.0, 0.12)]]  ## name, water, snow
const MOST_DRIFT := 16.0  ## sideways slip of the rear axle, which does not steer (degrees)
const MOST_SPIN := 6.0  ## of a wheel, compared with the ground (m/s)
const LEAST_TURN := 60.0  ## in four seconds (degrees)
const FASTEST_SPIN := 14.0  ## without the aids: what the reverse gear allows, and a little for the ground going the other way (m/s)
const WIDEST_CIRCLE := 8.0  ## of the middle of the car at a crawl, wheels at the stop; the truck is longer (m)
const WIDEST_FOR_TRUCK := 11.0
const HAIRPIN := Vector2(28.0, 13.0)  ## at this pace (km/h), a car that is not made for the fields turns within this (m)
const LEAST_BULGE := 0.004  ## of the middle of a lamp, out of the bodywork (m)
const MOST_GAP := 0.004  ## under its edge


## What a car did during a manoeuvre.
class Manoeuvre:
	var drift := 0.0  ## (degrees)
	var spin := 0.0  ## (m/s)
	var turned := 0.0  ## (degrees)

	func _to_string() -> String:
		return "turned %.0f°, slipped %.0f°, wheels %.1f m/s" % [turned, drift, spin]

	func is_clean() -> bool:
		return drift < MOST_DRIFT and spin < MOST_SPIN


var car: Variant
var controls: Variant
var road: Variant  ## snow
var sky: Variant  ## water


func run() -> void:
	controls = load("res://src/settings/controls.gd")
	road = load("res://tests/support/white_road.gd").new()
	sky = load("res://tests/support/wet_road.gd").new()
	_build_track()
	car = load("res://src/car/car.tscn").instantiate()
	root.add_child(car)
	car.season = road
	car.weather = sky
	for i in load("res://src/car/garage.gd").MODELS.size():
		car.change_to(i)
		await _check_the_lamps()
		for ground in GROUNDS:
			sky.water = ground[1]
			road.snow = ground[2]
			await _turn_round(ground[0])
		await _turn_in_circles()
	await _reverse_without_aids()
	await _set_off_after_a_wait()
	car.free()
	road.free()
	sky.free()


func _build_track() -> void:
	var track := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = TRACK
	collision.position.y = -TRACK.y / 2.0
	track.add_child(collision)
	root.add_child(track)


func _start_afresh() -> void:
	await seconds(0.3)  # the pedals come back up
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0))
	car.hold_still()
	await seconds(0.5)


# ------------------------------------------------------------------ driving

## Holds these controls for so long.
func _hold(duration: float, actions: Array[String]) -> Manoeuvre:
	var done := Manoeuvre.new()
	for action in actions:
		Input.action_press(controls.action(action, 0))
	for i in roundi(duration * STEPS_PER_SECOND):
		await physics_frame
		_observe(done)
	for action in actions:
		Input.action_release(controls.action(action, 0))
	return done


func _observe(done: Manoeuvre) -> void:
	var to_rear: Vector3 = car.global_basis * (Vector3(0, 0, car.spec.axles.y) - car.center_of_mass)
	var rear: Vector3 = car.linear_velocity + car.angular_velocity.cross(to_rear)
	if rear.length() > 1.0:
		done.drift = maxf(done.drift, rad_to_deg(atan2(absf(rear.dot(car.global_basis.x)), absf(rear.dot(car.global_basis.z)))))
	done.turned += rad_to_deg(absf(car.angular_velocity.y)) * STEP
	for wheel: Variant in car.running_gear.wheels:
		done.spin = maxf(done.spin, absf(wheel.omega * wheel.radius - wheel.speed_along))


## Forwards (m/s).
func _speed() -> float:
	return car.linear_velocity.dot(car.global_basis.z)


func _turn_round(ground: String) -> void:
	var on := "%s, %s road" % [car.spec.key, ground]
	await _start_afresh()
	var back := await _hold(4.0, ["brake", "steer_left"])
	verify("%s: backwards, wheels at the stop (%s)" % [on, back], back.is_clean() and back.turned > LEAST_TURN and _speed() < -1.5)
	var forth := await _hold(3.0, ["accelerate", "steer_right"])
	verify("%s: then forwards the other way (%s)" % [on, forth], forth.is_clean() and _speed() > 1.5)
	await _start_afresh()
	await _hold(3.0, ["brake"])
	var late := await _hold(2.0, ["brake", "steer_left"])
	verify("%s: turning while already reversing fast (%s)" % [on, late], late.is_clean())


## On a dry road, with the stick held over: how wide the car turns.
func _turn_in_circles() -> void:
	sky.water = 0.0
	road.snow = Vector2.ZERO
	var key: String = car.spec.key
	var crawl := await _circle_at(12.0)
	verify("%s: turns within %.1f m at a crawl" % [key, crawl], crawl < (WIDEST_FOR_TRUCK if key == "truck" else WIDEST_CIRCLE))
	if key in ["truck", "offroad"]:
		return
	var hairpin := await _circle_at(HAIRPIN.x)
	verify("%s: within %.1f m at the pace of a hairpin" % [key, hairpin], hairpin < HAIRPIN.y)


## Diameter of the circle that the middle of the car follows at this pace (km/h).
func _circle_at(pace: float) -> float:
	await _start_afresh()
	car.launch_at(pace / 3.6)
	Input.action_press(controls.action("steer_left", 0))
	var circle := Rect2()
	for i in roundi(8.0 * STEPS_PER_SECOND):
		Input.action_press(controls.action("accelerate", 0), clampf((pace - _speed() * 3.6) * 0.2, 0.01, 1.0))
		await physics_frame
		var here := Vector2(car.global_position.x, car.global_position.z)
		if i == roundi(3.0 * STEPS_PER_SECOND):
			circle = Rect2(here, Vector2.ZERO)
		elif circle.position != Vector2.ZERO:
			circle = circle.expand(here)
	for action: String in ["accelerate", "steer_left"]:
		Input.action_release(controls.action(action, 0))
	return maxf(circle.size.x, circle.size.y)


## Stability control off: the wheels may spin, but no faster than the reverse gear turns them.
func _reverse_without_aids() -> void:
	car.change_to(load("res://src/car/garage.gd").index_of("coupe"))
	car.stability = false
	await _start_afresh()
	var done := await _hold(4.0, ["brake", "steer_left"])
	verify("without the aids, on snow: the wheels do not race (%s)" % done, done.spin < FASTEST_SPIN)
	car.stability = true


## The brake that holds a car while its ground loads must not engage reverse when the car is let go.
func _set_off_after_a_wait() -> void:
	await _start_afresh()
	car.drivetrain.gear = 1
	car.freeze = true
	await seconds(1.0)
	car.freeze = false
	await seconds(1.0)
	verify("let go after a wait: in first gear, white lamps off", car.drivetrain.gear == 1 and not car._body.reversing_lights.lit)
	car.retained = true  # as behind the loading screen, or on a starting grid
	await seconds(0.5)
	car.retained = false
	await seconds(0.5)
	verify("the brakes that held it let go: still in first gear, white lamps off", car.drivetrain.gear == 1 and not car._body.reversing_lights.lit)
	await _hold(1.0, ["brake"])
	verify("then the brake engages reverse", car.drivetrain.gear < 0 and _speed() < -0.3)


# ------------------------------------------------------------------ lamps

func _check_the_lamps() -> void:
	sky.water = 0.0
	road.snow = Vector2.ZERO
	await _start_afresh()
	var key: String = car.spec.key
	var lamps: Variant = car._body.reversing_lights
	var out := _stand_out(lamps._lenses.mesh)
	verify("%s: the white lamps lie on the bodywork (middle %.0f mm out, edge %.0f mm)" % [key, out.x * 1000.0, out.y * 1000.0],
		out.x > LEAST_BULGE and out.y < MOST_GAP)
	var before: bool = lamps.lit
	await _hold(1.0, ["brake"])
	verify("%s: they come on in reverse gear, not before" % key, lamps.lit and lamps._halos.visible and not before and not lamps._beam.visible)
	car.headlights.lit = true
	await frames(2)
	verify("%s: in the dark they light up the road" % key, lamps._beam.visible)
	car.headlights.lit = false
	await _hold(0.2, ["accelerate"])
	verify("%s: the accelerator brakes first" % key, car.drivetrain.gear < 0 and car.drivetrain.brake_pedal() > 0.05)
	await _hold(1.5, ["accelerate"])
	verify("%s: then goes forwards, white lamps off" % key, _speed() > 1.0 and not lamps.lit and not lamps._halos.visible)


## How far the lamps stand out of the bodywork (m): the middle of the one that does the least, the edge of the one that
## does the most.
func _stand_out(lenses: Mesh) -> Vector2:
	var bodywork := Bodywork.new(car._body)
	var corners: PackedVector3Array = lenses.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = lenses.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var found := Vector2(INF, -INF)
	for side: float in [1.0, -1.0]:
		var facing := Vector3.ZERO
		for i in corners.size():
			facing += normals[i] if corners[i].x * side > 0.0 else Vector3.ZERO
		var middle := -INF
		for i in corners.size():
			if corners[i].x * side > 0.0:
				var out := _height_over(bodywork, corners[i])
				middle = maxf(middle, out)
				if normals[i].dot(facing.normalized()) < 0.6:  # the edge is steep
					found.y = maxf(found.y, out)
		found.x = minf(found.x, middle)
	return found


## Seen from behind. A single ray may slip between two triangles.
func _height_over(bodywork: Bodywork, p: Vector3) -> float:
	var out := INF
	for aside: float in [-0.0007, 0.0004, 0.0009]:
		out = minf(out, bodywork.distance(Vector3(p.x + aside, p.y + aside * 0.5, -5.0), Vector3.BACK) - (p.z + 5.0))
	return out
