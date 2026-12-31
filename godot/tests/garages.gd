extends "res://tests/support/game_test.gd"
## The garages along the route: each stands on its ground, at the edge of the road, with nothing in the way.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/garages.gd -- [NUMBERS] [measure]
## NUMBERS: some garages only, from 0, separated by commas. measure: writes what the ground says in garages.json, after a
## garage has been added or moved there (its town, km, side and gap are enough).

const TABLE := "res://src/towing/garages.json"
const GROUND := 1  ## collision layer
const ROW := 1.0  ## between two rows of heights of a yard (m)
const COVER := 0.03  ## of the yard over the ground (m)
const AT_ROAD := 0.012  ## the same over the asphalt, where the car goes from one to the other (m)
const INTO_ROAD := 0.2  ## how far the yard goes over the asphalt (m)
const STEEP := 0.14  ## slope of a yard around a bump of the ground
const AGREED := 0.035  ## between the table and the ground (m)

var _shop: Variant  ## repair_shop.gd, for its measurements
var _own: Array[RID] = []  ## bodies of the garages, which are not the ground


func run() -> void:
	_shop = load("res://src/towing/repair_shop.gd")
	var numbers := argument(0, "")
	var measuring := "measure" in arguments
	var table: Array = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var chosen: Array = range(table.size())
	if numbers != "" and numbers != "measure":
		chosen = Array(numbers.split(",")).map(func(n: String) -> int: return int(n))
	open_world(table[chosen[0]].km)
	world.car.keyboard = false
	for body: StaticBody3D in world.garages.find_children("*", "StaticBody3D", true, false):
		_own.append(body.get_rid())
	for n: int in chosen:
		world.placement.go_to(table[n].km)
		await wait_for_scenery()
		await steps(2)
		var found := _measure(table[n])
		if measuring:
			print("MEASURED %d %s" % [n, JSON.stringify(found, "", false)])
		else:
			_compare(table[n], found)
			await _look_around(n, table[n])


# ------------------------------------------------------------------ measuring

func _measure(garage: Dictionary) -> Dictionary:
	var i := point_at(garage.km)
	var along: Vector3 = ((world.points[i + 1] - world.points[i - 1]) * Vector3(1, 0, 1)).normalized()
	var out := along.cross(Vector3.UP) * float(garage.side)  # from the garage to the road
	var front: Vector3 = world.points[i] - out * (float(world.route.width[i]) / 2.0 + float(garage.gap))
	var frame := Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), front)
	var ground := Vector2(INF, -INF)
	for x in range(-13, 14):
		for z in range(0, 21):
			var y := _height(frame, x * 0.5, -z * 0.5)
			ground = Vector2(minf(ground.x, y), maxf(ground.y, y))
	frame.origin.y += ground.y + 0.05
	var reach := _reach(frame, float(garage.gap))
	return {
		town = garage.town, km = garage.km, side = garage.side, gap = garage.gap,
		place = [_rounded(frame.origin.x), _rounded(frame.origin.y), _rounded(frame.origin.z)], facing = snappedf(frame.basis.get_euler().y, 0.0001),
		reach = reach, yard = _yard(frame, reach), depth = _rounded(ground.y - ground.x + 0.05)}


## Where the asphalt begins, at the end of each column of the yard.
func _reach(frame: Transform3D, gap: float) -> Array:
	var found := []
	for column in _shop.COLUMNS:
		var x: float = _shop.yard_place(1.0, float(column) / (_shop.COLUMNS - 1), 1.0).x
		var z := 1.0
		while z < gap + 6.0 and not range(6).all(func(k: int) -> bool: return _on_asphalt(frame * Vector3(x, 0.0, z + k * 0.15))):
			z += 0.05
		found.append(_rounded(z + INTO_ROAD))
	return found


## Heights over the floor: an even slope from the gates to the road, or higher where the ground is.
func _yard(frame: Transform3D, reach: Array) -> Array:
	var count := ceili(float(reach.max()) / ROW) + 1
	var rows := []
	for row in count:
		var line := []
		for column in _shop.COLUMNS:
			var share: float = float(row) / (count - 1)
			var across: float = float(column) / (_shop.COLUMNS - 1)
			var place: Vector2 = _shop.yard_place(share, across, reach[column])
			var end: Vector2 = _shop.yard_place(1.0, across, reach[column])
			var road := _height(frame, end.x, end.y) + AT_ROAD
			var height := lerpf(0.0, road, share)
			if row > 0 and row < count - 1:
				for shift: Vector2 in [Vector2.ZERO, Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
					height = maxf(height, _height(frame, place.x + shift.x, place.y + shift.y) + COVER)
			line.append(height)
		rows.append(line)
	for column in _shop.COLUMNS:  # no bump: the rows around a high one go up too
		var slope := maxf(STEEP * float(reach[column]), absf(rows[-1][column])) / (count - 1)
		for row in range(1, count - 1):
			for other in range(1, count - 1):
				rows[row][column] = maxf(rows[row][column], rows[other][column] - slope * absf(row - other))
	return rows.map(func(line: Array) -> Array: return line.map(_rounded))


static func _rounded(value: float) -> float:
	return snappedf(value, 0.001)


func _ground(p: Vector3) -> Dictionary:
	var from: Vector3 = p - world.offset
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 3.0, from + Vector3.DOWN * 12.0, GROUND, _own)
	return world.get_world_3d().direct_space_state.intersect_ray(ray)


