class_name Scenery
extends Node3D
## The landscape: the 512 m tiles around the players, over a simplified relief that is always there.
##
## Tiles are read and then dressed in background tasks (tile_dresser.gd); the picture never stops to wait for them. What
## only shows close up (rocks, parked cars, shrubs, snowdrifts, then grass) forms two separate layers, added and removed
## with distance. Collisions come last, and only near the players.

const TILE := 512.0  ## side of a tile (m)
const PHYSICS_RADIUS := 900.0  ## beyond this, a tile is visible but has no collisions yet (m)
const DETAIL_RANGE := 1700.0  ## distance at which a tile receives its rocks, parked cars, shrubs and snowdrifts (m)
const MOUNTAIN_SHARE := 3.0  ## the detailed mountains are loaded from this much further away
const HYSTERESIS := 500.0  ## a tile is removed this far beyond the distance at which it is loaded (m)
const MAX_REQUESTS := 12  ## simultaneous background loads
const ADD_TIME := 1200  ## time allowed per frame for incoming scenery (µs); far more while a car waits for its ground
const WAIT_TIME := 9000
enum {DETAILS, GRASS}  ## the two layers

var tiles := {}  ## Vector2i -> displayed tile
var names := {}  ## Vector2i -> name of the tile, for every tile of the map
var installed: Dictionary[Vector2i, TileFiles] = {}  ## those whose files are there
var _world: World
var _dresser := TileDresser.new()
var _mountains := {}  ## tiles of the detailed mountains, all along the route
var _radius := 2300.0
var _missing := 1  ## tiles in range not requested yet
var _reading := {}  ## Vector2i -> TileFiles being read
var _dressing := {}  ## Vector2i -> dressing task
var _dressed := {}  ## Vector2i -> [dressed tile, physics bodies, its TileFiles], to add to the world
var _bodies := {}  ## Vector2i -> [[parent, physics body]] to add when a car comes near
var _layers := {}  ## (x, y, layer) -> node that holds a tile's details or grass
var _layer_tasks := {}  ## (x, y, layer) -> task that builds it
var _built_layers := {}  ## (x, y, layer) -> [node, physics bodies, TileFiles of the tile]
var _near: Array[Vector2i] = []  ## tiles close enough to receive their collisions, nearest first
var _mutex := Mutex.new()
var _relief := DistantRelief.new()
var _origin := Vector2i.ZERO  ## tile that has the cell (0, 0)


func install(world: World) -> void:
	_world = world
	# nothing moves in there; otherwise Godot waits for the graphics card each time a group of trees arrives
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var origin: Array = world.route.tile_origin
	_origin = Vector2i(int(origin[0]), int(origin[1]))
	_read_tiles(world.route)
	list_installed()
	_dresser.clearings = Garages.clearings(origin)
	_dresser.clearings.merge(ChaletSite.clearings(origin))  # no garage stands on the same tiles
	ChaletPlants.prepare()
	_dresser.prepare_city(world)
	add_child(_relief)


## described: content of a file route.json. Returns the tiles that it brings.
func _read_tiles(described: Dictionary) -> Array[Vector2i]:
	var brought: Array[Vector2i] = []
	for d: Array in described.tiles + described.off_corridor:
		var c := Vector2i(int(d[0]), int(d[1])) - _origin
		names[c] = "%d_%d" % [d[0], d[1]]
		brought.append(c)
	for d: Array in described.massif:
		_mountains[Vector2i(int(d[0]), int(d[1])) - _origin] = true
	return brought


## The scenery of a side road, instead of what the route has at the same place. Tiles already there give way to it.
func lay_over(described: Dictionary, folder: String) -> void:
	var signs := Materials.signs_of(folder)
	_relief.lay_over(folder)
	for c in _read_tiles(described):
		installed[c] = TileFiles.new(names[c], folder, signs)
		if tiles.has(c):
			_take_away(c)


func _exit_tree() -> void:
	for tasks: Dictionary in [_dressing, _layer_tasks]:
		for key: Variant in tasks:
			WorkerThreadPool.wait_for_task_completion(tasks[key])
	for waiting: Dictionary in [_dressed, _built_layers]:
		for key: Variant in waiting:
			waiting[key][0].free()
			_free_bodies(waiting[key][1])
	for c: Vector2i in _bodies:
		_free_bodies(_bodies[c])


