class_name Car
extends RigidBody3D
## A player's car, or a race opponent's. The model is described in garage.gd. The car itself only holds its parts
## together: what the driver asks (car_controls.gd), engine and gearbox (drivetrain.gd), suspension, tyres and brakes
## (running_gear.gd), the part you see (car_body.gd), the lights.
##
## Assisted driving: an autopilot (driver.gd) keeps the car on the road and brakes before the bends. The player
## accelerates, and the steering controls move the car across the width of the road.

signal wiped(haste: float)  ## the wipers set off, up or down; haste: 0 for the slowest, 1 for the fastest
signal struck(blow: Blow)  ## the car has just hit something, or been hit
signal stopped_car  ## brought to a stop at once: jump on the map, change of car

const GROUND_LAYER := 1  ## collision layers: the ground and scenery on one side, the cars on the other
const CARS_LAYER := 2
const PLAYER_LAYERS: Array[int] = [8, 16]  ## render layer of each player's car, which their front view leaves out
const INSIDE_LAYERS: Array[int] = [1 << 16, 1 << 17]  ## each player's detailed cockpit: only their own view shows it, not their mirrors nor the other player
const CARS_VISUAL_LAYER := 4  ## render layer of the cars: contact shadows do not fall on it
const REFERENCE_MASS := 1300.0  ## of the first car, on which the others are scaled (kg)
const SQUASH := 0.008  ## the tyre flattens slightly on the road (m)
const LEANING := 0.12  ## of a front wheel that has been badly knocked (rad)
const STEERING_RATIO := 3.2  ## turns of the steering wheel for one of the front wheels

@export var keyboard := true  ## false: throttle, brake and steering come from a script

var seat := 0  ## 0: player 1; 1: player 2
var player: Player
var rival := false  ## race opponent: no player, no controls
var model := -1  ## index in the garage, imposed on an opponent
var paint: Paint  ## that of an opponent; of a player: the one that they chose
var driver: Driver  ## who holds the wheel when keyboard is false
var assisted: Driver  ## assisted driving
var extra_grip := 1.0  ## help given to an opponent who must keep up with a player: its tyres, its engine, see pace_setter.gd
var extra_power := 1.0
var retained := false  ## on the starting grid: brakes held, the engine may rev
var warm_up := 0.0  ## opponent on the grid: how far along it is in blipping the throttle
var gas := 0.0
var brake := 0.0
var steer_input := 0.0  ## -1 to the right, +1 to the left
var handbrake := 0.0
var steering := 0.0  ## current angle of the front wheels (rad)
var stability := true  ## stability control
var spec := {}  ## the chosen car, see garage.gd
var half_size := Vector2(0.98, 2.3)  ## half width and half length (m)
var middle := 0.0  ## centre of the body, towards the front (m)
var season: Season  ## for the snow under the wheels
var weather: Weather  ## for the water
var drivetrain: Drivetrain
var running_gear: RunningGear
var headlights: Headlights
var signals: TurnSignals  ## players only
var damage := Damage.new()  ## what collisions have done to this model; an opponent never suffers
var _controls := CarControls.new(self)
var _feedback := ForceFeedback.new(self)
var _body: CarBody
var _cockpit: Cockpit  ## the detailed interior, for players only
var _darkness := 0.0
var _damages: Dictionary[String, Damage] = {}  ## of each model that the player has driven
var _sensor := CrashSensor.new(self)
var _smoke: EngineSmoke  ## players only, like the next one
var _cracks: CrackedGlass

@onready var _ceiling_light: float = $CeilingLight.light_energy


func _ready() -> void:
	contact_monitor = not rival  # scraping metal can be heard, see car_sounds.gd
	max_contacts_reported = 0 if rival else 4
	if rival:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		$Screen.queue_free()
	change_to(model if rival else Garage.index_of(Settings.of_player("car", seat)))


# ------------------------------------------------------------------ assembly

## Replaces the car with another one from the garage, on the spot and at a standstill. other_tint: both players picked
## the same one.
func change_to(n: int, other_tint := false) -> void:
	var before := paint
	if not rival:
		paint = Paint.chosen_by(seat, Garage.MODELS[n], other_tint)
	if spec == Garage.MODELS[n]:
		if not paint.same_as(before):
			_body.repaint(paint)
			_build_cockpit()
		_show_plates()
		return
	spec = Garage.MODELS[n]
	mass = spec.mass
	inertia = spec.inertia
	center_of_mass = spec.center
	half_size = spec.half_size
	middle = spec.middle
	_take_out_damage()
	_build_collisions()
	$Head.position = spec.head
	$CeilingLight.position = spec.head + Vector3(0, 0.035, 0.12)
	_build_body()
	_build_lights()
	var engine_off := drivetrain != null and not drivetrain.running
	drivetrain = Drivetrain.new(self)
	drivetrain.running = not engine_off
	running_gear = RunningGear.new(self, _body)
	_show_damage()
	hold_still()


