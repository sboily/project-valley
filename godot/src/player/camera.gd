class_name Camera
extends Camera3D
## Four views while driving: at the front of the car (which is not visible), in the driver's seat, behind, and behind
## from higher and further away.
## In the microlight, the views are those of flight_views.gd.
## The mouse (button held), two fingers on the trackpad or the right stick turn around the car; the wheel or a pinch
## moves away. The camera returns by itself behind a moving car.
## In the home menu, the camera turns slowly around the car. The free camera is in drone.gd, the presentation of a race
## in grid_tour.gd.
## In split screen each player has their own; split_screen.gd copies it into their half. There is no free camera then.

enum View { EXTERIOR, INTERIOR, FRONT, HIGH }

## Order of the views, from front to back, and their names. The key goes from one to the next.
const VIEWS: Array[Array] = [[View.FRONT, "Front"], [View.INTERIOR, "Inside"], [View.EXTERIOR, "Rear"], [View.HIGH, "Rear, higher"]]

const NOWHERE := Vector3(INF, INF, INF)
const RETURN_DELAY := 2.5  ## delay before the camera returns behind a moving car (s)
const SPIN := 0.0052  ## rotation per mouse pixel (rad)
const JUMP := 90.0  ## further than this from where it should be, the camera does not travel there (m)
## With two players: what only this player's view shows (their sun, their cabin light). The tunnel shaders rely on it too.
const VIEW_LAYERS: Array[int] = [1 << 18, 1 << 19]

@export var view := View.EXTERIOR

var seat := 0  ## 0: player 1; 1: player 2
var player: Player
var caption := Caption.new()  ## the name of the view, the drone controls
var drone: Drone
var home := false
var _place := NOWHERE  ## behind the car, before avoiding walls
var _look := 0.0
var _height := 0.0  ## 0: rear view, 1: high view; moves smoothly from one to the other
var _free_look := Vector2.ZERO  ## looking around with the right stick: yaw and pitch (rad)
var _orbit := Vector2.ZERO  ## rotation with the mouse: yaw and height (rad)
var _rest := 0.0  ## time since the last gesture (s)
var _held := false  ## mouse button held
var _zoom := 1.0
var _wanted_zoom := 1.0
var _applied := -1  ## view that the shadows and visible layers are set for
var _angle := 0.6  ## around the car, in the home menu

var _car: Car:
	get: return player.car

@onready var _world: World = get_parent()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	drone = Drone.new(_world)
	add_child(drone)
	add_child(caption)
	_world.recentred.connect(func(shift: Vector3) -> void:
		_place -= shift
		if drone.flying:
			global_position -= shift)
	Settings.change.connect(_retake_view)
	_retake_view()


func change_view() -> void:
	var i := 0
	while VIEWS[i][0] != view:
		i += 1
	var next_view: Array = VIEWS[(i + 1) % VIEWS.size()]
	view = next_view[0]
	_orbit = Vector2.ZERO
	_wanted_zoom = 1.0  # each view gets its original distance back
	Settings.note(Settings.key_of("view", seat), view)
	caption.announce(tr("View: ") + tr(next_view[1]).to_lower())


## The view picked in the menu, or that of the last game.
func _retake_view() -> void:
	var desired: int = Settings.of_player("view", seat)
	if view != desired:
		view = desired as View
		_orbit = Vector2.ZERO


## True when the camera is fixed to the car.
static func _is_onboard(v: View) -> bool:
	return v == View.INTERIOR or v == View.FRONT


## After a jump: the camera starts again right behind the car.
func reposition() -> void:
	_place = NOWHERE
	_free_look = Vector2.ZERO
	_orbit = Vector2.ZERO


## The car or the display has changed: shadows and visible layers are set again.
func review() -> void:
	_applied = -1


## Shadows: very fine around the steering wheel inside, spread further outside. At the front, your own car is not
## visible; its shadow stays.
func _apply(v: View) -> void:
	_applied = v
	var is_inside := v == View.INTERIOR
	var sun := player.sun
	var reach := sun.directional_shadow_max_distance
	sun.directional_shadow_split_1 = (1.8 if is_inside else 19.0) / reach
	sun.directional_shadow_split_2 = (30.0 if is_inside else 57.0) / reach
	sun.directional_shadow_split_3 = 0.38
	_car.show_cockpit(is_inside)
	var hidden := Car.INSIDE_LAYERS[1 - seat]
	if v == View.FRONT:
		hidden |= Car.PLAYER_LAYERS[seat]
	if _world.two_players():
		hidden |= VIEW_LAYERS[1 - seat]
	cull_mask = 0xFFFFF & ~hidden


