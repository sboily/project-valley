class_name FlightModel
extends RefCounted
## How the microlight flies: made for sightseeing. Left alone, it goes straight on, level, at its cruising speed. It
## banks to turn, gains speed on the way down and loses some on the way up; it cannot fall out of the sky. On the ground
## it rolls on its three wheels, and leaves it once it is fast enough. Where the ground and the walls are is for
## microlight.gd to say.

const GRAVITY := 9.81
const SLOWEST := 14.0  ## the wing carries it from there on (m/s)
const CRUISE := 23.0
const FASTEST := 42.0
const THRUST := 0.45  ## how fast the speed follows the throttle (1/s)
const WEIGHT := 0.35  ## share of the slope that it feels on the way up or down
const STEEPEST := Vector2(0.45, 0.34)  ## nose down, nose up (rad)
const MOST_BANK := 0.9  ## rad
const HANDINESS := Vector2(2.2, 1.7)  ## how fast it banks, and lifts its nose (1/s)
const LIFT_OFF := Vector2(15.0, 20.0)  ## speeds at which it leaves the ground: if asked, by itself (m/s)
const FASTEST_ROLL := 26.0  ## (m/s)
const FRICTION := 1.6  ## of the wheels (m/s²)
const BRAKES := 7.0  ## (m/s²)
const PIVOT := 0.7  ## how fast it turns on the ground (rad/s)

var speed := CRUISE  ## through the air (m/s)
var heading := 0.0  ## around y, from +z towards +x (rad)
var pitch := 0.0  ## nose up (rad)
var bank := 0.0  ## to the right (rad)
var rolling := false  ## on its wheels
var strain := Vector2.ZERO  ## how hard the pilot pulls the bar: to the right, back (-1 to 1); for the picture


## turn: to the right; climb: upwards; throttle: faster (all from -1 to 1).
func fly(delta: float, turn: float, climb: float, throttle: float) -> void:
	var wanted := lerpf(CRUISE, FASTEST, throttle) if throttle > 0.0 else lerpf(CRUISE, SLOWEST, -throttle)
	speed += (wanted - speed) * (1.0 - exp(-THRUST * delta)) - GRAVITY * sin(pitch) * WEIGHT * delta
	speed = maxf(speed, SLOWEST)
	var nose := climb * (STEEPEST.y if climb > 0.0 else STEEPEST.x)
	strain = Vector2(turn - bank / MOST_BANK, climb - pitch / STEEPEST.y).limit_length()
	pitch = lerpf(pitch, nose, 1.0 - exp(-HANDINESS.y * delta))
	bank = lerpf(bank, turn * MOST_BANK, 1.0 - exp(-HANDINESS.x * delta))
	heading = wrapf(heading - GRAVITY * tan(bank) / speed * delta, -PI, PI)


## slope: of the ground, uphill ahead (rad).
func roll(delta: float, turn: float, climb: float, throttle: float, slope: float) -> void:
	if throttle > 0.0:
		speed += (lerpf(0.0, FASTEST_ROLL, throttle) - speed) * (1.0 - exp(-THRUST * delta))
	else:
		speed = move_toward(speed, 0.0, lerpf(FRICTION, BRAKES, -throttle) * delta)
	strain = Vector2(turn, climb).limit_length()
	var grip := maxf(smoothstep(0.0, 4.0, speed), throttle) / (1.0 + maxf(speed - 8.0, 0.0) * 0.15)
	heading = wrapf(heading - turn * PIVOT * grip * delta, -PI, PI)
	bank = lerpf(bank, 0.0, 1.0 - exp(-8.0 * delta))
	pitch = lerpf(pitch, slope, 1.0 - exp(-8.0 * delta))
	if speed > (LIFT_OFF.x if climb > 0.2 else LIFT_OFF.y):
		rolling = false
		pitch = maxf(pitch, 0.1)


## The wheels have touched the ground.
func touch_down() -> void:
	rolling = true


## It has run into something: it swings away from it, slower.
func bounce(normal: Vector3) -> void:
	var away := ahead().bounce(normal)
	var level := Vector3(away.x, 0.0, away.z)
	if level.length() > 0.05:
		heading = atan2(level.x, level.z)
	bank *= 0.3
	pitch = clampf(asin(clampf(away.y, -1.0, 1.0)), 0.0, STEEPEST.y)
	speed = maxf(speed * 0.7, SLOWEST)


func ahead() -> Vector3:
	return Vector3(sin(heading) * cos(pitch), sin(pitch), cos(heading) * cos(pitch))


## Its attitude: +z is ahead, +y up.
func attitude() -> Basis:
	return Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, bank)


## Turns towards this direction at once.
func face(direction: Vector3) -> void:
	heading = atan2(direction.x, direction.z)
