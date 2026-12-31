class_name Microlight
extends Node3D
## Sightseeing by microlight: a trike under its wing, with an engine at the back. The game goes on meanwhile: the
## traffic, the ski lifts, the weather. The car is put out of sight and carried along, so that everything that follows
## the player follows the flight; it is found again where it was left.
##
## How it flies: flight_model.gd; what it looks like: microlight_body.gd; its views: flight_views.gd.

const START_HEIGHT := 45.0  ## above the ground (m)
const CLEAR_AHEAD: Array[float] = [0.0, 60.0, 120.0, 180.0, 240.0]  ## it starts above whatever stands there (m)
const HULL := 1.3  ## radius of the sphere that stands for it, and height of its middle (m)
const FLAT_ENOUGH := 0.75  ## one can land there: height of the normal of the ground
const DISTANT_MARGIN := 5.0  ## above the distant relief, which is only roughly drawn (m)
const LEASH := 8000.0  ## furthest from the road (m)
const CEILING := 4900.0  ## altitude (m)
const NEARBY := 500.0  ## the landscape around the car is still as detailed as when it was left (m)
const HARD_LANDING := 4.0  ## it can be heard (m/s)
const GUSTS := Vector2(0.5, 1.6)  ## up and down, in calm weather and in a storm (m/s)
const WHEEL_SHARE := 2.5  ## a real steering wheel needs no more than this fraction of its travel
const SKY := 6000.0  ## the ground is looked for from this height, and down to this depth (m)

signal bumped(strength: float)  ## against something, or on landing (m/s)

var flying := false
var model := FlightModel.new()
var throttle := 0.0  ## asked for (-1 to 1)
var climb_rate := 0.0  ## (m/s)
var height := 0.0  ## above the ground (m)
var views: FlightViews

var _world: World
var _body: MicrolightBody
var _parked := Transform3D()  ## where the car was left, in world position
var _layers := Vector2i.ZERO  ## collision layers and mask of the car
var _controls := Vector2.ZERO  ## turn and climb, smoothed
var _gusts := FastNoiseLite.new()
var _time := 0.0
var _edge_told := false


func install(world: World) -> void:
	_world = world
	name = "Microlight"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = 1  # after the world, which may be recentred
	visible = false
	_gusts.frequency = 0.35
	views = FlightViews.new(self, world)
	_body = MicrolightBody.new()
	add_child(_body)
	add_child(MicrolightSounds.new(self, world))
	world.recentred.connect(func(movement: Vector3) -> void:
		if flying:
			global_position -= movement
			reset_physics_interpolation())


## This car is out of sight, carried along: nothing else may move it.
func holds(car: Car) -> bool:
	return flying and car == _world.car


func possible() -> bool:
	return not flying and not _world.two_players() and not _world.race.active() and not _world.towing.busy() and not _world.camera.home


# ------------------------------------------------------------------ leaving and coming back

## Above the car, or from the place where the free camera is.
func take_off() -> void:
	if not possible():
		return
	var car := _world.car
	var facing := car.global_basis.z
	var place := car.global_position
	var from_camera := _world.camera.drone.flying
	if from_camera:
		facing = -_world.camera.global_basis.z
		place = _world.camera.global_position + facing * 12.0
		_world.camera.drone.land()
	_parked = Transform3D(car.global_basis, car.global_position + _world.offset)
	_layers = Vector2i(car.collision_layer, car.collision_mask)
	car.hold_still()
	car.freeze = true
	car.visible = false
	car.collision_layer = 0
	car.collision_mask = 0
	flying = true
	model = FlightModel.new()
	model.face(facing)
	_controls = Vector2.ZERO
	throttle = 0.0
	_edge_told = false
	place.y = maxf(place.y, _summit(place, model.ahead()) + (15.0 if from_camera else START_HEIGHT))
	global_transform = Transform3D(model.attitude(), place)
	reset_physics_interpolation()
	visible = true
	_carry_car()
	_world.camera.review()
	views.start()
	_show_controls()


## The car appears again, here: whoever calls this then puts it somewhere.
func end() -> void:
	if not flying:
		return
	flying = false
	visible = false
	var car := _world.car
	car.visible = true
	car.collision_layer = _layers.x
	car.collision_mask = _layers.y
	_world.camera.caption.clear()
	_world.camera.review()
	_world.camera.reposition()


