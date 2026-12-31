extends "res://tests/support/game_test.gd"
## A stretch of the route whose scenery is missing: barrier, starts, race, traffic, car brought back, then the stretch
## that arrives while the game is running, and a tile that cannot be read.
## GAME_TEST=1 TRAFFIC=3 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/closures.gd -- FOLDER

const EAST := 1890  ## only the tiles from this column on are there: from La Grave to Briançon

var packs: Node
var closures: Node3D
var player: Node  ## player 1
var barrier := 0  ## point of the route where the open road begins
var edge := 0.0  ## the same place, in kilometres


func run() -> void:
	folder = picture_folder()
	_install_tiles(EAST)
	open_world(0.05)
	closures = world.closures
	player = world.players[0]
	_check_barrier()
	await _settle()
	_check_start()
	_check_races_and_traffic()
	await _warn_before_the_barrier()
	await _run_into_the_barrier()
	await _go_round_the_barrier()
	await _go_round_it_with_two_players()
	await _receive_the_rest()
	await _meet_a_damaged_tile()


## Pretends that only the tiles from this column on have been downloaded.
func _install_tiles(first_column: int) -> void:
	packs = root.get_node("Packs")
	packs.local = false
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/route.json"))
	for tile: Array in route.tiles + route.off_corridor:
		if tile[0] >= first_column:
			packs._tiles["%d_%d" % [tile[0], tile[1]]] = true


func _settle() -> void:
	await steps(1)
	await wait_for_scenery()
	await steps(30)


## Whether this player is on the open road, a little after the barrier.
func _is_after_barrier(who: Node) -> bool:
	return who.km() > edge + 0.05


func _check_barrier() -> void:
	var closed: Array = closures.closed_stretches
	verify("closed: %s" % [closed], closed.size() == 1 and closed[0].x == 0 and not closures.all_open and closures.get_child_count() == 1)
	barrier = closed[0].y
	edge = barrier * float(world.route.step) / 1000.0


func _check_start() -> void:
	verify("start asked at km 0, given at km %.2f, just after the barrier (km %.2f)" % [player.km(), edge],
		_is_after_barrier(player) and player.km() < edge + 0.15)
	var height: float = player.world_position().y - world.points[player.index].y
	verify("the car stands on the ground", world.car.global_position.y > -50.0 and absf(height) < 1.5)
	var first_km: float = world.placement.first_open_km()
	verify("the first start offered is there too: km %.2f" % first_km, absf(first_km - player.km()) < 0.05)
	var journeys: GDScript = load("res://src/packs/journeys.gd")
	verify("so is the departure, no journey starting near there", absf(world.placement.departure_km() - first_km) < 0.01)
	verify("otherwise it is the start of the journey", journeys.start_after(78.63) == 80.88 and journeys.start_after(0.078) == 0.078)


func _check_races_and_traffic() -> void:
	verify("a race beyond the barrier is refused, one on the open road is not",
		not closures.stretch_open(53.0, 58.42) and not closures.stretch_open(115.42, 1.2) and closures.stretch_open(99.6, 102.8))
	var end: float = (world.points.size() - 1) * float(world.route.step) / 1000.0
	verify("nor is one that goes further than the route", closures.stretch_open(end - 2.0, end - 0.1) and not closures.stretch_open(end - 2.0, end + 0.5))
	var cars: Array = world.traffic.traffic_cars
	var on_open_road := func(car: Node3D) -> bool: return closures.is_open(car.global_position + world.offset)
	verify("%d cars around, none on the closed road" % cars.size(), cars.size() > 3 and cars.all(on_open_road))


## Well before the barrier, the driver learns that the road is closed, and can download what follows without stopping.
func _warn_before_the_barrier() -> void:
	settings._values.traffic = 0
	world.traffic.restart()
	var folder_in_use := _offer_a_stretch()
	var notice: Control = player.closed_road
	world.placement.set_down(world.placement.on_route(point_at(edge + 6.0), -1.0))
	await _settle()
	verify("6 km before the barrier: nothing is said", is_inf(notice.distance) and notice.instruction().is_empty())
	world.placement.set_down(world.placement.on_route(point_at(edge + 2.0), 1.0))
	await _settle()
	verify("nor when it is behind the car", notice.instruction().is_empty())
	world.placement.set_down(world.placement.on_route(point_at(edge + 2.0), -1.0))
	await _settle()
	verify("2 km before it: %s" % [notice.instruction()],
		absf(notice.distance - 2000.0) < 60.0 and notice.section.key == "before" and "700 MB" in str(notice.instruction()))
	await gestures.tap_key(KEY_E)
	verify("the key of the filling stations downloads what follows: %s" % [notice.instruction()],
		packs.queued() == ["before"] and "0 %" in str(notice.instruction()))
	packs.error = "No network."
	verify("the download stops: %s" % [notice.instruction()], "try again" in str(notice.instruction()))
	await gestures.tap_key(KEY_E)
	verify("the same key tries again", packs.error == "" and packs.queued() == ["before"])
	packs.cancel(["before"])
	notice._shown = 100.0
	await steps(60)
	verify("once read, the notice goes away", notice.instruction().is_empty())
	world.placement.set_down(world.placement.on_route(point_at(edge + 0.6), -1.0))
	await _settle()
	verify("and comes back near the barrier: %s" % [notice.instruction()], "600 m" in str(notice.instruction()))
	await photo("closed_road")
	_take_the_offer_back(folder_in_use)


