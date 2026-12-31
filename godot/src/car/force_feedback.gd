class_name ForceFeedback
extends RefCounted
## What the player feels in their hands: the force of a real steering wheel, or the vibrations of a gamepad.

const PAD_RHYTHM := 0.1  ## the vibration of the gamepad is revised this often (s)

var _car: Car
var _wait := 0.0
var _load_shift := 0.0  ## load on the front wheels, one side against the other, on average


func _init(car: Car) -> void:
	_car = car


## Real steering wheel. The front tyres, turned away from their path, pull the wheels straight: the harder the car
## corners, the more the wheel pulls; it goes light just before the front slides. Added to that are bumps hitting one
## wheel only, and rubber scrubbing at a standstill.
func turn_wheel(delta: float, v: float, device: SteeringWheel) -> void:
	var lateral := 0.0
	var drift := 0.0
	var slope := 0.0  # what tyre force gains when the wheels turn a little more (N/rad)
	for wheel in _car.running_gear.wheels.slice(0, 2):
		var slip := absf(wheel.bend_across) / RunningGear.TYRE_FLEX.y / RunningGear.FRONT_PEAK
		lateral += wheel.lateral
		drift += slip * 0.5
		if wheel.contact:
			var steepness := maxf(cos(RunningGear.CURVE.x * atan(RunningGear.CURVE.y * slip)), 0.0) / (1.0 + 5.4 * slip * slip)
			slope += wheel.limit * 3.13 / RunningGear.FRONT_PEAK * steepness
	var weight := _car.mass * RunningGear.GRAVITY * 0.5
	var trail := 0.35 + 0.65 * clampf(1.0 - drift / 1.6, 0.0, 1.0)  # pneumatic trail: it vanishes at the limit
	var pace := absf(v)
	var load_shift := (_car.running_gear.wheels[0].burden - _car.running_gear.wheels[1].burden) / weight
	_load_shift = lerpf(_load_shift, load_shift, 1.0 - exp(-8.0 * delta))
	var arm := trail * 0.78 * smoothstep(0.3, 3.0, pace) / weight
	var torque := -lateral * arm + (load_shift - _load_shift) * 0.35 * clampf(pace / 12.0, 0.0, 1.0)
	var damping := lerpf(0.45, 0.62, smoothstep(0.0, 8.0, pace))
	var friction := lerpf(0.16, 0.02, smoothstep(0.0, 4.0, pace))
	var quickness := CarControls.quickness_at(_car.steer_input, _car.spec.steer_angle)
	device.force_to(torque, damping, friction, slope * arm * quickness / (float(Settings.value("wheel_range")) * 0.5))
	device.indicators(_rev_lights())


## Lights of the steering wheel, from 0 to 5; they flash when it is time to change gear.
func _rev_lights() -> int:
	var share := _car.drivetrain.rpm / _car.drivetrain.max_rpm
	if _car.drivetrain.manual and share >= 0.97 and fmod(Time.get_ticks_msec() * 0.001, 0.12) >= 0.06:
		return 0
	return ceili(clampf((share - 0.55) / 0.40, 0.0, 1.0) * 5.0)


## Gamepad: verge under a wheel, anti-lock at work, tyres sliding.
func shake_pad(delta: float, v: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PAD_RHYTHM
	var verge := 0.0
	var antilock := 0.0
	for wheel in _car.running_gear.wheels:
		if wheel.contact and wheel.on_terrain:
			verge += 0.25
		if wheel.antilock < 0.9 and _car.brake > 0.1:
			antilock = 0.35
	var strong := verge * clampf(absf(v) / 20.0, 0.0, 1.0) * 0.7
	var weak := maxf(antilock * clampf(v / 5.0, 0.0, 1.0), clampf(_car.running_gear.slides - 0.3, 0.0, 0.5))
	if strong > 0.03 or weak > 0.03:
		Settings.devices.vibrate(weak, strong, 0.14, _car.seat)