## Back to the car, where it was left; behind the loading screen if that is far away.
func come_back() -> void:
	if not flying:
		return
	if _parked.origin.distance_to(global_position + _world.offset) < NEARBY and _world.scenery.ground_ready(_parked.origin):
		end()
		_world.traffic.clear_way(_parked.origin, 25.0)
		_find_car()
	else:
		_world.menu.skip(_world.placement.set_around.bind(_parked.origin, _find_car))


func _find_car() -> void:
	var car := _world.car
	car.global_transform = Transform3D(_parked.basis, _parked.origin - _world.offset)
	car.hold_still()
	car.freeze = not _world.ground_ready(car.player)
	car.player.way_back.reset()
	car.player.find_axis()
	_world.camera.reposition()


## Where the car is, or was left (world position).
func parked_at() -> Vector3:
	return _parked.origin if flying else _world.world_position()


## The way it faces there. In flight, the hidden car turns with the microlight.
func parked_facing() -> Vector3:
	return _parked.basis.z if flying else _world.car.global_basis.z


# ------------------------------------------------------------------ controls

## What the player presses during the flight. Returns false if it means nothing here.
func obey(event: InputEvent) -> bool:
	if event.is_action_pressed("view"):
		views.change()
	elif event.is_action_pressed("free_camera"):
		come_back()
	else:
		return false
	return true


func _show_controls() -> void:
	var back := Settings.controls.hint("free_camera")
	var view := Settings.controls.hint("view")
	if Settings.devices.gamepad_active:
		_world.camera.caption.announce(tr("Left stick: turn, climb, descend · triggers: faster, slower · right stick: look · %s: view · %s: back to the car") % [view, back])
	else:
		var keys := ["steer_left", "steer_right", "accelerate", "brake"].map(func(action: String) -> String: return Settings.controls.label(action, Controls.KEY_1))
		keys += [Drone.letter(KEY_E), Drone.letter(KEY_Q), view, back]
		_world.camera.caption.announce(tr("%s %s: turn · %s / %s: faster, slower · %s / %s: climb, descend · mouse, button held: look · %s: view · %s: back to the car") % keys)


## Turn to the right, climb, throttle (-1 to 1 each). As in most games, one pulls the stick to climb.
func _asked() -> Vector3:
	var strength := func(action: String) -> float: return Input.get_action_strength(action)
	var turn: float = strength.call("steer_right") - strength.call("steer_left")
	var wheel := Settings.devices.wheel_of(0)
	var faster: float = strength.call("accelerate") - strength.call("brake")
	if wheel:
		turn = clampf(-wheel.share() * WHEEL_SHARE, -1.0, 1.0)
		faster = wheel.gas - wheel.brake
	var climb: float = strength.call("gear_up") - strength.call("gear_down")
	climb += float(Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_Q))
	var stick := _world.camera.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y).y
	climb += signf(stick) * pow(absf(stick), 1.4)
	return Vector3(signf(turn) * pow(absf(turn), 1.3), clampf(climb, -1.0, 1.0), clampf(faster, -1.0, 1.0))


# ------------------------------------------------------------------ flight

func _physics_process(delta: float) -> void:
	if not flying:
		return
	_time += delta
	var asked := _asked()
	throttle = asked.z
	_controls = _controls.lerp(Vector2(asked.x, asked.y), 1.0 - exp(-9.0 * delta))
	var before := global_position
	var ground := _ground_below(before)
	if model.rolling:
		_roll(delta, ground)
	else:
		_fly(delta)
	global_position = _within_reach(global_position)
	climb_rate = lerpf(climb_rate, (global_position.y - before.y) / delta, 1.0 - exp(-3.0 * delta))
	global_basis = model.attitude()
	_body.pose(model, throttle, delta)
	_carry_car()


func _fly(delta: float) -> void:
	model.fly(delta, _controls.x, _controls.y, throttle)
	var weather := _world.weather.now
	var gust := _gusts.get_noise_1d(_time) * lerpf(GUSTS.x, GUSTS.y, maxf(weather.storm, clampf(weather.wind.length() / 15.0, 0.0, 1.0)))
	model.bank += gust * 0.05 * delta
	_advance((model.ahead() * model.speed + Vector3.UP * gust) * delta)
	var ground := _ground_below(global_position)
	height = global_position.y - ground.position.y
	if height > 0.0:
		return
	global_position.y = ground.position.y
	height = 0.0
	if ground.normal.y < FLAT_ENOUGH:
		_hit(ground.normal)
	elif climb_rate < 0.5:
		if climb_rate < -HARD_LANDING:
			bumped.emit(-climb_rate)
		model.touch_down()


