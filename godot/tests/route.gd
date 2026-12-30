extends "res://tests/support/game_test.gd"
## Autopilot: drives along a piece of the route and reports blockages, falls and departures from the road.
## Godot --headless --fixed-fps 60 --path godot --script res://tests/route.gd -- START_KM END_KM [i] [ROAD]
## "i": inside view; ROAD: a side road, "galibier", the kilometres are then its own. Without --headless, also measures
## smoothness.

const Autopilot := preload("res://tests/support/autopilot.gd")
const FrameTimes := preload("res://tests/support/frame_times.gd")
const TOO_MANY := 25  ## troubles, after which it gives up
const TOO_LONG := 1500.0  ## (s)

var autopilot: Autopilot
var frame_times := FrameTimes.new(self)
var time := 0.0  ## spent driving (s)
var distance := 0.0  ## (m)
var widest_offset := 0.0  ## from the centre line (m)
var troubles: Array[String] = []
var closest_new := INF  ## distance of the closest tile that appeared while driving (m)
var _known_tiles := {}


func run() -> void:
	var start_km := float(arguments[0])
	var end_km := float(arguments[1])
	open_world(start_km)
	if arguments.size() > 2 and arguments[-1] != "i":
		start_km += world.branches.find(arguments[-1]).first * float(world.route.step) / 1000.0
		end_km += world.branches.find(arguments[-1]).first * float(world.route.step) / 1000.0
		world.placement.go_to(start_km)
	if "i" in arguments:
		world.camera.view = world.camera.View.INTERIOR
	var player: Node = world.players[0]
	player.car.keyboard = false
	autopilot = Autopilot.new(world, player)
	await _set_off()
	while not _is_over(end_km):
		await physics_frame
		let_scenery_load()
		_drive()
		var trouble := autopilot.trouble(STEP)
		if trouble != "":
			troubles.append("%s km %.2f %s" % [trouble, player.km(), _neighbours(player.car)])
			world.placement.go_to(player.km() + 0.06)
			await _set_off()
	_report(start_km, end_km)
	failures += troubles.size()


## Once all the scenery is in place: what is there does not count as appearing.
func _set_off() -> void:
	frame_times.counting = false
	await wait_for_scenery()
	_known_tiles.clear()
	for cell: Vector2i in world.scenery.tiles:
		_known_tiles[cell] = true


func _is_over(end_km: float) -> bool:
	var player: Node = world.players[0]
	return player.km() >= end_km or player.index >= player.road().last - 8 or troubles.size() > TOO_MANY or time > TOO_LONG


func _drive() -> void:
	autopilot.drive()
	time += STEP
	frame_times.counting = time > 2.0
	distance += autopilot.speed * STEP
	widest_offset = maxf(widest_offset, autopilot.offset())
	for cell: Vector2i in world.scenery.tiles:
		if not _known_tiles.has(cell):
			_known_tiles[cell] = true
			closest_new = minf(closest_new, world.scenery._distance(cell))


## Names of the objects touched around the car, to understand a blockage.
func _neighbours(car: RigidBody3D) -> Array:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.7, 4.4)
	query.shape = box
	query.transform = car.global_transform.translated_local(Vector3(0, 0.75, 0))
	query.exclude = [car.get_rid()]
	var touched := car.get_world_3d().direct_space_state.intersect_shape(query)
	return touched.map(func(contact: Dictionary) -> String: return "%s/%s" % [contact.collider.get_parent().name, contact.collider.name])


func _report(start_km: float, end_km: float) -> void:
	var player: Node = world.players[0]
	var used: float = player.car.spec.tank * 0.5 - player.fuel.litres  # counted if FUEL=1
	print("RESULT km %.1f-%.1f reached %.2f in %.0f simulated s, average %.0f km/h, widest offset from the centre line %.1f m, " % [
		start_km, end_km, player.km(), time, distance / maxf(time, STEP) * 3.6, widest_offset],
		"closest tile to appear at %.0f m, %.2f L, problems %d %s" % [closest_new, used, troubles.size(), troubles])
	if has_window():
		print("FRAMES ", frame_times.summary())
