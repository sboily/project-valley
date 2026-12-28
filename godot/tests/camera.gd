extends "res://tests/support/game_test.gd"
## Tries the camera as a player would (mouse, trackpad, keyboard, simulated gamepad) and takes screenshots:
## GAME_TEST=1 Godot --path godot --resolution 1280x720 --script res://tests/camera.gd -- FOLDER

const FAR_POINT := 12900  ## of the route, where the free camera flies to
const TILE := 512.0  ## side of a tile of scenery (m)
const CAR_LAYER := 8  ## render layer of player 1's car, which their front view leaves out

var camera: Camera3D
var menu: Node


func run() -> void:
	folder = picture_folder()
	open_world(85.4)
	camera = world.camera
	menu = world.menu
	await frames(6)
	await wait_for_scenery()
	await frames(60)
	await photo("behind")
	await _circle_the_car()
	await _return_behind()
	await _fly_away_and_back()
	await _go_through_the_views()
	await _use_the_gamepad()
	await _use_the_menu()


# ------------------------------------------------------------------ measures

## Angle of the camera around the car: 0 = right behind.
func _angle() -> float:
	var seen: Vector3 = camera.global_position - world.car.global_position
	var back: Vector3 = -world.car.global_basis.z
	return Vector2(back.x, back.z).angle_to(Vector2(seen.x, seen.z))


func _distance() -> float:
	return camera.global_position.distance_to(world.car.global_position)


## Place of the camera in the axes of the car: x to the left, y up, z forwards.
func _place_on_car() -> Vector3:
	return world.car.global_transform.affine_inverse() * camera.global_position


func _world_place() -> Vector3:
	return camera.global_position + world.offset


## 1 when the camera looks where the car is heading.
func _looks_ahead() -> float:
	return -camera.global_basis.z.dot(world.car.global_basis.z)


func _height_above_ground() -> float:
	var here := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(here, here + Vector3.DOWN * 5000.0, 1)
	var ground := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	return here.y - (world.scenery.distant_ground(here) if ground.is_empty() else ground.position.y)


# ------------------------------------------------------------------ around the car

func _circle_the_car() -> void:
	await gestures.hold_mouse(MOUSE_BUTTON_LEFT)
	await gestures.slide_mouse(Vector2(330, 60))
	await frames(30)
	verify("the mouse turns around the car (%.0f°)" % rad_to_deg(_angle()), absf(_angle()) > 1.2)
	await photo("mouse_turn")
	await gestures.release_mouse(MOUSE_BUTTON_LEFT)
	await seconds(3.5)
	verify("at a standstill, the camera stays where it was put (%.0f°)" % rad_to_deg(_angle()), absf(_angle()) > 1.2)
	for i in 9:
		await gestures.hold_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	await frames(60)
	verify("the mouse wheel moves the camera away (%.0f m)" % _distance(), _distance() > 13.0)
	await photo("moved_away")
	await gestures.pinch(3.0)
	await frames(60)
	verify("a pinch brings it closer (%.0f m)" % _distance(), _distance() < 10.0)


func _return_behind() -> void:
	await gestures.hold_key(KEY_UP)
	await seconds(6.0)
	verify("while driving, it returns behind (%.0f°)" % rad_to_deg(_angle()), absf(_angle()) < 0.35)
	await gestures.release_key(KEY_UP)


# ------------------------------------------------------------------ free camera

## The car must be found again where it was left, and set off again as it was.
func _fly_away_and_back() -> void:
	var pace: float = world.car.linear_velocity.length()
	await gestures.tap_key(KEY_F)
	verify("F: free camera, game paused", camera.drone.flying and paused and not menu.is_open)
	var left_at: Vector3 = world.world_position()
	await photo("free_start")
	await _fly_up_and_forward()
	await _descend_to_the_ground()
	await _fly_far()
	await photo("free_far")
	var tile := Vector2i(floori(left_at.x / TILE), floori(-left_at.z / TILE))
	verify("the ground under the car stayed loaded", world.scenery.tiles.has(tile) and not world.scenery._bodies.has(tile))
	verify("the car did not move", world.world_position().distance_to(left_at) < 0.05)
	await gestures.tap_key(KEY_ESCAPE)
	verify("Esc: back to the car, without a menu", not camera.drone.flying and not paused and not menu.is_open)
	await frames(20)
	var speed: float = world.car.linear_velocity.length()
	verify("camera behind the car (%.1f m), which sets off again at %.0f km/h" % [_distance(), speed * 3.6], _distance() < 12.0 and speed > pace * 0.5)
	await frames(6)
	await wait_for_scenery()
	await photo("back")


func _fly_up_and_forward() -> void:
	var start := _world_place()
	await _hold_for(KEY_E, 2.5)
	var climb := _world_place().y - start.y
	verify("E goes up (%.0f m)" % climb, climb > 25.0)
	await gestures.slide_mouse(Vector2(500, 90))
	await seconds(0.8)
	await photo("free_high")
	start = _world_place()
	await _hold_for(KEY_W, 1.5)
	var distance := _world_place().distance_to(start)
	verify("the W key goes forward (%.0f m)" % distance, distance > 12.0)
	await _hold_for(KEY_A, 0.5)


func _hold_for(key: Key, duration: float) -> void:
	await gestures.hold_key(key)
	await seconds(duration)
	await gestures.release_key(key)