func _on_asphalt(p: Vector3) -> bool:
	var hit := _ground(p)
	return not hit.is_empty() and not String(hit.collider.get_parent().name).ends_with("terrain")


## Of the ground, over the origin of this frame.
func _height(frame: Transform3D, x: float, z: float) -> float:
	var p := frame * Vector3(x, 0.0, z)
	var hit := _ground(p)
	return hit.position.y - p.y if not hit.is_empty() else 0.0


# ------------------------------------------------------------------ checking

func _compare(garage: Dictionary, found: Dictionary) -> void:
	var here := Vector3(garage.place[0], garage.place[1], garage.place[2])
	var measured := Vector3(found.place[0], found.place[1], found.place[2])
	verify("%s: the garage stands where it should (%.3f m)" % [garage.town, here.distance_to(measured)], here.distance_to(measured) < AGREED)
	var worst := 0.0
	for row in mini(found.yard.size(), garage.yard.size()):
		for column in _shop.COLUMNS:
			worst = maxf(worst, absf(found.yard[row][column] - garage.yard[row][column]))
	verify("%s: its yard follows the ground (%.3f m)" % [garage.town, worst], worst < AGREED and found.yard.size() == garage.yard.size())


## Nothing of the scenery stands in the garage nor in its yard, and the car can get to the road.
func _look_around(n: int, garage: Dictionary) -> void:
	var shop: Node3D = world.garages.shops[n]
	var box := BoxShape3D.new()
	box.size = Vector3(_shop.HALF * 2.0, 2.6, _shop.DEPTH + 3.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = GROUND
	query.exclude = _own
	query.transform = shop.global_transform.translated_local(Vector3(0, 1.8, -_shop.DEPTH / 2.0 + 1.5))
	var things: Array = world.get_world_3d().direct_space_state.intersect_shape(query)
	verify("%s: nothing in the way %s" % [garage.town, things.map(func(t: Dictionary) -> String: return t.collider.get_parent().name)], things.is_empty())
	var steepest := 0.0
	for row in garage.yard.size() - 1:
		for column in _shop.COLUMNS:
			var length: float = garage.reach[column] / (garage.yard.size() - 1)
			steepest = maxf(steepest, absf(garage.yard[row + 1][column] - garage.yard[row][column]) / length)
	verify("%s: its yard is not too steep (%.0f %%)" % [garage.town, steepest * 100.0], steepest < 0.26)
	for way: float in [1.0, -1.0]:
		await _drive_out(shop, garage, way)


## The car comes out as after a repair (garage_exit.gd): it touches nothing, and ends in its lane, along the road.
func _drive_out(shop: Node3D, garage: Dictionary, way: float) -> void:
	var player: Node = world.players[0]
	var car: Node3D = player.car
	var i := point_at(garage.km)
	var heading: Vector3 = (world.points[i + 1] - world.points[i]).normalized() * way
	car.freeze = true
	var scene: Variant = load("res://src/towing/garage_exit.gd").new(world, player, shop, heading)
	var box := BoxShape3D.new()
	box.size = Vector3(car.half_size.x * 2.0, 0.7, car.half_size.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = GROUND
	query.exclude = [car.get_rid()]
	var touched := {}
	var steepest := 0.0
	while not scene.advance(STEP):
		car.freeze = true
		if scene.time > scene.OPENING:
			query.transform = car.global_transform.translated_local(Vector3(0, 0.85, car.middle))
			for thing: Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query):
				touched[thing.collider.get_parent().name] = true
		steepest = maxf(steepest, absf(car.global_basis.z.y))
	player.find_axis()
	var road: Dictionary = world.placement.on_route(player.index, way)
	var aside: float = (player.world_position() - road.position).dot(road.heading.cross(Vector3.UP).normalized())
	var place := "%s, towards %s" % [garage.town, "Briançon" if way > 0.0 else "Grenoble"]
	verify("%s: nothing in the way out %s" % [place, touched.keys()], touched.is_empty())
	var in_lane: bool = aside > 0.5 and aside + car.half_size.x < road.half_width + 0.5
	if road.half_width == 0.0:  # the place is already in the middle of the lane, see placement.gd
		in_lane = absf(aside) < 0.4
	verify("%s: the car ends in its lane (%.1f m from the middle, of %.1f)" % [place, aside, road.half_width],
			in_lane and car.global_basis.z.dot(road.heading) > 0.95)
	verify("%s: it does not climb (%.0f %%)" % [place, steepest * 100.0], steepest < 0.17)
	scene.clear()
	await steps(1)
