class_name RunningGear
extends RefCounted
## What links a car to the road: suspension, tyres, brakes and stability control.
##
## Each wheel is a spring resting on the ground through a ray, with its own rotation and a tyre that deforms before it
## slides (a "brush" model). The force depends on lengthwise and sideways slip at once: what is spent on braking or
## accelerating is no longer available for cornering. The wheels have their own rotation speed, computed in small steps:
## they can spin or lock. Anti-lock is always active; traction control and stability control, which brakes a single
## wheel as in a real car, depend on the "stability" setting.

const GRAVITY := 9.81
const UNDERSTEER := 0.0012  ## the wheels must turn more at high speed to follow the same bend
const SUBSTEPS := 8  ## wheel rotation steps per physics step; half as many for opponents
const LONG_PEAK := 0.10  ## lengthwise slip where the tyre grips best (10%)
const FRONT_PEAK := 0.14  ## slip angle where it grips best sideways (rad), front wheels
const REAR_PEAK := 0.115  ## same at the rear, with wider tyres: the car stays stable
const TYRE_FLEX := Vector2(0.28, 0.42)  ## distance the wheel covers before the tyre takes hold, lengthwise and sideways (m)
const CURVE := Vector2(1.35, 2.32)  ## shape and stiffness of the tyre: force = sin(shape · atan(stiffness · slip))
const REFERENCE_RADIUS := 0.385  ## of the wheels of the first car, on which forces and inertias were tuned (m)
const HANDS_OFF := 0.03  ## pedals pressed less than this count as released
const BRAKES := 12000.0  ## torque of the four brakes together, for the first car (N·m): enough to use all the grip at any speed
const PEDAL := 1.6  ## the brake pedal is gentle at first: torque = BRAKES x how far it is pressed, to this power
## Kinder than a real car, because a screen says little about speed and distance: more grip under full braking in a
## straight line, and in the bends taken slowly, between these two speeds (m/s) and below.
const BRAKING_HOLD := 1.2
const TIGHT_HOLD := 1.3
const TIGHT_PACE := Vector2(9.0, 18.0)
const UPRIGHT := 0.92  ## a tall car gets less of it: this share of what would lift its wheels, at most
const BACKWARDS := 3.0  ## in reverse, both fade away at speeds so many times lower: the car would spin round
const PIVOT := 0.5  ## with the wheels turned a lot at low speed, the inner rear wheel is held back by this share of its grip
const FREED := 0.5  ## and the differential lets go by this share
const PIVOT_ANGLE := Vector2(0.3, 0.6)  ## between these angles of the front wheels, more and more (rad)
const STRAIGHT := 0.125  ## angle of the front wheels from which braking has no more grip than usual (rad)

var wheels: Array[Wheel] = []  ## front left, front right, rear left, rear right
var snow := Vector2.ZERO  ## under the wheels, on average: what makes the car slide, what slows it down (0 to 1)
var water := 0.0  ## under the wheels, on average (0 to 1)
var slides := 0.0  ## 0 = tyres gripping, 1 = full slide
var wheelbase: float  ## distance between the axles (m)
var droop: float  ## downward travel from the rest position (m)
var bump_stop: float  ## upward travel before the bump stop (m)
var _ground_grip := 1.0  ## share of the grip that snow and water leave, on average
var _tight_hold: float  ## TIGHT_HOLD, or less for a tall car
var _pivot := 0.0  ## how much the car helps to turn tightly (0 to 1, negative to the right)
var _hold := 1.0  ## the grip given on top of that of the tyres, see BRAKING_HOLD
var _car: Car
var _scale: float  ## mass relative to the first car's: forces grow with it
var _traction: float  ## share of the torque sent to the front wheels
var _grain := FastNoiseLite.new()  ## small bumps in the ground


## body: gives the place of the wheels.
func _init(car: Car, body: CarBody) -> void:
	_car = car
	_grain.frequency = 0.55
	var spec := car.spec
	_scale = car.mass / Car.REFERENCE_MASS
	wheelbase = spec.axles.x - spec.axles.y
	droop = spec.droop
	bump_stop = spec.bump_stop
	_traction = spec.traction
	_tight_hold = clampf(steadiness(spec), 1.0, TIGHT_HOLD)
	for i in 4:
		var wheel := Wheel.new()
		wheel.rest = body.pivots[i].position
		wheel.front = i < 2
		wheel.side = 1.0 if i % 2 == 0 else -1.0
		wheel.radius = spec.radii[i / 2]
		wheel.drive_share = _traction if wheel.front else 1.0 - _traction
		wheel.compression = droop
		wheels.append(wheel)


