class_name Drivetrain
extends RefCounted
## Engine, clutch and gearbox. Engine speed follows the driven wheels; the clutch slips when pulling away and between two
## gears.

const REVERSE := -1
const FASTEST_BACKWARDS := 11.0  ## (m/s)

var gear := 1  ## REVERSE, or 1 to the number of gears
var rpm: float
var max_rpm: float
var running := true  ## false: engine off, at the pump or out of fuel (fuel.gd)
var power := 0.0  ## what the engine delivers (W)
var manual := false  ## the driver changes gear
var declutched := 0.0  ## clutch pedal of the steering wheel: 1, the engine no longer holds the wheels
var may_reverse := true  ## automatic gearbox with a steering wheel: the brake was released at a standstill
var requested := 0  ## gears asked and not yet engaged
var _car: Car
var _scale: float  ## mass relative to the first car's
var _ratios: Array[float] = []  ## gearbox and final drive together
var _idle: float
var _shift_time: float
var _radius: float  ## of the rear wheels
var _wheel_speed := 0.0  ## rotation of the driven wheels, negative backwards (rad/s)
var _shifting := 0.0  ## time left in the gear change (s)


func _init(car: Car) -> void:
	_car = car
	var spec := car.spec
	_scale = car.mass / Car.REFERENCE_MASS
	_ratios.assign(spec.gears.map(func(ratio: float) -> float: return ratio * spec.final_drive))
	_idle = spec.idle
	max_rpm = spec.max_rpm
	_shift_time = spec.shift_time
	_radius = spec.radii.y
	rpm = _idle


func stop() -> void:
	gear = 1
	requested = 0
	rpm = _idle


## The engine turns: it has fuel, and collisions have not finished it off.
func is_turning() -> bool:
	return running and not _car.damage.broken_down()


func is_shifting() -> bool:
	return _shifting > 0.0


## Engine speed at this pace, in this gear.
func _rpm_at(v: float, in_gear: int) -> float:
	return v / _radius * _ratios[in_gear - 1] * 60.0 / TAU


## Manual gearbox: asks for gears up (positive) or down.
func ask(steps: int) -> void:
	requested = clampi(requested + steps, -2, 2)


## The pedal that moves the car: in reverse, with an automatic gearbox, the two swap roles.
func throttle() -> float:
	return _car.gas if gear > 0 or manual else _car.brake


## The pedal that brakes.
func brake_pedal() -> float:
	return _car.brake if gear > 0 or manual else _car.gas


## The gear that suits a car set down at this speed.
func match_speed(v: float) -> void:
	while gear < _ratios.size() and _rpm_at(v, gear) > max_rpm * 0.6:
		gear += 1


## v: speed of the car forwards; wheel_speed: rotation of the driven wheels (rad/s).
func update(delta: float, v: float, wheel_speed: float) -> void:
	_shifting = maxf(0.0, _shifting - delta)
	_wheel_speed = wheel_speed
	if not is_turning():
		gear = 1
		requested = 0
		rpm = move_toward(rpm, 0.0, delta * 2200.0)
		return
	if _car.retained:
		gear = 1
		requested = 0
		rpm = lerpf(rpm, lerpf(_idle, max_rpm * 0.72, _car.gas), 1.0 - exp(-6.0 * delta))
		return
	var foot := throttle()
	if manual:
		_engage_request(v)
	else:
		_choose_direction(v)
	var ratio := _ratios[maxi(gear, 1) - 1]
	var wheels := absf(wheel_speed) * ratio * 60.0 / TAU
	var launch := max_rpm * 0.33 * maxf(foot, 0.0) if absi(gear) == 1 else 0.0  # the clutch slips
	var goal := lerpf(maxf(wheels, _idle + launch), lerpf(_idle, max_rpm, foot), declutched)
	rpm = lerpf(rpm, clampf(goal, _idle, max_rpm * 1.03), 1.0 - exp(-14.0 * delta))
	if gear > 0 and _shifting <= 0.0 and not manual:
		_choose_gear(absf(v))


