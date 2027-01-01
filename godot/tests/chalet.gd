extends "res://tests/support/game_test.gd"
## The chalet above Villeneuve: it stands on its ground, nothing is in the way, and a car gets there from the main road.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/chalet.gd -- [measure]
## measure: writes what the ground says in chalet.json, after the chalet or its lane (place, facing, bends, crossing) has been moved.

const TABLE := "res://src/chalet/chalet.json"
const PLANTS := "res://src/chalet/chalet_plants.bin"
const KM := 107.9  ## where the road that leads there leaves the main one
const GROUND := 1  ## collision layer
const COVER := 0.05  ## of the lane and the court over the ground (m)
const AT_ROAD := 0.012  ## the same over the asphalt, where the car goes from one to the other (m)
const LANE_SLOPE := 0.12  ## at most
const COURT_SLOPE := 0.12
const AGREED := 0.035  ## between the table and the ground (m)

var _own: Array[RID] = []  ## bodies of the chalet, which are not the ground
var _longest_off := 0.0  ## time without a wheel on a road (s)
var _grounds: Variant  ## chalet_grounds.gd, for its measurements


func run() -> void:
	_grounds = load("res://src/chalet/chalet_grounds.gd")
	open_world(KM)
	world.car.keyboard = false
	for body: StaticBody3D in world.chalet.find_children("*", "StaticBody3D", true, false):
		_own.append(body.get_rid())
	await wait_for_scenery()
	await loads_within(60.0, world.at_rest)
	await steps(2)
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var found := _measure(table)
	if "measure" in arguments:
		var written := FileAccess.open(TABLE, FileAccess.WRITE)
		written.store_string(_written(found))
		_plant()
		print("MEASURED")
		return
	_compare(table, found)
	_look_around()
	_look_at_plants()
	_check_network()
	await _drive_there()
	await _drive_back()
	_ask_the_way()
	await _start_from_there()
	_not_for_everyone()


# ------------------------------------------------------------------ measuring

func _measure(table: Dictionary) -> Dictionary:
	var place := Vector3(table.place[0], table.place[1], table.place[2])
	var frame := Transform3D(Basis(Vector3.UP, table.facing), place)
	var lowest := INF
	for x in range(-7, 8):
		for z in range(-13, 6):
			lowest = minf(lowest, _height(frame, x, z))
	var court := _court(frame)
	var flat := _lane_from_above(table.bends)
	var bridge := [_nearest(flat, table.crossing[0]), _nearest(flat, table.crossing[1])]
	var way := _lane(flat, bridge, frame, court)
	return {
		place = table.place, facing = table.facing, bends = table.bends, crossing = table.crossing, spots = _spots(table.spots, frame), depth = _rounded(-lowest),
		bridge = bridge, way = way, verges = _verges(way, frame), court = court}


## The ground at the foot of the banks of the lane, left then right.
func _verges(way: Array, frame: Transform3D) -> Array:
	var line := PackedVector3Array()
	for p: Array in way:
		line.append(frame.affine_inverse() * Vector3(p[0], p[1], p[2]))
	var verges := []
	for k in line.size():
		var along := ((line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]) * Vector3(1, 0, 1)).normalized()
		var foot: Vector3 = along.cross(Vector3.UP) * float(load("res://src/chalet/chalet_lane.gd").FOOT)
		verges.append([-1.0, 1.0].map(func(side: float) -> float: return _rounded(_height(frame, line[k].x + foot.x * side, line[k].z + foot.z * side))))
	return verges


func _spots(spots: Dictionary, frame: Transform3D) -> Dictionary:
	var found := {}
	for thing: String in spots:
		found[thing] = [spots[thing][0], _rounded(_height(frame, spots[thing][0], spots[thing][2])), spots[thing][2], spots[thing][3]]
	return found


