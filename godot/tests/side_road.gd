extends "res://tests/support/game_test.gd"
## A side road, the climb of the Col du Galibier: how it joins the route, what the car is told there, the barrier of the
## winter, the traffic that turns off, the race, and the game without its scenery, then with it.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/side_road.gd

const KEY := "galibier"
const HIGHEST_STEP := 0.12  ## of the ground, from one place to the next one, 50 cm further (m)
const WINTER := 2
const SUMMER := 0

var road: RefCounted  ## a Stretch
var player: Node
var start := 0.0  ## kilometre at which the side road starts, after those of the route


func run() -> void:
	open_world(88.1)
	player = world.players[0]
	player.car.keyboard = false
	road = world.branches.find(KEY)
	start = road.first * float(world.route.step) / 1000.0
	_check_line()
	await wait_for_scenery()
	await steps(80)
	_check_ground()
	await _check_dashboard()
	_check_map()
	await _close_for_the_winter()
	await _turn_off()
	await _come_back()
	await _race()
	await _do_without()


func _at(km: float, way := 1.0) -> void:
	world.placement.go_to(start + km, way)
	await wait_for_scenery()
	await steps(20)


# ------------------------------------------------------------------ the road

func _check_line() -> void:
	var path: RefCounted = world.road_path
	var gap: float = world.points[road.first].distance_to(world.points[road.junction])
	verify("the side road starts %.0f m from the route, at km %.2f" % [gap, road.junction * path.spacing / 1000.0], gap < 60.0)
	var last: float = world.stretches[0].last
	verify("the route ends in Briançon, and the side road is not the rest of it",
		path.point_at(last + 0.5, 0.0).distance_to(world.points[road.first]) > 1000.0
		and path.point_at(road.first - 0.0, 0.0).distance_to(world.points[road.first]) < 1.0)
	var lost := 0
	for i in range(road.first + 2, road.last - 2, 7):
		var place: Vector2 = path.locate(world.points[i] + Vector3.UP, 200.0)
		lost += int(absf(place.x - i) > 1.0)
	for i in range(2, int(last), 211):
		var place: Vector2 = path.locate(world.points[i] + Vector3.UP, road.first + 50.0)
		lost += int(absf(place.x - i) > 1.0)
	verify("%d places not found again along the two roads" % lost, lost == 0)
	var steepest := 0.0
	for i in range(road.first, road.last):
		steepest = maxf(steepest, absf(world.points[i + 1].y - world.points[i].y) / path.spacing)
	var top: float = world.points[road.last - 53].y
	verify("steepest slope %.0f %%, %.0f m at the top" % [steepest * 100.0, top], steepest < 0.16 and absf(top - 2641.0) < 4.0)


## From the lane of the route to the first kilometre of the side road, the asphalt goes up and down without a step.
func _check_ground() -> void:
	var here: Vector3 = world.points[road.junction]
	var line: Array[Vector3] = [here]
	for i in range(road.first, road.first + 20):
		line.append(world.points[i])
	var highest := 0.0
	var where := 0.0
	var before := NAN
	var covered := 0.0
	for k in line.size() - 1:
		var count := ceili(line[k].distance_to(line[k + 1]) / 0.5)
		for j in count:
			var y := _ground(line[k].lerp(line[k + 1], float(j) / count))
			if is_finite(before) and not absf(y - before) <= highest:
				highest = absf(y - before) if is_finite(y) else INF
				where = covered
			before = y
			covered += 0.5
	verify("from the route to the side road, the ground never jumps by more than %.2f m (%.0f m after the junction)" % [highest, where], highest < HIGHEST_STEP)


func _ground(p: Vector3) -> float:
	var top: Vector3 = p - world.offset + Vector3.UP * 6.0
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 20.0, 1))
	return hit.position.y if hit else NAN


# ------------------------------------------------------------------ what is said of it

func _check_dashboard() -> void:
	await _at(4.0)
	var place: Dictionary = player.place()
	verify("the dashboard counts from the Lautaret: km %.2f of %.1f, %s in %.1f km" % [place.km, place.total, place.next_village, place.remaining],
		absf(place.km - 4.0) < 0.1 and absf(place.total - 8.88) < 0.1 and place.next_village == "Col du Galibier" and absf(place.remaining - 4.56) < 0.15)
	verify("the weather is that of the Lautaret (km %.1f), the filling station that of the route" % player.route_km(),
		absf(player.route_km() - 88.2) < 0.2 and world.players[0].fuel.stations.upcoming().km > 10.0)
	world.placement.change_village(1)
	await wait_for_scenery()
	verify("the next place is the pass: km %.2f" % player.road_km(), absf(player.road_km() - 8.56) < 0.1 and player.road() == road)
	world.placement.change_village(-1)
	await wait_for_scenery()
	verify("the one before is the start of the road, then the route", player.road_km() < 0.3 or not player.road().is_branch())


func _check_map() -> void:
	world.menu.open("map")
	var map: Control = world.menu.map
	map.view.jump_to(Vector2(world.points[road.first + 600].x, world.points[road.first + 600].z), 0.5)
	map._choose(world.network.nearest(world.points[road.first + 600], 50.0, true, Vector3.ZERO))
	verify("on the map: %s, %s, %s" % [map.choice.title(), map.choice.detail(), map.choice.direction()],
		map.choice.title().contains("D 902") and map.choice.detail().contains("3.6") and map.choice.direction().contains("Col du "))
	world.menu.close()


# ------------------------------------------------------------------ winter

func _gate() -> StaticBody3D:
	return world.snow_gates._gates[road]