static func _free_bodies(bodies: Array) -> void:
	for x: Array in bodies:
		x[1].free()


# ------------------------------------------------------------------ what is there

static func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(-p.z / TILE))


## Looks again for the tiles whose files are there: some may have just been downloaded.
func list_installed() -> void:
	for c: Vector2i in names:
		if not installed.has(c) and Packs.has_tile(names[c]):
			installed[c] = TileFiles.new(names[c])


## No tile of the map is missing.
func complete() -> bool:
	return installed.size() == names.size()


## False where the map has a tile whose files are not installed.
func covers(p: Vector3) -> bool:
	var c := cell_at(p)
	return installed.has(c) or not names.has(c)


## The ground around a place is loaded, collisions included.
func ground_ready(p: Vector3) -> bool:
	for x: float in [-90.0, 90.0]:
		for z: float in [-90.0, 90.0]:
			var c := cell_at(p + Vector3(x, 0.0, z))
			if installed.has(c) and (not tiles.has(c) or _bodies.has(c)):
				return false
	return true


## Share of the scenery already loaded around a place (0 to 1), for the waiting screen after a jump.
func progress(p: Vector3) -> float:
	var total := 0
	var done := 0
	var middle := cell_at(p)
	for i in range(-3, 4):
		for j in range(-3, 4):
			var c := middle + Vector2i(i, j)
			if installed.has(c) and _distance(c) < 1300.0:
				total += 1
				done += int(tiles.has(c) and not _layer_tasks.has(Vector3i(c.x, c.y, DETAILS)) and not _layer_tasks.has(Vector3i(c.x, c.y, GRASS)))
	return 1.0 if total == 0 else float(done) / total


## Tiles being read or dressed.
func pending() -> int:
	return _reading.size() + _dressing.size()


## Every wanted tile is displayed, with its details.
func at_rest() -> bool:
	return _missing == 0 and pending() == 0 and _layer_tasks.is_empty()


## Height of the terrain under a point (as Godot sees it), where the detailed tiles have no collisions.
func distant_ground(p: Vector3) -> float:
	var place := p - position
	return _relief.height_at(place, names.get(cell_at(place), "")) + position.y


# ------------------------------------------------------------------ settings and season

func apply_settings() -> void:
	var distances: Array = Settings.DISTANCES[Settings.value("distance")]
	_radius = distances[1]
	_dresser.tree_range = distances[2]
	_dresser.grass_range = Settings.GRASSES[Settings.value("grass")][1]
	RenderingServer.global_shader_parameter_set("tree_range", _dresser.tree_range)
	RenderingServer.global_shader_parameter_set("grass_range", maxf(_dresser.grass_range, 1.0))
	_dresser.apply_ranges(get_tree())


## Winter comes or goes: snowbanks of the tiles already displayed. Called by season.gd.
func cover_with_snow() -> void:
	for q: Vector3i in _layers:
		if q.z == DETAILS:
			_set_snow(_layers[q], Vector2i(q.x, q.y))


func _set_snow(layer: Node3D, c: Vector2i) -> void:
	for part: Node3D in layer.get_children():
		if part.is_in_group("flowers"):
			part.visible = not _world.season.winter
	if _world.season.winter:
		SnowBanks.pile_up(layer, installed[c], _dresser.clearings_of(installed[c]))
	else:
		SnowBanks.clear(layer)


# ------------------------------------------------------------------ choosing the tiles

func _center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * TILE, 0, -(c.y + 0.5) * TILE) + position


## Distance from a tile to the nearest player.
func _distance(c: Vector2i) -> float:
	var here := _center(c)
	var better := INF
	for j in _world.players:
		var d := here - j.focus()
		better = minf(better, Vector2(d.x, d.z).length())
	return better


## During a free camera flight, the tiles around the car stay in place.
func _kept_for_car(c: Vector2i) -> bool:
	var first := _world.players[0]
	var d := _center(c) - first.car.global_position
	return first.camera.drone.flying and Vector2(d.x, d.z).length() < PHYSICS_RADIUS + 300.0


## Tiles ahead of the car come before those behind.
func _priority(c: Vector2i) -> float:
	var better := INF
	for j in _world.players:
		var d := _center(c) - j.focus()
		var forward := -j.camera.global_basis.z if j.camera.drone.flying else j.car.global_basis.z
		var v := Vector2(d.x, d.z)
		better = minf(better, v.length() - 0.45 * v.dot(Vector2(forward.x, forward.z)))
	return better