func _build_collisions() -> void:
	for shape in find_children("*", "CollisionShape3D", false, false):
		shape.free()
	for box: Array in spec.impacts:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = box[0]
		shape.position = box[1]
		add_child(shape)


func _build_body() -> void:
	if _body:
		_body.free()
	_body = CarBody.create(spec)
	add_child(_body)
	_body.assemble(spec, null if rival else $Screen.get_texture(), CARS_VISUAL_LAYER if rival else PLAYER_LAYERS[seat], paint)
	_show_plates()
	_build_cockpit()
	if not rival:
		_body.let_bend()
		_body.add_flap()
		_prepare_traces()


## Where fuel goes in; players only.
func fuel_flap() -> FuelFlap:
	return _body.flap


## What a collision adds to the car: cracks on its windscreen, smoke from its engine.
func _prepare_traces() -> void:
	if _smoke:
		_smoke.free()
	_cracks = CrackedGlass.new(spec.key, PLAYER_LAYERS[seat] | INSIDE_LAYERS[seat])
	_body.add_child(_cracks)
	var lamp: Vector3 = spec.headlights
	_smoke = EngineSmoke.new(spec.get("engine", Vector3(0.0, lamp.y + 0.25, lamp.z - 0.55)))
	_smoke.follow(damage)
	add_child(_smoke)


func _build_cockpit() -> void:
	if _cockpit:
		_cockpit.free()
		_cockpit = null
	if not rival and Cockpit.exists(spec.key):
		_cockpit = Cockpit.new()
		add_child(_cockpit)
		_cockpit.assemble(self, INSIDE_LAYERS[seat], paint)


## Each model of a player keeps what it has suffered.
func _take_out_damage() -> void:
	if rival:
		return
	if not _damages.has(spec.key):
		_damages[spec.key] = Damage.new()
		_damages[spec.key].changed.connect(_show_damage)
	damage = _damages[spec.key]


func _show_damage() -> void:
	if rival:
		return
	_body.show_damage(damage)
	headlights.break_lamps(damage.broken_lamps)
	_cracks.show_blows(damage.blows)
	_smoke.follow(damage)


func _show_plates() -> void:
	if rival:
		var numbers := RandomNumberGenerator.new()
		numbers.randomize()
		_body.show_plates(NumberPlate.random(numbers), NumberPlate.random_department(numbers))
	else:
		_body.show_plates(Settings.of_player("plate", seat), Settings.of_player("department", seat))


## The new car keeps its headlights as they were.
func _build_lights() -> void:
	var before := headlights
	headlights = Headlights.new(spec.headlights, rival)
	add_child(headlights)
	if before:
		headlights.wanted = before.wanted
		headlights.full_beam = before.full_beam
		headlights.lit = before.lit
		before.free()
	if not rival:
		if signals:
			signals.free()
		signals = TurnSignals.new(spec.turn_signals, PLAYER_LAYERS[seat] | INSIDE_LAYERS[0] | INSIDE_LAYERS[1])
		add_child(signals)


# ------------------------------------------------------------------ physics

func _physics_process(delta: float) -> void:
	var v := linear_velocity.dot(global_basis.z)
	if not rival:
		_feel_blows(delta)
	drivetrain.manual = keyboard and assisted == null and int(Settings.of_player("gearbox", seat)) == 1
	drivetrain.declutched = 0.0
	if keyboard:
		_controls.read(delta, v)
	else:
		if driver and not freeze:
			driver.drive(delta)
		_controls.steer_gently(delta, v)
	if retained:
		_wait_on_grid(delta)
	drivetrain.update(delta, v, running_gear.driven_speed())
	if not freeze:
		running_gear.suspend(delta)
		running_gear.roll(delta, v)
		_push_air()
		if keyboard:
			_feedback.shake_pad(delta, v)
			var device := _held_wheel()
			if device:
				_feedback.turn_wheel(delta, v, device)
	_animate(delta)


## Whoever is assisted is forgiven everything.
func _feel_blows(delta: float) -> void:
	var blow := _sensor.feel(delta)
	if blow:
		struck.emit(blow)
		if assisted == null:
			damage.take(blow, spec)
	damage.run(delta)


## Angle of the front wheels, those of a damaged car included (rad).
func wheel_angle() -> float:
	return steering + damage.pull


## Brakes held; the opponents blip the throttle.
func _wait_on_grid(delta: float) -> void:
	brake = 1.0
	handbrake = 1.0
	if keyboard:
		drivetrain.may_reverse = false  # the brake that holds it does not ask to go backwards
	if rival:
		warm_up += delta * 5.0
		gas = maxf(sin(warm_up) * sin(warm_up * 0.37), 0.0)


## The real steering wheel, when the player drives with it and nothing assists them.
func _held_wheel() -> SteeringWheel:
	return Settings.devices.wheel_of(seat) if keyboard and assisted == null and not rival else null