## Manual gearbox: one gear at a time. Refuses reverse while moving, and downshifts that would over-rev the engine.
func _engage_request(v: float) -> void:
	if requested == 0 or _shifting > 0.0:
		return
	var direction := signi(requested)
	requested -= direction
	var wanted := gear + direction if gear + direction != 0 else direction
	if wanted > _ratios.size() or wanted == REVERSE and v > 1.5 or gear == REVERSE and v < -1.5:
		return
	if direction < 0 and wanted > 0 and _rpm_at(v, wanted) > max_rpm * 1.06:
		return
	gear = wanted
	_shifting = _shift_time


## Automatic gearbox, at a standstill: the brake engages reverse, the throttle goes forwards again. Still rolling
## backwards, the throttle brakes first.
func _choose_direction(v: float) -> void:
	if v < 0.6 and may_reverse and _car.brake > 0.05 and _car.gas < 0.05 and v > -30.0 and _car.handbrake < 0.5 and not (gear > 0 and v > 0.3):
		gear = REVERSE
	elif gear == REVERSE and (_car.gas > 0.05 and v > -0.6 or v > 0.6):
		gear = 1


## Automatic gearbox: the harder the throttle is pressed, the later it shifts.
func _choose_gear(pace: float) -> void:
	var here := pace / _radius * _ratios[gear - 1] * 60.0 / TAU
	if here > max_rpm * lerpf(0.457, 0.957, _car.gas) and gear < _ratios.size():
		gear += 1
		_shifting = _shift_time
	elif gear > 1 and here * _ratios[gear - 2] / _ratios[gear - 1] < max_rpm * lerpf(0.3, 0.743, _car.gas):
		gear -= 1
		_shifting = _shift_time


## Torque of the engine at this share of its maximum speed, as a share of its best (0 to 1).
func _curve(x: float) -> float:
	var c: Vector3 = _car.spec.curve
	return clampf(c.x + c.y * x + c.z * x * x, 0.0, 1.0)


## Total torque at the driven wheels (N·m), positive forwards, engine braking included. Also computes the power.
func torque(v: float) -> float:
	power = 0.0
	if not is_turning() or _car.retained:
		return 0.0
	var gas := _car.gas
	if gear == REVERSE:
		var pace := maxf(-v, -_wheel_speed * _radius)  # wheels that spin do not race either
		var backwards := -throttle() * (1.0 - declutched) * 2100.0 * _scale * clampf(1.0 - pace / FASTEST_BACKWARDS, 0.0, 1.0)
		power = maxf(backwards * v / _radius, 0.0)
		return backwards
	var spec := _car.spec
	var x := clampf(rpm / max_rpm, 0.0, 1.05)
	var limiter := clampf((1.0214 - x) / 0.0214, 0.0, 1.0)
	var full: float = spec.torque * (_curve(x) * limiter) * 0.9 * _car.damage.engine_share() * _car.extra_power * (0.15 if _shifting > minf(0.06, _shift_time * 0.3) else 1.0)
	power = gas * full / 0.9 * rpm * TAU / 60.0
	var engine_braking: float = (1.0 - gas) * (12.0 + 38.0 * x) * spec.torque / 370.0 * clampf(v * 0.5, 0.0, 1.0)
	return (1.0 - declutched) * _ratios[gear - 1] * (gas * full - engine_braking)


## Inertia of the engine as the driven wheels feel it: more in the low gears, none while the clutch is open.
func inertia_at_wheels() -> float:
	return 0.07 * _car.spec.torque / 370.0 * pow(_ratios[maxi(gear, 1) - 1], 2.0) * 0.5 if _shifting <= 0.0 else 0.0


## The most the engine can deliver (W), at its best speed.
func max_power() -> float:
	var better := 0.0
	for i in range(5, 11):
		var x := i / 10.0
		better = maxf(better, _curve(x) * x)
	return better * float(_car.spec.torque) * 0.9 * max_rpm * TAU / 60.0