## Loading distance of a tile: the detailed mountains can be seen from the whole valley.
func _reach(c: Vector2i) -> float:
	return _radius * MOUNTAIN_SHARE if _mountains.has(c) else _radius


## Several times per second: removes the tiles left behind, asks for those that come into range.
func review() -> void:
	_remove_distant_tiles()
	var wanted := _wanted_tiles()
	_missing = wanted.size()
	for c: Vector2i in tiles:
		_fill_out(c)
	_near.assign(_bodies.keys().filter(func(c: Vector2i) -> bool: return tiles.has(c) and _distance(c) < PHYSICS_RADIUS))
	_near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _distance(a) < _distance(b))
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _priority(a) < _priority(b))
	for c in wanted.slice(0, maxi(0, MAX_REQUESTS - _reading.size() - _dressing.size())):
		if ResourceLoader.load_threaded_request(installed[c].model(), "PackedScene") == OK:
			_reading[c] = installed[c]


## One tile at a time: freeing them takes a while. All at once behind the waiting screen.
func _remove_distant_tiles() -> void:
	var waiting := _world.still()
	for c: Vector2i in tiles.keys():
		if _distance(c) <= _reach(c) + HYSTERESIS or _kept_for_car(c):
			continue
		_take_away(c)
		if not waiting:
			return


func _take_away(c: Vector2i) -> void:
	tiles[c].queue_free()
	tiles.erase(c)
	for k in 2:
		_layers.erase(Vector3i(c.x, c.y, k))
	_free_bodies(_bodies.get(c, []))
	_bodies.erase(c)
	_relief.show_tile(names[c], true)


func _wanted_tiles() -> Array[Vector2i]:
	var wanted := {}
	var n := ceili(_radius * MOUNTAIN_SHARE / TILE)
	for who in _world.players:
		var middle := cell_at(who.focus() - position)
		for i in range(-n, n + 1):
			for j in range(-n, n + 1):
				var c := middle + Vector2i(i, j)
				if installed.has(c) and not (tiles.has(c) or _reading.has(c) or _dressing.has(c)) and _distance(c) < _reach(c):
					wanted[c] = true
	var found: Array[Vector2i] = []
	found.assign(wanted.keys())
	return found


## Adds or removes the layers of a tile, depending on its distance.
func _fill_out(c: Vector2i) -> void:
	var d := _distance(c)
	for k in 2:
		var q := Vector3i(c.x, c.y, k)
		var reach := DETAIL_RANGE
		if k == GRASS:
			reach = _dresser.grass_range + 560.0 if _dresser.grass_range > 0.0 else 0.0
		if _layers.has(q):
			if d > reach + 250.0 and not _kept_for_car(c):
				_remove_layer(q)
		elif d < reach and not _layer_tasks.has(q):
			_layer_tasks[q] = WorkerThreadPool.add_task(_build_layer.bind(q, installed[c]))


func _remove_layer(q: Vector3i) -> void:
	var c := Vector2i(q.x, q.y)
	var layer: Node3D = _layers[q]
	if _bodies.has(c):
		for x: Array in _bodies[c].filter(func(y: Array) -> bool: return y[0] == layer):
			x[1].free()
			_bodies[c].erase(x)
	layer.queue_free()
	_layers.erase(q)


# ------------------------------------------------------------------ background tasks

## "installed" may change meanwhile: the files of the tile are given to the tasks.
func _build_tile(c: Vector2i, files: TileFiles, scene: PackedScene) -> void:
	var tile := _dresser.build(scene, files, _mountains.has(c))
	tile.position = Vector3(c.x * TILE, 0, -c.y * TILE)
	var bodies := _detach_bodies(tile)
	_mutex.lock()
	_dressed[c] = [tile, bodies, files]  # nothing else: the game walks through _bodies at the same time
	_mutex.unlock()


func _build_layer(q: Vector3i, files: TileFiles) -> void:
	var layer := _dresser.build_grass(files) if q.z == GRASS else _dresser.build_details(files, _world.season.winter)
	var bodies := _detach_bodies(layer)
	_mutex.lock()
	_built_layers[q] = [layer, bodies, files]
	_mutex.unlock()