func _descend_to_the_ground() -> void:
	await _hold_for(KEY_Q, 6.0)
	var height := _height_above_ground()
	verify("the ground stops the descent (%.1f m above)" % height, height > 0.2 and height < 3.0)
	await photo("free_ground")


## A long flight towards the pass, faster than the car.
func _fly_far() -> void:
	var start := _world_place()
	camera.drone.cruise = 90.0
	await _hold_for(KEY_E, 4.0)
	var goal: Vector3 = world.points[FAR_POINT]
	var way := goal - _world_place()
	var heading := Vector2(atan2(-way.x, -way.z), -0.05)
	await gestures.hold_key(KEY_SHIFT)
	await gestures.hold_key(KEY_UP)
	var lowest := INF
	for i in 1500:
		await process_frame
		camera.drone._heading = heading
		way = goal - _world_place()
		if Vector2(way.x, way.z).length() < 500.0:
			break
		if i % 10 == 0:
			lowest = minf(lowest, _height_above_ground())
	await gestures.release_key(KEY_UP)
	await gestures.release_key(KEY_SHIFT)
	var distance := _world_place().distance_to(start)
	verify("flight of %.1f km without going below the terrain (%.0f m at the lowest)" % [distance / 1000.0, lowest], distance > 2500.0 and lowest > 0.0)
	await loads_within(PATIENCE, world.scenery.at_rest)


# ------------------------------------------------------------------ the four views

func _go_through_the_views() -> void:
	world.car.hold_still()
	camera._wanted_zoom = 1.0
	await seconds(1.5)
	await _see_from_higher()
	await _see_from_the_front()
	await _see_from_inside()
	await gestures.tap_key(KEY_C)
	await seconds(0.5)
	verify("C: back to the rear view", camera.view == camera.View.EXTERIOR and _place_on_car().z < -4.0)


func _see_from_higher() -> void:
	var rear := _place_on_car()
	await gestures.tap_key(KEY_C)
	await seconds(1.5)
	var high := _place_on_car()
	verify("C: higher view (%.1f m instead of %.1f) and further back (%.1f m instead of %.1f)" % [high.y, rear.y, -high.z, -rear.z],
		camera.view == camera.View.HIGH and high.y > rear.y + 0.7 and high.z < rear.z - 1.0)
	await photo("high_view")


func _see_from_the_front() -> void:
	await gestures.tap_key(KEY_C)
	await frames(5)
	var front := _place_on_car()
	var car_hidden: bool = camera.cull_mask & CAR_LAYER == 0 and world.car.visible
	verify("C: front view, %.1f m ahead of the centre, %.1f m above the ground, car hidden, shadow kept" % [front.z, front.y],
		camera.view == camera.View.FRONT and front.z > 1.5 and _looks_ahead() > 0.99 and car_hidden)
	await photo("front_view")
	await gestures.hold_mouse(MOUSE_BUTTON_RIGHT)
	await gestures.slide_mouse(Vector2(-300, 0))
	await frames(5)
	verify("the mouse also turns the front view", _looks_ahead() < 0.5)
	await gestures.release_mouse(MOUSE_BUTTON_RIGHT)


func _see_from_inside() -> void:
	await gestures.tap_key(KEY_C)
	await frames(5)
	verify("C: inside view, car visible", camera.view == camera.View.INTERIOR and camera.cull_mask & CAR_LAYER != 0 and _place_on_car().length() < 2.0)
	await gestures.hold_mouse(MOUSE_BUTTON_RIGHT)
	await gestures.slide_mouse(Vector2(-260, 0))
	await frames(10)
	await photo("inside_look")
	await gestures.release_mouse(MOUSE_BUTTON_RIGHT)


# ------------------------------------------------------------------ gamepad and menu

func _use_the_gamepad() -> void:
	await gestures.tap_button(JOY_BUTTON_Y)
	await gestures.tap_button(JOY_BUTTON_Y)
	verify("Y goes through the same views", camera.view == camera.View.FRONT)
	await gestures.tap_button(JOY_BUTTON_RIGHT_STICK)
	verify("right stick click: free camera", camera.drone.flying)
	var start := _world_place()
	camera.drone.cruise = 25.0
	await gestures.move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await gestures.move_axis(JOY_AXIS_LEFT_Y, -1.0)
	await gestures.move_axis(JOY_AXIS_RIGHT_X, 0.6)
	await seconds(2.0)
	for axis: JoyAxis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X]:
		await gestures.move_axis(axis, 0.0)
	var distance := _world_place().distance_to(start)
	verify("sticks and triggers: the camera flies (%.0f m)" % distance, distance > 15.0)
	await photo("free_gamepad")
	await gestures.tap_button(JOY_BUTTON_START)
	verify("Start goes back to the car, front view restored", not camera.drone.flying and not menu.is_open and camera.view == camera.View.FRONT)
	await gestures.tap_button(JOY_BUTTON_START)
	verify("then opens the menu", menu.is_open and paused)
	await photo("pause")


func _use_the_menu() -> void:
	button_saying("Enjoy the view (free camera)").pressed.emit()
	await frames(3)
	verify("the menu starts the free camera too", camera.drone.flying and paused and not menu.is_open)
	await gestures.tap_key(KEY_F)
	verify("F: back", not camera.drone.flying and not paused)