## The drone leaves from here: from behind the car if the camera was inside.
func take_off() -> void:
	_held = false
	if _is_onboard(view) and not player.aloft():
		var car := _car.get_global_transform_interpolated()
		look_at_from_position(clear_way(car.origin + Vector3.UP * 1.3, car.origin - car.basis.z * 7.0 + Vector3.UP * 2.6), car.origin + Vector3.UP)
	_apply(View.EXTERIOR)
	fov = 65.0
	near = 0.1


# ------------------------------------------------------- mouse, trackpad, sticks

func _unhandled_input(event: InputEvent) -> void:
	if drone.flying or home or get_tree().paused or _world.towing.busy() or Settings.devices.to_ignore(event) or not Settings.devices.with_mouse(seat):
		return
	if event.is_action_pressed("free_camera") and not event.is_echo() and not _world.two_players() and not player.aloft():
		get_viewport().set_input_as_handled()
		drone.launch()
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_held = event.pressed
			Settings.pointer.grab(_held)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_move_away(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14)
	elif event is InputEventMouseMotion and _held:
		_rotate_view(event.screen_relative * SPIN)
	elif event is InputEventPanGesture:
		_rotate_view(event.delta * 0.05)
	elif event is InputEventMagnifyGesture:
		_move_away(1.0 / event.factor)


func _rotate_view(turn: Vector2) -> void:
	_rest = 0.0
	if player.aloft():
		_orbit = Vector2(wrapf(_orbit.x - turn.x, -PI, PI), clampf(_orbit.y - turn.y, -1.3, 1.0))
	elif _is_onboard(view):
		_orbit = Vector2(clampf(_orbit.x - turn.x, -2.5, 2.5), clampf(_orbit.y - turn.y, -0.7, 0.8))
	else:
		_orbit = Vector2(wrapf(_orbit.x - turn.x, -PI, PI), clampf(_orbit.y + turn.y, -0.25, 1.25))


func _move_away(factor: float) -> void:
	_rest = 0.0
	_wanted_zoom = clampf(_wanted_zoom * factor, 0.55, 7.0)


func _read_stick(delta: float) -> void:
	var wanted := -stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) * Vector2(PI * 0.95, 0.7)
	_free_look = _free_look.lerp(wanted, 1.0 - exp(-7.0 * delta))


## Position of a stick, all gamepads together when playing alone.
func stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var strongest := Vector2.ZERO
	for gamepad in Settings.devices.gamepads(seat):
		var position_2d := Vector2(Input.get_joy_axis(gamepad, x), Input.get_joy_axis(gamepad, y))
		if position_2d.length() > maxf(strongest.length(), 0.18):
			strongest = position_2d
	return strongest


# ---------------------------------------------------------------- pictures

func _process(delta: float) -> void:
	if player == null:
		return
	if drone.flying:
		drone.fly(minf(delta, 0.05))
		return
	if _held and get_tree().paused:
		_held = false
		Settings.pointer.grab(false)
	if player.aloft():
		_fly(delta)
		return
	var is_filmed := (_world.race.film < 1.0 or _world.towing.films(player)) and not home  # always seen from outside
	var shown := View.EXTERIOR if home or is_filmed and _is_onboard(view) else view
	if shown != _applied:
		_apply(shown)
	var car := _car.get_global_transform_interpolated()
	if home:
		if _world.menu.departure:
			_world.menu.departure.story.shoot.call(self, car, _world.menu.departure.elapsed)
		else:
			_circle(car, delta)
		return
	_read_stick(delta)
	_rest = 0.0 if _held else _rest + delta
	if _rest > RETURN_DELAY and _car.linear_velocity.length() > 3.0:
		_orbit *= exp(-2.2 * delta)
	match shown:
		View.INTERIOR:
			_sit_inside(car, delta)
		View.FRONT:
			_sit_on_nose(car)
		_:
			_follow(car, delta, float(shown == View.HIGH))
	if is_filmed:
		var point := car.origin + Vector3.UP * float(_car.spec.look_height)
		if _world.towing.films(player):
			_world.towing.film(self, point)
		else:
			GridTour.film(self, _world.race, player, point)


## From the microlight, or behind it.
func _fly(delta: float) -> void:
	if _applied != View.EXTERIOR:
		_apply(View.EXTERIOR)
	_read_stick(delta)
	_rest = 0.0 if _held else _rest + delta
	if _rest > RETURN_DELAY:
		_orbit *= exp(-2.2 * delta)
	_zoom = lerpf(_zoom, _wanted_zoom, 1.0 - exp(-10.0 * delta))
	_world.microlight.views.film(self, _free_look + _orbit, _zoom, delta)