## The part of the route before the barrier becomes a pack to download, in a folder of this test. Returns the usual folder.
func _offer_a_stretch() -> String:
	var usual: String = packs.folder
	packs.folder = OS.get_cache_dir().path_join("project-valley-closures-%d/" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(packs.folder)
	for key: String in ["core", "map", "before", "after"]:
		var part := {version = "222222222222", size = 700000000.0}
		packs.list.append({key = key, title = key, version = part.version, from = edge, to = 200.0, parts = [part]})
		if key != "before":
			FileAccess.open(packs.folder + key + "-222222222222.pck", FileAccess.WRITE).close()
			packs._in_use[key] = packs.list[-1]
		else:
			packs.list[-1].merge({from = 0.0, to = edge}, true)
	return usual


func _take_the_offer_back(usual: String) -> void:
	packs.list.clear()
	packs._in_use.clear()
	for file in DirAccess.get_files_at(packs.folder):
		DirAccess.remove_absolute(packs.folder + file)
	DirAccess.remove_absolute(packs.folder)
	packs.folder = usual


## Straight into it, at 70 km/h, on an empty road.
func _run_into_the_barrier() -> void:
	world.placement.set_down(world.placement.on_route(barrier + 12, -1.0))
	await _settle()
	var car: RigidBody3D = world.car
	car.keyboard = false
	car.launch_at(19.0)
	var before: int = player.index
	for i in 600:
		car.brake = 0.0
		car.handbrake = 0.0
		car.gas = 0.4 if i < 300 else 0.0
		await physics_frame
	verify("the barrier stops the car: km %.3f after leaving km %.3f" % [player.km(), before * float(world.route.step) / 1000.0],
		player.index >= barrier - 1 and player.index < before - 3 and car.linear_velocity.length() < 8.0)


## Drops a car on the closed road, as if it had come by the fields.
func _drop_beyond_barrier(car: RigidBody3D) -> void:
	car.global_position = world.points[barrier - 12] - world.offset + Vector3.UP * 2.0
	await steps(60)
	await _settle()


func _go_round_the_barrier() -> void:
	await _drop_beyond_barrier(world.car)
	var towards_barrier: Vector3 = world.placement.on_route(barrier, -1.0).heading
	verify("past the barrier, the car is brought back: km %.2f" % player.km(),
		_is_after_barrier(player) and player.car.global_basis.z.dot(towards_barrier) < 0.0)
	world.placement.change_village(-1)
	await _settle()
	verify("no jump to a village of the closed road: km %.2f" % player.km(), player.km() > edge)


## Only the one who goes too far is brought back.
func _go_round_it_with_two_players() -> void:
	await _play_together(true)
	var other: Node = world.players[1]
	var here: Vector3 = player.world_position()
	await _drop_beyond_barrier(other.car)
	var between: float = other.world_position().distance_to(here)
	var moved: float = player.world_position().distance_to(here)
	verify("two players: the second one is brought back (km %.2f), %.0f m from the first one, which has not moved (%.1f m)" % [other.km(), between, moved],
		world.players.size() == 2 and _is_after_barrier(other) and between > 10.0 and moved < 1.0)
	await _play_together(false)


func _play_together(yes: bool) -> void:
	world.menu.play_together(yes)
	await frames(30)
	await _settle()


func _receive_the_rest() -> void:
	_install_tiles(0)
	packs.mounted.emit("the rest")
	await steps(2)
	verify("everything is there: no closure, no barrier", closures.all_open and closures.closed_stretches.is_empty() and closures.get_child_count() == 0)
	world.placement.go_to(20.0)
	await _settle()
	verify("km 20 can be reached: km %.2f" % player.km(), absf(player.km() - 20.0) < 0.05 and world.ground_ready(player))


## A file that cannot be read closes the road there, instead of leaving a hole in it.
func _meet_a_damaged_tile() -> void:
	const FURTHER := 40.0
	var p: Vector3 = world.points[point_at(FURTHER)]
	var tile: Vector2i = world.scenery.cell_at(p)
	world.scenery.installed[tile] = TileFiles.new("nowhere")
	world.placement.go_to(FURTHER - 0.5)
	var closed := await loads_within(PATIENCE, func() -> bool: return not closures.all_open)
	verify("a tile that cannot be read: the road is closed there", closed and not closures.is_open(p))
	await _settle()
	verify("and the car stands on the ground, at km %.2f" % player.km(), world.ground_ready(player) and closures.is_open(player.world_position()))