## How many times its grip a car can take before its inner wheels lift.
static func steadiness(spec: Dictionary) -> float:
	return UPRIGHT * spec.track_width / spec.center.y / spec.grip


func stop() -> void:
	for wheel in wheels:
		wheel.stop()


## Rotation speed of the engine shaft that the driven wheels impose, before the gears (rad/s, negative backwards).
func driven_speed() -> float:
	var speed := 0.0
	for wheel in wheels:
		speed += wheel.omega * wheel.drive_share * 0.5
	return speed


## Grip of the tyres on the ground as it is, wet or snowy: 1 holds the weight of the car.
func grip() -> float:
	return _car.spec.grip * _car.extra_grip * _ground_grip * _hold


# ------------------------------------------------------------------ suspension

## A spring and a damper per wheel. The body rolls in bends and dives under braking.
func suspend(delta: float) -> void:
	for wheel in wheels:
		_feel_ground(wheel, delta)
	snow = (wheels[0].snow + wheels[1].snow + wheels[2].snow + wheels[3].snow) * 0.25
	water = (wheels[0].water + wheels[1].water + wheels[2].water + wheels[3].water) * 0.25
	_ground_grip = lerpf(1.0, Season.GRIP, snow.x) * _on_water(water)
	for i in 4:
		if wheels[i].contact:
			_carry(wheels[i], wheels[i ^ 1])


func _feel_ground(wheel: Wheel, delta: float) -> void:
	var up := _car.global_basis.y
	var anchor: Vector3 = _car.global_transform * (wheel.rest + Vector3.UP * 0.4)
	var ray := PhysicsRayQueryParameters3D.create(anchor, anchor - up * (0.4 + droop + wheel.radius), Car.GROUND_LAYER)
	var hit := _car.get_world_3d().direct_space_state.intersect_ray(ray)
	wheel.contact = not hit.is_empty() and hit.normal.dot(up) > 0.35
	if not wheel.contact:
		wheel.snow = Vector2.ZERO
		wheel.water = 0.0
		wheel.compression = move_toward(wheel.compression, 0.0, delta * 1.5)
		wheel.burden = 0.0
		return
	wheel.point = hit.position
	wheel.normal = hit.normal
	var ground := String(hit.collider.get_parent().name)
	wheel.on_terrain = ground.ends_with("terrain")
	wheel.looseness = 1.0 if wheel.on_terrain else (0.3 if ground.ends_with("parkings") else 0.0)
	wheel.snow = _car.season.under_wheel(wheel.point, wheel.looseness) if _car.season else Vector2.ZERO
	wheel.water = _car.weather.road_water(wheel.point) if _car.weather else 0.0
	# ground texture, stronger off the asphalt: you can feel the verge
	var bump := _grain.get_noise_2d(wheel.point.x, wheel.point.z) * lerpf(0.0035, 0.03, wheel.looseness)
	wheel.compression = clampf(0.4 + droop + wheel.radius - anchor.distance_to(wheel.point) + bump, 0.0, droop + bump_stop + 0.1)


## Pushes the car up. opposite: the other wheel of the axle, linked to it by the anti-roll bar.
func _carry(wheel: Wheel, opposite: Wheel) -> void:
	var spec := _car.spec
	var stiffness: float = 32000.0 * _scale * spec.spring
	var damping := _scale * sqrt(spec.spring)
	var travel := wheel.compression - droop
	var share: float = (_car.center_of_mass.z - spec.axles.y if wheel.front else spec.axles.x - _car.center_of_mass.z) / wheelbase * 0.5
	var rise := _speed_at(wheel.point).dot(wheel.normal)
	var force := _car.mass * GRAVITY * share + stiffness * travel - rise * (2300.0 if rise < 0.0 else 3500.0) * damping
	if travel > bump_stop:
		force += 190000.0 * _scale * (travel - bump_stop)
	force += (wheel.compression - opposite.compression) * (15000.0 if wheel.front else 6000.0) * _scale
	wheel.burden = clampf(force, 0.0, 17000.0 * _scale)
	_car.apply_force(wheel.normal * wheel.burden, wheel.point - _car.global_position)