func _close_for_the_winter() -> void:
	await _at(-27.0)  # on the route, before the pass
	await steps(80)
	verify("in summer, the road is open", _gate().collision_layer == 0 and not _gate().visible)
	settings.adjust("season", WINTER)
	await steps(80)
	verify("in winter, a barrier stands at its start", _gate().collision_layer != 0 and _gate().visible and world.snow_gates.is_shut(road))
	await _at(3.0)
	await steps(80)
	verify("but someone who starts up there finds it open", _gate().collision_layer == 0 and not _gate().visible)
	await _at(0.04)
	await steps(80)
	verify("it does not come down on a car that leaves the pass", _gate().collision_layer == 0 and world.snow_gates.is_shut(road))
	await _at(0.015)
	await steps(80)
	verify("but closes behind it", _gate().collision_layer != 0)
	settings.adjust("season", SUMMER)
	await steps(80)


# ------------------------------------------------------------------ traffic

func _lanes_near(lane: int) -> Vector3:
	var traffic: Node = world.traffic
	return traffic.lanes.position_at(lane, traffic._turns._list[0].out_at)


## A car of the route that has decided to go up the pass.
func _turn_off() -> void:
	var traffic: Node = world.traffic
	var turn: RefCounted = traffic._turns._list[0]
	world.placement.set_down(world.placement.on_route(road.junction + 25))
	await wait_for_scenery()
	settings.adjust("traffic", 1)
	traffic.restart()
	await steps(4)
	for car in traffic.traffic_cars.duplicate():
		traffic._remove(car)
	traffic._create(turn.route_lane, turn.out_at - 90.0)
	var car: Node3D = traffic.traffic_cars[-1]
	car.turns_off = 1
	var fastest := 0.0
	var turned := false
	var jump := 0.0
	var before: Vector3 = car.global_position
	for i in 120 * 25:
		await physics_frame
		if not is_instance_valid(car):
			break
		jump = maxf(jump, car.global_position.distance_to(before))
		before = car.global_position
		if car.lane == turn.out_lane:
			turned = true
			fastest = maxf(fastest, car.v if car.s > 9.0 and car.s < 21.0 else 0.0)
			if car.s > 60.0:
				break
	verify("a car turns off towards the pass, at %.0f km/h in the bend, without a jump (%.2f m in a step at most)" % [fastest * 3.6, jump],
		turned and fastest < 8.0 and jump < 0.4 and is_instance_valid(car) and car.lane == turn.out_lane and car.s > 60.0)


## A car that comes down waits for those of the route, then joins them.
func _come_back() -> void:
	var traffic: Node = world.traffic
	var turn: RefCounted = traffic._turns._list[0]
	for car in traffic.traffic_cars.duplicate():
		traffic._remove(car)
	traffic._create(turn.back_lane, turn.stop_at - 45.0)
	var car: Node3D = traffic.traffic_cars[-1]
	traffic._create(turn.route_lane, turn.back_at - 95.0)
	var other: Node3D = traffic.traffic_cars[-1]
	other.turns_off = 0
	var first := 0.0  # place of the other when this one joins the route
	for i in 120 * 40:
		await physics_frame
		if not is_instance_valid(car) or not is_instance_valid(other):
			break
		if car.lane == turn.route_lane:
			first = other.s
			break
	verify("one that comes down gives way (the other is %.0f m further), then follows the route" % (first - turn.back_at), first > turn.back_at)
	settings.adjust("traffic", 0)
	traffic.restart()


# ------------------------------------------------------------------ race

func _race() -> void:
	settings._values.opponents = 3
	settings._values.race_traffic = false
	var course: Dictionary = world.race.courses.describe(KEY)
	verify("the race: %.1f km, %d m higher at the finish" % [course.km, course.climb],
		course.open and absf(course.km - 8.3) < 0.2 and absi(course.climb - 570) < 15)
	verify("custom races stay on the route", world.race.courses.places().all(func(place: Dictionary) -> bool: return place.point < road.first))
	world.menu.start_race(KEY)
	await wait_for_scenery()
	await happens_within(20.0, func() -> bool: return world.race.state == world.race.RACING)
	await seconds(14.0)
	var moving: Array = world.race.racers.filter(func(one: RefCounted) -> bool: return one.player == null and one.s > 60.0)
	verify("the opponents set off up the pass: %d" % moving.size(), moving.size() == 3 and world.race.opponents.restored == 0)
	world.race.put_away()
	await steps(5)


# ------------------------------------------------------------------ without its scenery

## Another game, which has downloaded the route but not the side road, then receives it.
func _do_without() -> void:
	world.queue_free()
	await frames(3)
	var packs: Node = root.get_node("Packs")
	packs.local = false
	for tile: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/route.json")).tiles:
		packs._tiles["%d_%d" % [tile[0], tile[1]]] = true
	open_world(88.0)
	player = world.players[0]
	player.car.keyboard = false
	await wait_for_scenery()
	verify("without its scenery, the road is not there",
		world.branches.find(KEY) == null and world.stretches.size() == 1 and world.traffic.lanes.points.size() == 2)
	var course: Dictionary = world.race.courses.describe(KEY)
	verify("and its race cannot be run", not course.open and world.race.courses.missing_branch(KEY) == KEY and absf(course.km - 8.3) < 0.2)
	world.menu.open("race")
	await frames(3)
	world.menu.close()
	var cell: Vector2i = world.scenery.cell_at(world.points[14696])
	var before: Node = world.scenery.tiles.get(cell)
	packs._in_use[KEY] = {}
	packs.mounted.emit(KEY)
	await wait_for_scenery()
	await steps(80)
	road = world.branches.find(KEY)
	verify("its pack arrives: the road is there at once", road != null and world.stretches.size() == 2 and world.traffic.lanes.points.size() == 4)
	verify("and the tiles around the junction are its own", world.scenery.tiles.get(cell) != before and world.scenery.installed[cell].signs != null)
	_check_ground()
