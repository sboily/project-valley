extends "res://tests/support/game_test.gd"
## Measures the cars of the garage, all together on a flat track: top speed, 0 to 100 km/h, braking, cornering grip,
## attitude.
## Used to fill in "measures" in garage.gd, which the menu displays:
## GAME_TEST=1 Godot --headless --path godot --fixed-fps 120 --script res://tests/measures.gd

const TRACK := Vector3(1500, 2, 16000)  ## (m)
const BRAKING_FROM := 80.0  ## which the truck reaches too (km/h)
const CIRCLING_AT := 60.0  ## (km/h)


## One car on the track, and what has been measured of it.
class Trial:
	var car: RigidBody3D
	var top_speed := 0.0  ## (km/h)
	var to_hundred := 0.0  ## (s); 0 if it never gets there
	var braking_starts := Vector3.ZERO
	var braking_distance := 0.0  ## (m)
	var cornering := 0.0  ## lateral acceleration (g)
	var roll := 0.0  ## (degrees)
	var rest_height := 0.0  ## (m)
	var upright := true

	func speed() -> float:
		return car.linear_velocity.length() * 3.6


var trials: Array[Trial] = []


func run() -> void:
	_build_track()
	for i in load("res://src/car/garage.gd").MODELS.size():
		_line_up(i)
	await _with_all_cars(2.0, _stand_still)
	await _with_all_cars(62.0, _accelerate)
	await _with_all_cars(14.0, _brake)
	await _with_all_cars(17.0, _circle)
	for trial in trials:
		_report(trial)


func _build_track() -> void:
	var track := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = TRACK
	collision.position.y = -TRACK.y / 2.0
	track.add_child(collision)
	root.add_child(track)


func _line_up(model: int) -> void:
	var trial := Trial.new()
	trial.car = load("res://src/car/car.tscn").instantiate()
	root.add_child(trial.car)
	trial.car.change_to(model)
	trial.car.keyboard = false
	trial.car.global_position = Vector3(model * 200.0 - 500.0, 0.25, 100.0 - TRACK.z / 2.0)
	trials.append(trial)


## For this long, at each physics step, drives every car this way: a function of the trial and of the time elapsed.
func _with_all_cars(duration: float, drive: Callable) -> void:
	var time := 0.0
	while time <= duration:
		await physics_frame
		time += STEP
		for trial in trials:
			trial.upright = trial.upright and trial.car.global_basis.y.y > 0.8
			drive.call(trial, time)


func _stand_still(trial: Trial, _time: float) -> void:
	trial.car.handbrake = 1.0  # the brake pedal would engage reverse
	trial.rest_height = trial.car.global_position.y


func _accelerate(trial: Trial, time: float) -> void:
	trial.car.handbrake = 0.0
	trial.car.gas = 1.0
	if trial.speed() >= 100.0 and trial.to_hundred == 0.0:
		trial.to_hundred = time
	trial.top_speed = maxf(trial.top_speed, trial.speed())


func _brake(trial: Trial, _time: float) -> void:
	var speed := trial.speed()
	if speed > BRAKING_FROM:
		trial.car.gas = 0.0
		trial.car.brake = 0.3 if speed > BRAKING_FROM + 0.5 and speed < BRAKING_FROM + 15.0 else 1.0
		trial.braking_starts = trial.car.global_position
	elif speed > 1.0:
		trial.car.brake = 1.0
		trial.braking_distance = trial.braking_starts.distance_to(trial.car.global_position)
	else:
		trial.car.brake = 0.0
		trial.car.handbrake = 1.0


## Holds its speed while turning the wheels more and more; measured once it is really turning.
func _circle(trial: Trial, time: float) -> void:
	var car := trial.car
	car.handbrake = 0.0
	car.gas = clampf((CIRCLING_AT - trial.speed()) * 0.2, 0.0, 1.0)
	car.steer_input = clampf((time - 8.0) * 0.12, 0.0, 1.0)
	if time > 9.0:
		trial.cornering = maxf(trial.cornering, absf(car.angular_velocity.y) * car.linear_velocity.length() / 9.81)
		trial.roll = maxf(trial.roll, rad_to_deg(acos(clampf(car.global_basis.y.y, -1.0, 1.0))))


func _report(trial: Trial) -> void:
	var spec: Dictionary = trial.car.spec
	var displayed: Array = spec.measures  # top speed, 0 to 100 km/h
	var fair: bool = absf(trial.top_speed - displayed[0]) < 3.0 and absf(trial.to_hundred - displayed[1]) < 0.25 and trial.upright
	failures += int(not fair)
	print("%-12s %3.0f km/h   0-100 in %4.1f s   80-0 in %4.1f m   %.2f g cornering   roll %4.1f°   rest height %+.3f m   %s" % [
		spec.key, trial.top_speed, trial.to_hundred, trial.braking_distance, trial.cornering, trial.roll, trial.rest_height,
		"upright" if trial.upright else "ROLLED OVER"],
		"   displayed: %d km/h, %.1f s  %s" % [displayed[0], displayed[1], "ok" if fair else "TO BE CORRECTED"])