func _plant() -> void:
	var planter := preload("res://tests/support/chalet_planter.gd").new(world, _own)
	planter.plant()
	var counts := [0, 0, 0, 0, 0, 0]
	for plant: Array in planter.found:
		counts[plant[0]] += 1
	print("PLANTED trees, garden trees, shrubs, flowers, tufts, rocks: ", counts)
	FileAccess.open(PLANTS, FileAccess.WRITE).store_buffer(planter.packed())


## Heights over the floor: level, or higher where the ground is.
func _court(frame: Transform3D) -> Array:
	var cells: Vector2i = _grounds.CELLS
	var area: Rect2 = _grounds.COURT
	var rows := []
	for row in cells.y + 1:
		var line := []
		for column in cells.x + 1:
			var p := area.position + area.size * Vector2(float(column) / cells.x, float(row) / cells.y)
			var height: float = _grounds.LEVEL
			for shift: Vector2 in [Vector2.ZERO, Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
				height = maxf(height, _height(frame, p.x + shift.x, p.y + shift.y) + COVER)
			line.append(height)
		rows.append(line)
	var gentle := []
	for row in cells.y + 1:  # no step: around a high place the court goes up too
		var line := []
		for column in cells.x + 1:
			var height := -INF
			for other in cells.y + 1:
				for beside in cells.x + 1:
					height = maxf(height, rows[other][beside] - COURT_SLOPE * Vector2(row - other, column - beside).length())
			line.append(_rounded(height))
		gentle.append(line)
	return gentle


## A smooth line through the bends, one point every metre, without its heights.
static func _lane_from_above(bends: Array) -> PackedVector3Array:
	var curve := Curve3D.new()
	curve.bake_interval = 0.1
	for k in bends.size():
		var before: Array = bends[maxi(k - 1, 0)]
		var after: Array = bends[mini(k + 1, bends.size() - 1)]
		var handle := Vector3(after[0] - before[0], 0, after[1] - before[1]) / 6.0
		curve.add_point(Vector3(bends[k][0], 0, bends[k][1]), -handle, handle)
	var line := PackedVector3Array()
	for k in floori(curve.get_baked_length()):
		line.append(curve.sample_baked(k))
	return line


static func _nearest(line: PackedVector3Array, p: Array) -> int:
	var found := 0
	for k in line.size():
		if line[k].distance_to(Vector3(p[0], 0, p[1])) < line[found].distance_to(Vector3(p[0], 0, p[1])):
			found = k
	return found


## With its heights: over the ground on its whole width, level from one side to the other, without a hump; it ends at the edge of the court.
func _lane(flat: PackedVector3Array, bridge: Array, frame: Transform3D, court: Array) -> Array:
	var area: Rect2 = _grounds.COURT
	var line := PackedVector3Array()
	for p in flat:
		line.append(p)
		var here := frame.affine_inverse() * p
		if area.grow(-0.15).has_point(Vector2(here.x, here.z)):
			break
	var heights: Array[float] = []
	var asphalt := 0
	for k in line.size():
		var along := (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
		var aside := along.cross(Vector3.UP)
		var height := -INF
		for across: float in [-1.7, -0.85, 0.0, 0.85, 1.7]:
			for ahead: float in [-0.5, 0.0, 0.5]:
				height = maxf(height, _world_height(line[k] + aside * across + along * ahead))
		if k == asphalt and _on_asphalt(line[k]):
			asphalt = k + 1
			height = _world_height(line[k]) + AT_ROAD
		else:
			height += COVER
		heights.append(height)
	for k in range(bridge[0] + 1, bridge[1]):
		heights[k] = lerpf(heights[bridge[0]], heights[bridge[1]], float(k - bridge[0]) / (bridge[1] - bridge[0]))
	var cell := frame.affine_inverse() * line[-1]
	var end: float = frame.origin.y + court[roundi((cell.z - area.position.y) / area.size.y * (court.size() - 1))][-1]
	heights[-1] = end
	var gentle: Array[float] = []
	for k in heights.size():
		var height := -INF
		for other in heights.size():
			height = maxf(height, heights[other] - LANE_SLOPE * absf(k - other))
		gentle.append(height)
	for pass_number in 4:  # round off, never into the ground
		var before := gentle.duplicate()
		for k in range(maxi(asphalt, 1), gentle.size() - 1):
			gentle[k] = maxf((before[k - 1] + before[k] + before[k + 1]) / 3.0, heights[k] if k <= bridge[0] or k >= bridge[1] else -INF)
	var way := []
	for k in line.size():
		way.append([_rounded(line[k].x), _rounded(gentle[k] - (0.01 if k == line.size() - 1 else 0.0)), _rounded(line[k].z)])
	return way


static func _rounded(value: float) -> float:
	return snappedf(value, 0.001)


## One line for each list, to be read in a diff.
static func _written(found: Dictionary) -> String:
	var lines := []
	for key: String in found:
		lines.append("\t\"%s\": %s" % [key, JSON.stringify(found[key], "", false)])
	return "{\n" + ",\n".join(lines) + "\n}\n"


func _ground(p: Vector3) -> Dictionary:
	var from: Vector3 = Vector3(p.x, 1450.0, p.z) - world.offset
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 120.0, GROUND, _own)
	return world.get_world_3d().direct_space_state.intersect_ray(ray)


func _on_asphalt(p: Vector3) -> bool:
	var hit := _ground(p)
	return not hit.is_empty() and not String(hit.collider.get_parent().name).ends_with("terrain")


func _world_height(p: Vector3) -> float:
	var hit := _ground(p)
	return hit.position.y + world.offset.y if not hit.is_empty() else -INF


## Of the ground, over the origin of this frame.
func _height(frame: Transform3D, x: float, z: float) -> float:
	return _world_height(frame * Vector3(x, 0.0, z)) - frame.origin.y


# ------------------------------------------------------------------ checking

func _compare(table: Dictionary, found: Dictionary) -> void:
	var worst := absf(found.depth - table.depth)
	for k in mini(found.way.size(), table.way.size()):
		worst = maxf(worst, absf(found.way[k][1] - table.way[k][1]))
	for k in mini(found.verges.size(), table.verges.size()):
		for side in 2:
			worst = maxf(worst, absf(found.verges[k][side] - table.verges[k][side]))
	for row in table.court.size():
		for column in table.court[row].size():
			worst = maxf(worst, absf(found.court[row][column] - table.court[row][column]))
	verify("the lane and the court follow the ground (%.3f m)" % worst, worst < AGREED and found.way.size() == table.way.size())


## A clear way for a car, from the last house to the door; nothing of the scenery in the house or on the terrace.
func _look_around() -> void:
	var house := BoxShape3D.new()
	house.size = Vector3(13.0, 6.0, 16.6)
	verify("nothing else stands in the house %s" % [_things(house, Vector3(0, 3.2, -4.2), Basis())], _things(house, Vector3(0, 3.2, -4.2), Basis()).is_empty())
	var car := BoxShape3D.new()
	car.size = Vector3(2.0, 1.3, 4.0)
	var line: PackedVector3Array = world.chalet.track._line
	var touched := {}
	for k in range(3, line.size() - 3):
		var along := line[k + 1] - line[k - 1]
		for thing: String in _things(car, line[k] + Vector3.UP * 1.05, Basis.looking_at(along), false):
			touched[thing] = true
	verify("the lane is clear %s" % [touched.keys()], touched.is_empty())


## What this shape touches there, in the axes of the chalet.
func _things(shape: Shape3D, place: Vector3, turned: Basis, without_own := true) -> Array:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = GROUND
	query.exclude = _own if without_own else [] as Array[RID]
	query.transform = world.chalet.global_transform * Transform3D(turned, place)
	return world.get_world_3d().direct_space_state.intersect_shape(query).map(func(t: Dictionary) -> String: return t.collider.get_parent().name)


## Every plant has its foot on the ground, and none grows where one walks, drives or lives, nor in the water.
func _look_at_plants() -> void:
	var plants: Variant = load("res://src/chalet/chalet_plants.gd")
	var planter := preload("res://tests/support/chalet_planter.gd").new(world, _own)
	var to_chalet: Transform3D = world.chalet.frame().affine_inverse()
	var counts: Array[int] = [0, 0, 0, 0]
	var worst := 0.0
	var misplaced: Array[String] = []
	for cell: Vector2i in planter._tiles():
		for kind: int in [plants.TREES, plants.GARDEN, plants.BUSHES, plants.FLOWERS]:
			var all: PackedFloat32Array = plants.growing(planter._tile_name(cell), kind)
			for i in range(0, all.size(), 16):
				var p := to_chalet * (Vector3(all[i + 3], all[i + 7], all[i + 11]) + Vector3(cell.x, 0, -cell.y) * 512.0)
				var place := Vector2(p.x, p.z)
				counts[kind] += 1
				var height: float = planter.ground(place)
				if is_nan(height) or not planter._is_free(place, 0.0):
					misplaced.append("%d at %.1f, %.1f" % [kind, p.x, p.z])
				else:
					worst = maxf(worst, absf(p.y - height))
	verify("trees, garden trees, shrubs and flowers around the chalet %s" % [counts], counts.all(func(n: int) -> bool: return n > 30))
	verify("they stand on the ground (%.3f m)" % worst, worst < AGREED)
	verify("none is in the way %s" % [misplaced.slice(0, 5)], misplaced.is_empty())


func _check_network() -> void:
	var network: Variant = world.network
	verify("every road has its name", network.names.size() == network.types.size() and network.starts.size() == network.types.size() + 1)
	var lane: PackedVector3Array = load("res://src/chalet/chalet_site.gd").lane()
	var found: Dictionary = network.nearest(lane[40], 10.0, true)
	verify("the lane is on the maps (%s)" % network.names[found.road], network.names[found.road] == "Chemin du Chalet")
	var end: Dictionary = network.nearest(lane[0], 10.0, true)
	verify("it begins at the end of a street (%.1f m)" % end.distance, end.distance < 1.0)
	verify("the chalet has a name of its own", world.place_name_at(lane[-1]) == "Le chalet")


# ------------------------------------------------------------------ driving there, and the film

## From the main road: the street that climbs along the stream, then the lane.
func _way_up() -> PackedVector3Array:
	var network: Variant = world.network
	var way := PackedVector3Array([network.points[network.starts[network.names.find("Chemin des Rules")]]])
	for title: String in ["Chemin des Rules", "Chemin du Chalet"]:
		var road: int = network.names.find(title)
		way.append_array(network.points.slice(network.starts[road], network.starts[road + 1]))
	way.append(world.chalet.start().position)
	return way


## Follows this way; false if it takes longer than this (s). Notes the worst moments.
func _drive(way: PackedVector3Array, pace: float, longest: float) -> bool:
	var car: RigidBody3D = world.car
	var at := 0
	var end: int = Engine.get_physics_frames() + int(longest * STEPS_PER_SECOND)
	while Engine.get_physics_frames() < end:
		await physics_frame
		var here: Vector3 = car.global_position + world.offset
		while at < way.size() - 1 and Vector2(way[at].x - here.x, way[at].z - here.z).length() < 5.0:
			at += 1
		var left := here.distance_to(way[-1])
		var aim: Vector3 = car.global_basis.inverse() * (way[at] - here)
		var speed := car.linear_velocity.dot(car.global_basis.z)
		var wanted := minf(pace, maxf((left - 1.5) * 0.8, 0.0))
		car.keyboard = false
		car.steer_input = clampf(atan2(aim.x, aim.z) * 2.2, -1.0, 1.0)
		car.gas = clampf((wanted - speed) * 0.5, 0.0, 1.0)
		car.brake = clampf((speed - wanted) * 0.4, 0.0, 1.0)
		car.handbrake = 0.0
		_longest_off = maxf(_longest_off, world.players[0].way_back.off)
		if left < 2.5 and speed < 0.3:
			return true
	return false


func _drive_there() -> void:
	var way := _way_up()
	var heading := (way[3] - way[1]).normalized()
	world.placement.set_down({position = way[1], heading = heading, half_width = 1.75})
	await wait_for_ground()
	var arrival: Variant = world.chalet.arrival
	var trips := []
	arrival.arrived.connect(func(trip: RefCounted) -> void: trips.append(trip))
	await seconds(1.0)
	world.players[0].recorder.trip.distance = 5000.0  # as if it had begun further away
	verify("a car drives up to the door", await _drive(way, 8.0, 75.0))
	verify("always on a road (%.1f s off it)" % _longest_off, _longest_off < 1.5)
	verify("the film begins when it stops", await happens_within(4.0, func() -> bool: return arrival.stage == arrival.PLAYING))
	verify("the trip ends at the chalet", trips.size() == 1 and trips[0].to == "Le chalet")
	verify("and the next one begins", world.players[0].recorder.trip.distance == 0.0)
	verify("the camera films", world.scene_of(world.players[0]) == arrival)
	await _watch_film(arrival)


func _watch_film(arrival: Variant) -> void:
	var gestures := preload("res://tests/support/gestures.gd").new(self)
	await happens_within(20.0, func() -> bool: return arrival.time > 12.6)
	verify("the host holds out the keys", arrival._host.is_playing(arrival._host.GIVE) and arrival._host._keys.visible)
	await gestures.tap_key(KEY_ENTER)
	verify("Enter goes to the figures of the trip", await happens_within(1.0, func() -> bool: return arrival._card != null))
	await gestures.tap_key(KEY_ENTER)
	verify("then back to the car", await happens_within(2.0, func() -> bool: return arrival.stage == arrival.WAITING))
	await seconds(3.0)
	verify("which can leave", not world.car.retained and world.players[0].hud.visible and arrival._host == null)
	verify("the film is not shown again", arrival.stage == arrival.WAITING)


func _drive_back() -> void:
	var way := _way_up()
	way.reverse()
	way = way.slice(1, way.size() - 20)
	_longest_off = 0.0
	verify("the car drives out of the court and down the lane", await _drive(way, 7.0, 75.0))
	verify("always on a road (%.1f s off it)" % _longest_off, _longest_off < 1.5)


## From the main road, half a kilometre before the turn, then just after it.
func _ask_the_way() -> void:
	var guide: RefCounted = load("res://src/chalet/chalet_guide.gd").new()
	var player: Variant = world.players[0]
	var told: Array[String] = []
	for km: float in [60.0, 107.0, 107.4, 107.5, 108.1]:
		player.index = point_at(km)
		told.append(guide.review(player, true))
	verify("the way is told once, before the turn %s" % [told], told[2] != "" and told[0] + told[1] + told[3] + told[4] == "")
	player.index = point_at(108.4)
	guide = load("res://src/chalet/chalet_guide.gd").new()
	verify("and otherwise from Briançon", not guide.review(player, false) in ["", told[2]])
	player.find_axis()


## From the map, somewhere else on the route: the car stands in the court, and nobody comes out.
func _start_from_there() -> void:
	world.placement.set_down(world.placement.on_route(point_at(60.0)))
	await wait_for_scenery()
	world.menu.open("map")
	world.menu.map._list.get_node("chalet").pressed.emit()
	await photo("map")
	await frames(40)
	await photo("map_near")
	verify("the map offers to start from the chalet (%s)" % world.menu.map._title.text, world.menu.map.choice.is_open())
	world.menu.map._leave()
	await wait_for_ground()
	await seconds(3.0)
	verify("one can start from the chalet, without the film", world.chalet.arrival.stage == world.chalet.arrival.WAITING)
	var here: Vector3 = world.chalet.to_local(world.car.global_position)
	verify("in the court (%.1f, %.1f)" % [here.x, here.z], _grounds.COURT.has_point(Vector2(here.x, here.z)) and here.y > -0.4)


func _not_for_everyone() -> void:
	var arrival: Variant = world.chalet.arrival
	verify("the film is for one player", arrival._possible())
	world.players.append(world.players[0])
	verify("not for two", not arrival._possible())
	world.players.pop_back()