## Speed of a point of the car (m/s).
func _speed_at(point: Vector3) -> Vector3:
	return _car.linear_velocity + _car.angular_velocity.cross(point - _car.global_transform * _car.center_of_mass)


# ------------------------------------------------------------------ tyres

## v: speed of the car forwards (m/s).
func roll(delta: float, v: float) -> void:
	var correction := _stability_control(v) if _car.stability and _car.handbrake < 0.3 else 0.0
	var haste := _haste_backwards(v) if _car.stability else 0.0
	var pedal := maxf(_brake_pedal(v), haste * 0.6)
	_help_to_turn(v, pedal)
	var spare := [0.0, 0.0]  # torque the front and rear tyres can still transmit
	for wheel in wheels:
		_meet_road(wheel)
		var remaining := wheel.limit * sqrt(1.0 - 0.9 * wheel.cornering * wheel.cornering) * wheel.radius
		spare[0 if wheel.front else 1] += remaining
		_brake(wheel, delta, pedal, correction, remaining)
	var asked := _car.drivetrain.torque(v)
	var torque := asked
	if _car.stability and asked != 0.0:
		torque = _traction_control(asked, spare, correction) * (1.0 - haste)
		_car.drivetrain.power *= torque / asked
	if _car.handbrake > 0.3:
		torque = 0.0 if _car.drivetrain.gear == Drivetrain.REVERSE else minf(torque, 0.0)
	var clutched := _car.handbrake < 0.3 and absf(v) > 3.0
	var flywheel := _car.drivetrain.inertia_at_wheels() if clutched else 0.0
	var substeps := SUBSTEPS / 2 if _car.rival else SUBSTEPS
	for substep in substeps:
		_spin(delta / substeps, torque, flywheel)
	_push(delta, substeps)


## What the car is given on top of the grip of its tyres, at this speed and with the brake pedal pressed that much.
func _help_to_turn(v: float, pedal: float) -> void:
	var angle := absf(_car.steering)
	var braking := pedal * clampf(1.0 - angle / STRAIGHT, 0.0, 1.0)
	var slowly := 1.0 - smoothstep(TIGHT_PACE.x, TIGHT_PACE.y, v if v > 0.0 else v * -BACKWARDS)
	_hold = maxf(lerpf(1.0, BRAKING_HOLD, braking), lerpf(1.0, _tight_hold, slowly * smoothstep(STRAIGHT, PIVOT_ANGLE.x, angle)))
	_pivot = signf(_car.steering) * slowly * smoothstep(PIVOT_ANGLE.x, PIVOT_ANGLE.y, angle)


## How hard the car brakes.
func _brake_pedal(v: float) -> float:
	if _car.gas < HANDS_OFF and _car.brake < HANDS_OFF and absf(v) < 0.7:
		return 0.6  # at a standstill, hands off: the car does not roll down the slope
	return _car.drivetrain.brake_pedal()


## How much too fast the car reverses for the angle of its wheels (0 to 1): it would spin round. The aids then slow it
## down.
func _haste_backwards(v: float) -> float:
	if v > -2.0:
		return 0.0
	return clampf(v * v * tan(absf(_car.steering)) / (wheelbase * grip() * GRAVITY * 0.85) - 1.0, 0.0, 1.0)


## How the wheel moves over the road, and how much its tyre can hold there.
func _meet_road(wheel: Wheel) -> void:
	wheel.push_along = 0.0
	wheel.push_across = 0.0
	wheel.lateral = 0.0
	if not wheel.contact:
		wheel.leave_ground()
		return
	var spec := _car.spec
	var ahead := _car.global_basis.z.rotated(_car.global_basis.y, _car.wheel_angle() if wheel.front else 0.0)
	wheel.forwards = (ahead - wheel.normal * ahead.dot(wheel.normal)).normalized()
	wheel.sideways = wheel.normal.cross(wheel.forwards)
	var speed := _speed_at(wheel.point)
	wheel.speed_along = speed.dot(wheel.forwards)
	wheel.speed_across = speed.dot(wheel.sideways)
	var overload := clampf(1.0 - 0.06 * (wheel.burden / (3200.0 * _scale) - 1.0), 0.82, 1.08)  # a loaded tyre grips a little less
	var ground := lerpf(1.0, spec.terrain, wheel.looseness) * lerpf(1.0, Season.GRIP, wheel.snow.x) * _on_water(wheel.water)
	wheel.limit = wheel.burden * spec.grip * _car.extra_grip * ground * _hold * overload
	wheel.cornering = clampf(absf(wheel.bend_across) / TYRE_FLEX.y / _side_peak(wheel), 0.0, 1.0)