## Home menu: slowly around the car.
func _circle(car: Transform3D, delta: float) -> void:
	_place = NOWHERE
	_angle += delta * 0.055
	# Keep the car clear of the menu on the left, even in a tall window.
	var aspect := get_viewport().get_visible_rect().size.aspect()
	fov = maxf(41.0, rad_to_deg(2.0 * atan(0.66 / aspect)))
	near = 0.1
	var centre := car.origin + car.basis.z * float(_car.spec.middle)
	var place := centre + car.basis * Vector3(sin(_angle), 0.21, cos(_angle)) * (float(_car.spec.setback) + 0.8)
	look_at_from_position(clear_way(centre + Vector3.UP * 1.2, place), centre + Vector3.UP * (float(_car.spec.look_height) - 0.28))
	rotate_object_local(Vector3.UP, 0.195)


## In the driver's seat; the look anticipates the bend a little.
func _sit_inside(car: Transform3D, delta: float) -> void:
	_place = NOWHERE
	fov = float(Settings.value("field_of_view"))
	near = 0.03
	_look = lerpf(_look, _car.steering * 0.45, 1.0 - exp(-6.0 * delta))
	var yaw := clampf(_look + _free_look.x * 0.72 + _orbit.x, -2.6, 2.6)
	var pitch := clampf(-0.05 + _free_look.y * 0.8 + _orbit.y, -0.9, 0.9)
	global_transform = car * (_car.get_node("Head") as Node3D).transform * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), Vector3.ZERO)


## At the tip of the bonnet, slightly above the headlights.
func _sit_on_nose(car: Transform3D) -> void:
	_place = NOWHERE
	fov = lerpf(68.0, 80.0, _pace())
	near = 0.05
	var spec := _car.spec
	var nose := Vector3(0.0, spec.headlights.y + 0.25, spec.middle + spec.half_size.y - 0.35)
	var yaw := PI + clampf(_free_look.x + _orbit.x, -2.6, 2.6)
	var pitch := clampf(-0.03 + _free_look.y * 0.8 + _orbit.y, -0.6, 0.9)
	global_transform = car * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), nose)


## Behind the car. wanted_height: 0 rear view, 1 high view, which looks slightly ahead of the car.
func _follow(car: Transform3D, delta: float, wanted_height: float) -> void:
	_height = lerpf(_height, wanted_height, 1.0 - exp(-6.0 * delta)) if _place.is_finite() else wanted_height
	fov = lerpf(60.0, 72.0, _pace())
	near = 0.1
	_zoom = lerpf(_zoom, _wanted_zoom, 1.0 - exp(-10.0 * delta))
	var backwards := (-car.basis.z * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, _free_look.x + _orbit.x)
	var tilt := clampf(_orbit.y - _free_look.y * 0.8, -0.8, 1.35)
	var setback: float = _car.spec.setback * _zoom
	var look_height: float = _car.spec.look_height
	var up := (look_height + 0.85 + 1.6 * _height) * minf(_zoom, 1.6) + sin(tilt) * setback
	var goal := car.origin + backwards * setback * (1.0 + 0.3 * _height) * cos(tilt) + Vector3.UP * up
	var liveliness := 26.0 if _held or _rest < 0.3 else 9.0 + 6.0 * _free_look.length()
	# the camera does not lag behind in bends, which made the car seem to skid; it keeps a little momentum
	goal += (_car.linear_velocity * 0.7 + _car.angular_velocity.cross(goal - car.origin) * Vector3(0.9, 0.0, 0.9)) / liveliness
	_place = _place.lerp(goal, 1.0 - exp(-liveliness * delta)) if _place.is_finite() and _place.distance_to(goal) <= JUMP else goal
	_place.y = maxf(_place.y, car.origin.y + 0.5)
	var aim := car.origin + Vector3.UP * look_height - backwards * 2.0 * _height * cos(tilt)
	look_at_from_position(clear_way(car.origin + Vector3.UP * (look_height + 0.25), _place), aim)


## 0 at a standstill, 1 at 160 km/h: the picture widens with speed.
func _pace() -> float:
	return clampf(_car.linear_velocity.length() / 45.0, 0.0, 1.0)


## Brings the camera in front of a wall, a bank or a tunnel lining.
func clear_way(from: Vector3, to: Vector3) -> Vector3:
	var direction := (to - from).normalized()
	var obstacle := cast_ray(from, to + direction * 0.4)
	return to if obstacle.is_empty() else from + direction * maxf(0.8, from.distance_to(obstacle.position) - 0.4)


## First obstacle between two points, other than the player's car; empty if there is none.
func cast_ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Car.GROUND_LAYER | Car.CARS_LAYER, [_car.get_rid()]))
