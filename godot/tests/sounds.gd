extends "res://tests/support/game_test.gd"
## Records what the game sounds like during a short drive: idling, acceleration, lift-off, braking, tight bend, verge.
## GAME_TEST=1 CAR=0 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --script res://tests/sounds.gd --
## FILE.wav [KM] [inside]
## Plays in real time (no --fixed-fps). Also writes FILE.csv: time, engine speed, gear, speed, throttle, sliding.

const DURATION := 20.0  ## (s)

var car: RigidBody3D


func run() -> void:
	open_world(float(argument(1, "92")))
	car = world.car
	if arguments.size() > 2:
		world.camera.view = world.camera.View.INTERIOR
	await wait_for_ground()
	car.keyboard = false
	var recorder := AudioEffectRecord.new()
	recorder.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, recorder)
	recorder.set_recording_active(true)
	var lines: Array[String] = []
	for i in roundi(DURATION * STEPS_PER_SECOND):
		var time := i * STEP
		_drive(time)
		await physics_frame
		lines.append("%.3f,%.0f,%d,%.2f,%.2f,%.2f" % [
			time, car.drivetrain.rpm, car.drivetrain.gear, car.linear_velocity.length(), car.gas, car.running_gear.slides])
	recorder.set_recording_active(false)
	recorder.get_recording().save_to_wav(arguments[0])
	FileAccess.open(arguments[0].get_basename() + ".csv", FileAccess.WRITE).store_string("\n".join(lines))


## Follows the road loosely, then goes into a slide.
func _drive(time: float) -> void:
	var sliding := time > 16.5 and time < 19.0
	car.gas = 1.0 if sliding or time > 2.0 and time < 12.0 else 0.0
	car.brake = 1.0 if time > 14.0 and time < 16.0 else 0.0
	car.handbrake = 1.0 if time > 17.2 and time < 18.0 else 0.0
	var ahead: Vector3 = world.points[mini(world.players[0].index + 5, world.points.size() - 1)] - world.offset - car.global_position
	car.steer_input = 1.0 if sliding else clampf(ahead.normalized().dot(car.global_basis.x) * 4.0, -1.0, 1.0)