## Share of the grip that so much water leaves at the present speed.
func _on_water(amount: float) -> float:
	return _car.weather.on_water(amount, _car.linear_velocity.length()) if amount > 0.0 else 1.0


static func _side_peak(wheel: Wheel) -> float:
	return FRONT_PEAK if wheel.front else REAR_PEAK


## Brakes: 64% at the front; anti-lock releases the wheel that slips too much. remaining: torque the tyre can still
## transmit.
func _brake(wheel: Wheel, delta: float, pedal: float, correction: float, remaining: float) -> void:
	var slip := (wheel.omega * wheel.radius - wheel.speed_along) * signf(wheel.speed_along) / maxf(absf(wheel.speed_along), 1.0)
	if wheel.is_rolling() and pedal > 0.02 and slip < -LONG_PEAK * 1.25:
		wheel.antilock = maxf(0.0, wheel.antilock - delta * 16.0)
	else:
		wheel.antilock = minf(1.0, wheel.antilock + delta * 7.0)
	var torque := pow(pedal, PEDAL) * BRAKES * _scale * wheel.radius / REFERENCE_RADIUS * (0.32 if wheel.front else 0.18)
	if wheel.is_rolling():
		torque = minf(torque, remaining * 1.1) * wheel.antilock
	if wheel.front and correction * wheel.side < 0.0:  # stability control brakes the outer front wheel
		torque = maxf(torque, minf(absf(correction), remaining * 1.05))
	if not wheel.front and _pivot * wheel.side > 0.0 and wheel.is_rolling():
		torque = maxf(torque, absf(_pivot) * PIVOT * remaining)
	if not wheel.front and _car.handbrake > 0.1:
		torque = maxf(torque, _car.handbrake * 2600.0 * _scale)
	var rolling_resistance := wheel.burden * wheel.radius * (lerpf(0.012, 0.075, wheel.looseness) + 0.06 * wheel.snow.y)
	wheel.brake_torque = torque + rolling_resistance


## Leaves the engine no more torque than the tyres can transmit, forwards or backwards, whether it pulls or holds back;
## less still while stability control is at work.
func _traction_control(torque: float, spare: Array, correction: float) -> float:
	var most: float = spare[1] * 0.95 / (1.0 - _traction)
	if _traction > 0.0:
		most = minf(most, spare[0] * 0.95 / _traction)
	return clampf(torque, -most, most) * (1.0 - clampf(absf(correction) / (1500.0 * _scale), 0.0, 0.8))


## A small step: the tyres deform, push the road, and the wheels turn faster or slower. flywheel: inertia of the engine
## seen from the wheels.
func _spin(h: float, torque: float, flywheel: float) -> void:
	# limited-slip differentials: one per driven axle, and the centre one on four-wheel drive
	var locked := (90.0 * _scale + 0.3 * absf(torque) * (1.0 - _traction)) * (1.0 - absf(_pivot) * FREED)
	var rear := clampf((wheels[2].omega - wheels[3].omega) * 160.0, -1.0, 1.0) * locked
	var front := 0.0
	var centre := 0.0
	if _traction > 0.0 and _car.handbrake < 0.3:
		front = clampf((wheels[0].omega - wheels[1].omega) * 2.0, -1.0, 1.0) * 0.2 * absf(torque) * _traction
		var ahead := (wheels[0].omega + wheels[1].omega) * wheels[0].radius
		var behind := (wheels[2].omega + wheels[3].omega) * wheels[2].radius
		centre = clampf((ahead - behind) * 0.4, -1.0, 1.0) * 0.12 * absf(torque)
	for wheel in wheels:
		var push := 0.0
		if wheel.contact:  # without the damping, a wheel that the brakes let go would spin back and forth; the engine holds those that it drives
			push = _deform(wheel, h) + _damping(wheel) * (1.0 - wheel.drive_share) * (wheel.omega * wheel.radius - wheel.speed_along)
		var received := torque * 0.5 * wheel.drive_share + (-centre - front * wheel.side if wheel.front else centre - rear * wheel.side)
		var inertia := 1.3 * _scale * pow(wheel.radius / REFERENCE_RADIUS, 2.0) + flywheel * wheel.drive_share
		wheel.omega = move_toward(wheel.omega + (received - push * wheel.radius) * h / inertia, 0.0, wheel.brake_torque * h / inertia)


