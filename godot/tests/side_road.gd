extends "res://tests/support/game_test.gd"
## A side road, "galibier" unless another one is named: how it joins the route, what the car is told there, the barrier of
## the winter, the traffic that turns off, the race, and the game without its scenery, then with it.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/side_road.gd [-- granon]

## What is expected. from: kilometre of the route where it starts; top: altitude of the pass, "before_end" points before the
## last one; on_map: road shown 3.6 km up; race: its length (km) and its climb (m).
const ROADS := {
	"galibier": {
		from = 88.18, length = 8.88, pass_at = 8.56, top = 2641.0, before_end = 53, pass_name = "Col du Galibier", on_map = "D 902",
		gate = 40.0, race = [8.3, 570],
	},
	"granon": {
		from = 110.1, length = 11.68, pass_at = 11.68, top = 2404.0, before_end = 1, pass_name = "Col du Granon", on_map = "D 234",
		gate = 5730.0, race = [11.1, 1035],
	},
}
const HIGHEST_STEP := 0.12  ## of the ground, from one place to the next one, 50 cm further (m)
const WINTER := 2
const SUMMER := 0

var key := argument(0, "galibier")
var expected: Dictionary = ROADS[key]
var road: RefCounted  ## a Stretch
var player: Node
var start := 0.0  ## kilometre at which the side road starts, after those of the route


func run() -> void:
	open_world(expected.from - 0.08)
	player = world.players[0]
	player.car.keyboard = false
	road = world.branches.find(key)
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
	var top: float = world.points[road.last - expected.before_end].y
	verify("steepest slope %.0f %%, %.0f m at the top" % [steepest * 100.0, top], steepest < 0.16 and absf(top - expected.top) < 4.0)


## Along the lane of the cars that turn off, the asphalt goes up and down without a step.
func _check_ground() -> void:
	var line: PackedVector3Array = world.traffic.lanes.points[_turn().out_lane].slice(0, 32)
	var highest := 0.0
	var where := 0.0
	var before := line[0].y
	var covered := 0.0
	for k in line.size() - 1:
		var count := ceili(line[k].distance_to(line[k + 1]) / 0.5)
		for j in count:
			var y := _ground(line[k].lerp(line[k + 1], float(j) / count))
			if not absf(y - before) <= highest:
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
	verify("the dashboard counts from the junction: km %.2f of %.1f, %s in %.1f km" % [place.km, place.total, place.next_village, place.remaining],
		absf(place.km - 4.0) < 0.1 and absf(place.total - expected.length) < 0.1 and place.next_village == expected.pass_name
		and absf(place.remaining - (expected.pass_at - 4.0)) < 0.15)
	verify("the weather is that of the junction (km %.1f), the filling station that of the route" % player.route_km(),
		absf(player.route_km() - expected.from) < 0.2 and world.players[0].fuel.stations.upcoming().km > 0.0)
	world.placement.change_village(1)
	await wait_for_scenery()
	verify("the next place is the pass: km %.2f" % player.road_km(), absf(player.road_km() - expected.pass_at) < 0.1 and player.road() == road)
	world.placement.change_village(-1)
	await wait_for_scenery()
	verify("the one before is the start of the road, then the route", player.road_km() < 0.3 or not player.road().is_branch())


func _check_map() -> void:
	world.menu.open("map")
	var map: Control = world.menu.map
	map.view.jump_to(Vector2(world.points[road.first + 600].x, world.points[road.first + 600].z), 0.5)
	map._choose(world.network.nearest(world.points[road.first + 600], 50.0, true, Vector3.ZERO))
	verify("on the map: %s, %s, %s" % [map.choice.title(), map.choice.detail(), map.choice.direction()],
		map.choice.title().contains(expected.on_map) and map.choice.detail().contains("3.6") and map.choice.direction().contains("Col du "))
	world.menu.close()


# ------------------------------------------------------------------ winter

func _gate() -> StaticBody3D:
	return world.snow_gates._gates[road]


func _close_for_the_winter() -> void:
	world.placement.go_to(expected.from - 27.0)
	await wait_for_scenery()
	await steps(80)
	verify("in summer, the road is open", _gate().collision_layer == 0 and not _gate().visible)
	settings.adjust("season", WINTER)
	await steps(80)
	verify("in winter, a barrier shuts it", _gate().collision_layer != 0 and _gate().visible and world.snow_gates.is_shut(road))
	await _at(expected.gate / 1000.0 + 1.0)
	await steps(80)
	verify("but someone who starts up there finds it open", _gate().collision_layer == 0 and not _gate().visible)
	await _at(expected.gate / 1000.0)
	await steps(80)
	verify("it does not come down on a car that leaves the pass", _gate().collision_layer == 0 and world.snow_gates.is_shut(road))
	await _at(expected.gate / 1000.0 - 0.025)
	await steps(80)
	verify("but closes behind it", _gate().collision_layer != 0)
	settings.adjust("season", SUMMER)
	await steps(80)


# ------------------------------------------------------------------ traffic

## Where the traffic leaves the route for this road, and comes back.
func _turn() -> RefCounted:
	return world.traffic._turns._list.filter(func(one: RefCounted) -> bool: return one.stretch == road)[0]


## A car of the route that has decided to go up the pass.
func _turn_off() -> void:
	var traffic: Node = world.traffic
	var turn := _turn()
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
	var turn := _turn()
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
	var course: Dictionary = world.race.courses.describe(key)
	verify("the race: %.1f km, %d m higher at the finish" % [course.km, course.climb],
		course.open and absf(course.km - expected.race[0]) < 0.2 and absi(course.climb - expected.race[1]) < 15)
	verify("custom races stay on the route", world.race.courses.places().all(func(place: Dictionary) -> bool: return place.point < road.first))
	world.menu.start_race(key)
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
	open_world(expected.from - 0.18)
	player = world.players[0]
	player.car.keyboard = false
	await wait_for_scenery()
	verify("without its scenery, the road is not there",
		world.branches.find(key) == null and world.stretches.size() == 1 and world.traffic.lanes.points.size() == 2)
	var course: Dictionary = world.race.courses.describe(key)
	verify("and its race cannot be run", not course.open and world.race.courses.missing_branch(key) == key and absf(course.km - expected.race[0]) < 0.2)
	world.menu.open("race")
	await frames(3)
	world.menu.close()
	var cell: Vector2i = world.scenery.cell_at(world.points[roundi(expected.from * 1000.0 / float(world.route.step))])
	var before: Node = world.scenery.tiles.get(cell)
	packs._in_use[key] = {}
	packs.mounted.emit(key)
	await steps(20)  # the tiles that change are asked for
	await wait_for_scenery()
	await steps(80)
	road = world.branches.find(key)
	verify("its pack arrives: the road is there at once", road != null and world.stretches.size() == 2 and world.traffic.lanes.points.size() == 4)
	verify("and the tiles around the junction are its own", world.scenery.tiles.get(cell) != before and world.scenery.installed[cell].signs != null)
	_check_ground()