## Drag and downforce; in the air, the car lands flat instead of spinning.
func _push_air() -> void:
	var up := global_basis.y
	var pace := linear_velocity.length()
	var contacts := running_gear.wheels.filter(func(wheel: Wheel) -> bool: return wheel.contact).size()
	apply_central_force(-linear_velocity * pace * spec.air)
	if contacts > 0:
		apply_central_force(-up * minf(spec.downforce * pace * pace, 5000.0 * (mass / REFERENCE_MASS)))
	if contacts < 3:
		var w := global_basis.inverse() * angular_velocity
		apply_torque(up.cross(Vector3.UP) * 2.2 * inertia.x - global_basis * (w * Vector3(0.68, 0.14, 2.1) * inertia))


## Moved along the road without physics, at this speed (m/s): its wheels turn all the same.
func roll_along(delta: float, v: float, braking: bool) -> void:
	for i in 4:
		var wheel := running_gear.wheels[i]
		wheel.turned = fposmod(wheel.turned + v / wheel.radius * delta, TAU)
		_body.wheels[i].rotation.x = wheel.turned
	_body.light_up(braking, headlights.lit)


func _animate(delta: float) -> void:
	for i in 4:
		var wheel := running_gear.wheels[i]
		var pivot := _body.pivots[i]
		var y: float = wheel.rest.y - running_gear.droop + wheel.compression
		pivot.position.y = lerpf(pivot.position.y, minf(y, wheel.rest.y + running_gear.bump_stop + 0.02) - SQUASH, 1.0 - exp(-90.0 * delta))
		pivot.rotation = Vector3(0.0, wheel_angle(), 0.0) if wheel.front else Vector3.ZERO
		if wheel.front and damage.pull * wheel.side > 0.0:
			pivot.rotation.z = -wheel.side * LEANING * absf(damage.pull) / Damage.MOST_PULL
		wheel.turned = fposmod(wheel.turned + wheel.omega * delta, TAU)
		_body.wheels[i].rotation.x = wheel.turned
	var device := _held_wheel()
	var turning := Basis(Vector3.UP, deg_to_rad(device.angle) if device else steering * STEERING_RATIO)
	_body.steering_column.basis = _body.column_rest * turning
	if _cockpit and _cockpit.visible:
		_cockpit.steering_wheel.basis = _cockpit.wheel_rest * turning
	if signals and signals.update(delta, angular_velocity.dot(global_basis.y), headlights.lit):
		_body.blink(signals.flashes)
	_body.light_up(drivetrain.brake_pedal() > 0.05 or handbrake > 0.5, headlights.lit)
	_body.reversing_lights.update(drivetrain.gear == Drivetrain.REVERSE, headlights.lit)


# ------------------------------------------------------------------ what the game asks

## Brings the car back to a standstill, gearbox and steering at rest.
func hold_still() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	steer_input = 0.0
	gas = 0.0
	drivetrain.stop()
	running_gear.stop()
	if signals:
		signals.lever = 0
	reset_physics_interpolation()
	stopped_car.emit()


## Rolling start, just after being set down: the speed (m/s), and the wheels and gear that go with it.
func launch_at(v: float) -> void:
	linear_velocity = global_basis.z * v
	for wheel in running_gear.wheels:
		wheel.omega = v / wheel.radius
	drivetrain.match_speed(v)


## Share of the wheels on hard ground, and on earth or gravel (0 to 1), for the rolling sounds.
func ground_contact() -> Vector2:
	var share := Vector2.ZERO
	for wheel in running_gear.wheels:
		if wheel.contact:
			share += Vector2(1.0 - wheel.looseness, wheel.looseness) * 0.25
	return share


## At least one wheel is on a road or a car park.
func on_hard_ground() -> bool:
	return running_gear.wheels.any(func(wheel: Wheel) -> bool: return wheel.contact and not wheel.on_terrain)


## Called by the camera: soft light in the cockpit, only when you are inside.
func show_cockpit(is_inside: bool) -> void:
	if _cockpit:
		_cockpit.set_active(is_inside)
		_body.see_from_inside(is_inside, seat)
	# the small screen of the original model is now only seen from outside, on the Car Concept
	var useful: bool = spec.key == "concept" and (not is_inside or Settings.devices.two_players or _cockpit == null)
	$Screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if useful else SubViewport.UPDATE_DISABLED
	$Screen/Dial.set_process(useful)
	$CeilingLight.visible = is_inside
	$CeilingLight.layers = Camera.VIEW_LAYERS[seat] if Settings.devices.two_players else 1


## Several times per second. dark: in a tunnel or at night, the dipped headlights come on by themselves; darkness: 0 in
## full daylight, 1 at night.
## dark: enough for headlights; darkness: outside, then around the car, tunnels included (0 to 1).
func adapt_to_light(dark: bool, darkness: float, around: float) -> void:
	headlights.review(dark, around)
	if absf(darkness - _darkness) > 0.01:
		_darkness = darkness
		$CeilingLight.light_energy = _ceiling_light * lerpf(1.0, 0.22, darkness)