## Almost stopped, the rubber damps its own oscillations (N per m/s).
func _damping(wheel: Wheel) -> float:
	return 5000.0 * _scale * (1.0 - smoothstep(0.5, 3.0, absf(wheel.speed_along) + absf(wheel.speed_across)))


## Deforms the tyre and adds up what it does to the road; returns the lengthwise force (N).
func _deform(wheel: Wheel, h: float) -> float:
	var pace := absf(wheel.speed_along)
	wheel.bend_along = (wheel.bend_along + (wheel.omega * wheel.radius - wheel.speed_along) * h) / (1.0 + pace * h / TYRE_FLEX.x)
	wheel.bend_across = (wheel.bend_across - wheel.speed_across * h) / (1.0 + pace * h / TYRE_FLEX.y)
	var x := wheel.bend_along / TYRE_FLEX.x / LONG_PEAK
	var y := wheel.bend_across / TYRE_FLEX.y / _side_peak(wheel)
	var slip := sqrt(x * x + y * y)
	if slip > 8.0:
		wheel.bend_along *= 8.0 / slip
		wheel.bend_across *= 8.0 / slip
	if slip <= 0.0001:
		return 0.0
	var stiffness := wheel.limit * sin(CURVE.x * atan(CURVE.y * slip)) / slip
	wheel.push_along += stiffness * x
	wheel.push_across += stiffness * y
	return stiffness * x


## The road pushes the car back.
func _push(delta: float, substeps: int) -> void:
	var worst := 0.0
	for wheel in wheels:
		if not wheel.contact:
			continue
		var damping := _damping(wheel)
		var along := wheel.push_along / substeps + (wheel.omega * wheel.radius - wheel.speed_along) * damping
		var across := wheel.push_across / substeps - wheel.speed_across * damping
		var force := Vector2(along, across).limit_length(wheel.limit)
		wheel.lateral = force.y
		_car.apply_force(wheel.forwards * force.x + wheel.sideways * force.y, wheel.point - _car.global_position)
		var slip := Vector2(wheel.bend_along / TYRE_FLEX.x / LONG_PEAK, wheel.bend_across / TYRE_FLEX.y / REAR_PEAK).length()
		worst = maxf(worst, smoothstep(1.3, 3.5, slip) * clampf(_car.linear_velocity.length() / 5.0, 0.0, 1.0))
	slides = lerpf(slides, worst, 1.0 - exp(-10.0 * delta))


## Stability control: compares the rotation of the car with the one the front wheels ask for. Returns the braking
## torque of the outer front wheel; the sign gives the side (positive: the car turns too much to the left, brake on the
## right).
func _stability_control(v: float) -> float:
	if v < 5.0:
		return 0.0
	var yaw := _car.angular_velocity.dot(_car.global_basis.y)
	var fastest := grip() * GRAVITY / v
	var wanted := clampf(v * tan(_car.wheel_angle()) / (wheelbase * (1.0 + v * v * UNDERSTEER)), -fastest, fastest)
	var too_much := yaw - wanted
	var drift := atan2(_car.linear_velocity.dot(_car.global_basis.x), v)  # negative when the nose tucks into a left-hand bend
	var torque := 0.0
	if absf(too_much) > 0.07 and signf(too_much) == signf(yaw):
		torque = signf(yaw) * (absf(too_much) - 0.07) * 7000.0
	if absf(drift) > 0.09 and signf(drift) != signf(yaw):
		torque += -signf(drift) * (absf(drift) - 0.09) * 9000.0
	return clampf(torque, -2000.0, 2000.0) * _scale
