extends "res://tests/support/game_test.gd"
## The pointer of the mouse: in the menus when the mouse is used, never on the road in full screen, for a moment in a window.

const HIDDEN := Input.MOUSE_MODE_HIDDEN
const VISIBLE := Input.MOUSE_MODE_VISIBLE
const CAPTURED := Input.MOUSE_MODE_CAPTURED
const ENOUGH := 3.0  ## time left to the pointer to disappear (s)

var pointer: Node


func run() -> void:
	pointer = settings.pointer
	verify("hidden until the mouse moves", pointer.mode() == HIDDEN)
	open_world(48.0, true)
	await frames(5)
	await wait_for_scenery()
	await _use_the_menus()
	await _drive_in_full_screen()
	await _drive_in_a_window()


func _use_the_menus() -> void:
	verify("home screen: still hidden", world.menu.is_open and pointer.mode() == HIDDEN)
	await gestures.slide_mouse(Vector2(5, 0))
	verify("a table that shakes does not bring it", pointer.mode() == HIDDEN)
	await gestures.slide_mouse(Vector2(80, 20))
	verify("the mouse brings it", pointer.mode() == VISIBLE)
	await gestures.move_axis(JOY_AXIS_LEFT_X, 0.2)
	verify("a stick that hardly moves leaves it", pointer.mode() == VISIBLE)
	await gestures.move_axis(JOY_AXIS_LEFT_X, 0.0)
	await gestures.tap_button(JOY_BUTTON_DPAD_DOWN)
	verify("the gamepad hides it", pointer.mode() == HIDDEN)
	var button: Button = world.menu.page.find_child("garage", true, false)
	var place := button.get_global_transform_with_canvas() * (button.size / 2.0)
	_point_at(place)
	await frames(2)
	verify("hidden, it lights nothing up", root.gui_get_hovered_control() != button)
	await gestures.slide_mouse(Vector2(80, 20))
	_point_at(place)
	await frames(2)
	verify("back in sight, it does", pointer.mode() == VISIBLE and root.gui_get_hovered_control() == button)
	await gestures.tap_key(KEY_DOWN)
	verify("the keyboard hides it", pointer.mode() == HIDDEN)
	await gestures.click(place)
	await frames(3)
	verify("a click counts all the same (page: %s)" % world.menu.page_name, world.menu.page_name == "settings" and pointer.mode() == VISIBLE)
	var wheel: Node = settings.devices.steering_wheel
	wheel.simulate(0.0)
	wheel.simulate(0.8 * wheel.FULL_TURN)
	await frames(2)
	verify("the steering wheel hides it", pointer.mode() == HIDDEN)
	await gestures.slide_mouse(Vector2(80, 0))
	wheel.simulate(0.78 * wheel.FULL_TURN)
	await frames(2)
	verify("left turned, it leaves it alone", pointer.mode() == VISIBLE)
	wheel.simulate(0.0)


func _drive_in_full_screen() -> void:
	settings.adjust("full_screen", true)
	world.menu.close()
	await frames(2)
	verify("on the road, hidden at once", pointer.mode() == HIDDEN and not pointer._shield.visible)
	await gestures.slide_mouse(Vector2(200, 0))
	verify("full screen: the mouse does not bring it", pointer.mode() == HIDDEN)
	await gestures.hold_mouse(MOUSE_BUTTON_LEFT)
	var before: Vector2 = world.camera._orbit
	verify("a button held turns the camera", pointer.mode() == CAPTURED)
	await gestures.slide_mouse(Vector2(200, 0))
	verify("which does turn", not is_equal_approx(world.camera._orbit.x, before.x))
	await gestures.release_mouse(MOUSE_BUTTON_LEFT)
	verify("released: hidden again", pointer.mode() == HIDDEN)
	await gestures.tap_key(KEY_ESCAPE)
	verify("pause with the keyboard: hidden", world.menu.is_open and pointer.mode() == HIDDEN)
	await gestures.slide_mouse(Vector2(80, 0))
	verify("then the mouse brings it", pointer.mode() == VISIBLE)
	world.menu.close()


func _drive_in_a_window() -> void:
	settings.adjust("full_screen", false)
	await frames(2)
	verify("window: hidden on the road", pointer.mode() == HIDDEN)
	await gestures.slide_mouse(Vector2(200, 0))
	verify("in a window the mouse brings it", pointer.mode() == VISIBLE)
	verify("and it goes away by itself", await loads_within(ENOUGH, func() -> bool: return pointer.mode() == HIDDEN))
	world.camera.drone.launch()
	await frames(2)
	verify("free camera: it holds the mouse", pointer.mode() == CAPTURED)
	world.camera.drone.land()
	await frames(2)
	verify("and gives it back", pointer.mode() == HIDDEN)


func _point_at(place: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.device = gestures.GAMEPAD
	event.position = place
	event.global_position = place
	root.push_input(event, true)
