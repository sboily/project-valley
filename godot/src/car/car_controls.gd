class_name CarControls
extends RefCounted
## What the player asks of their car, with the keyboard, a gamepad, a real steering wheel or assisted driving.

const EASING := 0.07  ## an autopilot turns the wheels less at high speed: divided by 1 + speed (m/s) x this
const BACKWARDS_SHARE := 0.7  ## share of the grip that the wheels may ask for in reverse
const COUNTER_STEER := Vector2(0.07, 0.2)  ## sideways slip from which the wheels follow the path of the car (rad)

var _car: Car


func _init(car: Car) -> void:
	_car = car


## What the player asks of a control, from 0 to 1.
func _pressed(action: String) -> float:
	return Input.get_action_strength(Controls.action(action, _car.seat))


func _just_pressed(action: String) -> int:
	return int(Input.is_action_just_pressed(Controls.action(action, _car.seat)))


## v: speed of the car forwards (m/s). A car waiting for its ground (frozen) does not obey.
func read(delta: float, v: float) -> void:
	var active := not _car.freeze
	var drivetrain := _car.drivetrain
	if _car.assisted and active and drivetrain.gear > 0 \
			and _car.assisted.assist(delta, _pressed("accelerate"), _pressed("brake"), _pressed("steer_left") - _pressed("steer_right")):
		_car.handbrake = 0.0
		steer_gently(delta, v)
		_allow_reverse(v, active)
		return
	if drivetrain.manual:
		drivetrain.ask(_just_pressed("gear_up") - _just_pressed("gear_down"))
	_car.handbrake = _pressed("handbrake") if active else 1.0
	var device := Settings.devices.wheel_of(_car.seat)
	if device:
		_drive_with_wheel(delta, device, active)
		_allow_reverse(v, active)
		return
	_allow_reverse(v, active)
	var foot := _pressed("brake")
	_car.gas = move_toward(_car.gas, _pressed("accelerate") if active else 0.0, delta * 4.0)
	_car.brake = move_toward(_car.brake, foot if active else 1.0, delta * (4.5 if foot > _car.brake else 9.0))
	_read_direction(delta)
	_steer(delta, v)


## Automatic gearbox: at a standstill, the brake engages reverse, but not the brake that held a car waiting for its
## ground. With the pedals of a steering wheel, only once it has been released: braking hard is not asking to go backwards.
func _allow_reverse(v: float, active: bool) -> void:
	var drivetrain := _car.drivetrain
	if not active:
		drivetrain.may_reverse = false
	elif Settings.devices.wheel_of(_car.seat) == null:
		drivetrain.may_reverse = drivetrain.may_reverse or _pressed("brake") > 0.0
	else:
		drivetrain.may_reverse = v < 1.0 and (drivetrain.may_reverse or _car.brake < 0.03)


## The steering of an autopilot: less angle at high speed.
func steer_gently(delta: float, v: float) -> void:
	_car.steering = move_toward(_car.steering, _car.steer_input * _car.spec.steer_angle / (1.0 + maxf(v, 0.0) * EASING), delta * 1.6)


## A stick is precise in the middle; a key takes a moment to go all the way.
func _read_direction(delta: float) -> void:
	var raw := _pressed("steer_left") - _pressed("steer_right")
	var analog := absf(raw) > 0.0 and absf(raw) < 0.999
	if analog:
		_car.steer_input = move_toward(_car.steer_input, signf(raw) * pow(absf(raw), 1.5), delta * 9.0)
	else:
		_car.steer_input = move_toward(_car.steer_input, raw, delta * (3.4 if raw * _car.steer_input >= 0.0 and raw != 0.0 else 7.0))


## The player asks for cornering force rather than a wheel angle: with the key fully down, the front tyres work right
## at their best slip angle, whatever the speed. If the rear steps out, the wheels follow the path of the car: that is
## counter-steering.
func _steer(delta: float, v: float) -> void:
	var slip_heading := 0.0  # direction in which the front axle travels (rad)
	var against := 0.0
	if v > 2.0:
		var sideways := _car.linear_velocity.dot(_car.global_basis.x)
		slip_heading = atan2(sideways + _car.angular_velocity.dot(_car.global_basis.y) * (_car.running_gear.wheelbase * 0.5 + 0.1), v)
		against = smoothstep(COUNTER_STEER.x, COUNTER_STEER.y, absf(sideways / v))
	var full_slip := (RunningGear.FRONT_PEAK * 1.05 + 0.5 / (1.0 + pow(maxf(v, 0.0) / 4.5, 2.0))) * float(Settings.value("steering_sensitivity"))
	var goal := _car.steer_input * full_slip + slip_heading * lerpf(against, 1.0, smoothstep(0.0, 0.35, absf(_car.steer_input)))
	var most := _most_angle(v)
	_car.steering = move_toward(_car.steering, clampf(goal, -most, most), delta * lerpf(3.4, 2.0, clampf(v / 45.0, 0.0, 1.0)))


## In reverse the wheels that steer come last and swing the car round: the faster it goes and the more slippery the
## road, the less they turn.
func _most_angle(v: float) -> float:
	var stop: float = _car.spec.steer_angle
	if v > -1.0:
		return stop
	var gear := _car.running_gear
	return minf(stop, atan(BACKWARDS_SHARE * gear.grip() * RunningGear.GRAVITY * gear.wheelbase / (v * v)))


## With a real steering wheel: the road wheels follow its angle, uncorrected, and the pedals act at once.
func _drive_with_wheel(delta: float, device: SteeringWheel, active: bool) -> void:
	var drivetrain := _car.drivetrain
	_car.gas = move_toward(_car.gas, device.gas if active else 0.0, delta * 12.0)
	_car.brake = move_toward(_car.brake, device.brake if active else 1.0, delta * 14.0)
	_car.steer_input = device.share()
	_car.steering = move_toward(_car.steering, _car.steer_input * _car.spec.steer_angle, delta * 5.0)
	drivetrain.declutched = smoothstep(0.35, 0.75, device.clutch) if drivetrain.manual else 0.0