## Sets aside the physics bodies of a tile or a layer: [[parent, body]].
static func _detach_bodies(node: Node3D) -> Array:
	var bodies := []
	for body in node.find_children("*", "StaticBody3D", true, false):
		bodies.append([body.get_parent(), body])
		body.owner = null
		for shape in body.get_children():
			shape.owner = null
		body.get_parent().remove_child(body)
	return bodies


# ------------------------------------------------------------------ adding to the world

func _process(_delta: float) -> void:
	_start_dressing()
	if _dressing.is_empty() and _layer_tasks.is_empty() and _near.is_empty():
		return
	var deadline := Time.get_ticks_usec() + (WAIT_TIME if _world.still() else ADD_TIME)
	if _add_tiles(deadline) and _add_layers(deadline):
		_add_bodies(deadline)


## The tiles that have been read go to a background task.
func _start_dressing() -> void:
	for c: Vector2i in _reading.keys():
		var files: TileFiles = _reading[c]
		var file := files.model()
		var state := ResourceLoader.load_threaded_get_status(file)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_reading.erase(c)
		if state != ResourceLoader.THREAD_LOAD_LOADED:
			_do_without(c, file)
			continue
		var scene: PackedScene = ResourceLoader.load_threaded_get(file)
		if files == installed[c] and _distance(c) < _reach(c) + HYSTERESIS:
			_dressing[c] = WorkerThreadPool.add_task(_build_tile.bind(c, files, scene))


## A missing or damaged file: the tile no longer counts as installed, and the road is closed there.
func _do_without(c: Vector2i, file: String) -> void:
	push_error("Unreadable tile: " + file)
	installed.erase(c)
	_world.closures.review()


## The result of a finished task, or null while it is still running.
func _collect(tasks: Dictionary, results: Dictionary, key: Variant) -> Variant:
	if not WorkerThreadPool.is_task_completed(tasks[key]):
		return null
	WorkerThreadPool.wait_for_task_completion(tasks[key])
	tasks.erase(key)
	_mutex.lock()
	var result: Array = results[key]
	results.erase(key)
	_mutex.unlock()
	return result


## These three return false once the time allowed for the frame is over.
func _add_tiles(deadline: int) -> bool:
	for c: Vector2i in _dressing.keys():
		var result: Variant = _collect(_dressing, _dressed, c)
		if result == null:
			continue
		var tile: Node3D = result[0]
		if result[2] != installed[c]:  # a side road has been laid over it in the meantime
			_free_bodies(result[1])
			tile.free()
			continue
		_bodies[c] = result[1]
		TileDresser.complete(tile)
		add_child(tile)
		tiles[c] = tile
		_relief.show_tile(names[c], false)
		_fill_out(c)
		if _distance(c) < PHYSICS_RADIUS:
			_near.append(c)
		if Time.get_ticks_usec() > deadline:
			return false
	return true


func _add_layers(deadline: int) -> bool:
	for q: Vector3i in _layer_tasks.keys():
		var result: Variant = _collect(_layer_tasks, _built_layers, q)
		if result == null:
			continue
		_attach_layer(q, result[0], result[1], result[2])
		if Time.get_ticks_usec() > deadline:
			return false
	return true


func _add_bodies(deadline: int) -> bool:
	while not _near.is_empty():
		var waiting: Array = _bodies.get(_near[0], [])
		if waiting.is_empty():
			_bodies.erase(_near.pop_front())
			continue
		var x: Array = waiting.pop_back()
		x[0].add_child(x[1])
		if Time.get_ticks_usec() > deadline:
			return false
	return true


## A layer is ready: it joins its tile, if that is still there.
func _attach_layer(q: Vector3i, layer: Node3D, bodies: Array, files: TileFiles) -> void:
	var c := Vector2i(q.x, q.y)
	if not tiles.has(c) or files != installed[c]:
		_free_bodies(bodies)
		layer.free()
		return
	var tile: Node3D = tiles[c]
	if q.z == GRASS:
		_dresser.tint_grass(layer, tile)
	elif layer.get_meta("winter") != _world.season.winter:  # the season changed in the meantime
		_set_snow(layer, c)
	tile.add_child(layer)
	_layers[q] = layer
	if not bodies.is_empty():
		_bodies.get_or_add(c, []).append_array(bodies)