func _roll(delta: float, ground: Dictionary) -> void:
	var level := Vector3(sin(model.heading), 0.0, cos(model.heading))
	var uphill := -atan2(ground.normal.dot(level), ground.normal.y)
	model.roll(delta, _controls.x, _controls.y, throttle, uphill)
	var from := global_position
	_advance(level * model.speed * delta)
	ground = _ground_below(global_position)
	height = maxf(global_position.y - ground.position.y, 0.0)
	if height > 0.6 or ground.normal.y < FLAT_ENOUGH * 0.8:
		if height <= 0.6:  # too steep: it goes no further
			global_position = from
			model.speed = 0.0
		else:
			model.rolling = false  # over an edge
			model.speed = maxf(model.speed, FlightModel.SLOWEST)
	elif model.rolling:
		global_position.y = ground.position.y


## Goes forward, unless something stands in the way.
func _advance(move: Vector3) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var hull := SphereShape3D.new()
	hull.radius = HULL
	query.shape = hull
	query.transform.origin = global_position + Vector3.UP * (HULL + 0.35)
	query.collision_mask = Car.GROUND_LAYER | Car.CARS_LAYER
	query.exclude = [_world.car.get_rid()]
	query.motion = move
	var space := get_world_3d().direct_space_state
	var free := space.cast_motion(query)
	global_position += move * free[0]
	if free[1] >= 1.0:
		return
	query.transform.origin += move * free[1]
	query.motion = Vector3.ZERO
	var touched := space.get_rest_info(query)
	var normal: Vector3 = touched.normal if not touched.is_empty() else -move.normalized()
	if model.rolling:
		if normal.y < FLAT_ENOUGH:
			if model.speed > 2.0:
				bumped.emit(model.speed)
			model.speed = 0.0
		else:
			global_position += move * (1.0 - free[0])  # a bump of the ground
	elif normal.y < FLAT_ENOUGH:
		_hit(normal)
	else:
		global_position += (move * (1.0 - free[0])).slide(normal)


func _hit(normal: Vector3) -> void:
	bumped.emit(model.speed * 0.5)
	model.bounce(normal)
	global_position += normal * 0.3


## The ground, or a roof, or a bridge: position and normal. Further than the tiles that have collisions, the distant
## relief.
func _ground_below(place: Vector3) -> Dictionary:
	var ground := _world.camera.cast_ray(place + Vector3.UP * 1.2, place + Vector3.DOWN * SKY)
	if ground.is_empty():
		var relief := _world.scenery.distant_ground(place)
		ground = {position = Vector3(place.x, maxf(relief + DISTANT_MARGIN, place.y - SKY), place.z), normal = Vector3.UP}
	return ground


## Highest place on the way ahead.
func _summit(place: Vector3, ahead: Vector3) -> float:
	var highest := -INF
	for further in CLEAR_AHEAD:
		highest = maxf(highest, _ground_below(place + ahead * further + Vector3.UP * SKY * 0.9).position.y)
	return highest


## The map ends there: it slides along its edge.
func _within_reach(place: Vector3) -> Vector3:
	var road := _world.points[_world.players[0].index] - _world.offset
	var strayed := Vector2(place.x - road.x, place.z - road.z)
	if strayed.length() > LEASH:
		strayed = strayed.limit_length(LEASH)
		if not _edge_told:
			_edge_told = true
			_world.camera.caption.announce(tr("This is the edge of the map."))
	elif strayed.length() < LEASH - 500.0:
		_edge_told = false
	return Vector3(road.x + strayed.x, minf(place.y, CEILING - _world.offset.y), road.z + strayed.y)


## The car goes along, so that the traffic, the weather, the people and the small map follow the flight.
func _carry_car() -> void:
	_world.car.global_transform = Transform3D(Basis(Vector3.UP, model.heading), global_position)


## From the pilot's own eyes, the pilot is not in the picture.
func show_pilot(yes: bool) -> void:
	_body.show_pilot(yes)
