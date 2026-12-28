extends "res://tests/support/game_test.gd"
## Pictures of the garage, taken in the game at the foot of the mountains: writes godot/assets/garage/<car>.jpg.
## GAME_TEST=1 Godot --path godot --resolution 1160x632 --script res://tests/thumbnails.gd

const KM := 92.0
const SIZE := Vector2i(580, 316)  ## (pixels)
const CLOSER := {truck = 0.86}  ## some cars look small from the usual distance


func run() -> void:
	open_world(KM)
	await wait_for_scenery()
	world.get_node("Hud").visible = false
	world.car.keyboard = false
	world.car.headlights.wanted = true
	var camera := _add_camera()
	for i in load("res://src/car/garage.gd").MODELS.size():
		await _picture(i, camera)


func _add_camera() -> Camera3D:
	var camera := Camera3D.new()
	camera.near = 0.05
	camera.far = 60000.0
	camera.fov = 30.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	return camera


func _picture(model: int, camera: Camera3D) -> void:
	var car: RigidBody3D = world.car
	car.change_to(model)
	car.handbrake = 1.0
	car.steer_input = 0.6
	await frames(60)
	var place := car.get_global_transform_interpolated()
	var length: float = car.half_size.y * CLOSER.get(car.spec.key, 1.0)
	var height: float = car.spec.look_height
	camera.look_at_from_position(place * Vector3(length * 2.0, height * 1.35, car.middle + length * 2.7), place * Vector3(0, height * 0.55, car.middle))
	camera.make_current()
	await frames(6)
	if not has_window():
		return
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	picture.save_jpg("res://assets/garage/%s.jpg" % car.spec.key, 0.9)
