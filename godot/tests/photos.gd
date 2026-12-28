extends "res://tests/support/game_test.gd"
## Takes screenshots along the route (opens a small window):
## Godot --path godot --resolution 960x540 --script res://tests/photos.gd -- FOLDER KM [KMi ...]   ("i" after the
## kilometre: inside view)

const SETTLING := 70  ## frames left to the car and the camera to come to rest


func run() -> void:
	folder = arguments[0]
	var places := arguments.slice(1)
	open_world(float(places[0].trim_suffix("i")))
	world.car.keyboard = false
	for i in places.size():
		var km := float(places[i].trim_suffix("i"))
		if i > 0:
			world.placement.go_to(km)
		await wait_for_scenery()
		world.camera.view = world.camera.View.INTERIOR if places[i].ends_with("i") else world.camera.View.EXTERIOR
		await frames(SETTLING)
		save_picture("game_%02d_%06.2f" % [i, km])
		var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("photo %.2f: %d fps, %d triangles, car up.y %.2f" % [km, Engine.get_frames_per_second(), triangles, world.car.global_basis.y.y])
