extends "res://tests/support/game_test.gd"
## The ski runs of the valley of Serre Chevalier: they lie on the ground, their snow is groomed where they are, and the
## skiers, then the snow groomers, are there when they should.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/ski_runs.gd

const PLACE := 109.70  ## the last slope of Chantemerle is right next to the road there (km)
const LEAST := 150  ## routes
const LEAST_GUNS := 350
const AROUND := 800.0  ## where the scenery is detailed enough to look for the ground (m)
const APART := 1.3  ## at most, between a route and the ground of the scenery, which is simpler than the one surveyed (m)
const SHARE := 0.97  ## of the places that must be right
const DROP := 5.0  ## a route may climb a little at its end (m)
const SUMMER := 0
const WINTER := 2
const EDGE := 128  ## value of the edge of a run in the picture, see tools/workshop/ski_runs/picture.py

var runs: Node3D


func run() -> void:
	open_world(PLACE)
	world.car.keyboard = false
	runs = world.ski_runs
	settings.adjust("season", WINTER)
	await wait_for_scenery()
	verify("there are %d routes" % runs.routes.size(), runs.routes.size() >= LEAST)
	verify("there are %d snow guns" % runs.snow_guns.multimesh.instance_count, runs.snow_guns.multimesh.instance_count >= LEAST_GUNS)
	_check_the_routes()
	_check_the_ground()
	_check_the_groomed_snow()
	await _check_the_skiers()
	await _check_the_groomers()
	await _check_the_seasons()


func _check_the_routes() -> void:
	var downhill := _downhill()
	var falling := downhill.filter(func(route: Node3D) -> bool: return route.middle(0).y > route.middle(route.left.size() - 1).y - DROP)
	verify("%d of the %d ski runs go down" % [falling.size(), downhill.size()], falling.size() >= downhill.size() * SHARE)
	var lengths := downhill.map(func(route: Node3D) -> float: return route.length())
	verify("the longest one is %.1f km long" % (lengths.max() / 1000.0), lengths.max() > 3000.0)
	var levels := {}
	for route: Node3D in downhill:
		levels[route.usual_level()] = true
	verify("there are green, blue, red and black ones", levels.size() == 4)


func _check_the_ground() -> void:
	var measured := 0
	var right := 0
	for route: Node3D in runs.routes:
		for k in range(0, route.left.size(), 3):
			var p: Vector3 = route.global_transform * route.middle(k)
			if p.distance_to(world.car.global_position) < AROUND:
				var ground := _ground(p)
				if ground < INF:
					measured += 1
					right += int(absf(ground - p.y) < APART)
	verify("they lie on the ground (%d places of %d)" % [right, measured], measured > 100 and right > measured * SHARE)


func _check_the_groomed_snow() -> void:
	var described: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(runs.FILE))
	var picture: Image = load(runs.PICTURE).get_image()
	var frame: Array = described.frame
	var inside := 0
	var measured := 0
	for route: Node3D in runs.routes:
		for k in range(0, route.left.size(), 5):
			if route.groomed[k] > 0:
				var p: Vector3 = route.position + route.middle(k)
				var at := Vector2((p.x - frame[0]) / frame[2], (p.z - frame[1]) / frame[3]) * Vector2(picture.get_size())
				measured += 1
				inside += int(picture.get_pixelv(Vector2i(at)).r8 >= EDGE)
	verify("the snow is groomed on them (%d places of %d)" % [inside, measured], measured > 1000 and inside > measured * SHARE)


func _check_the_skiers() -> void:
	world.day_cycle.adjust(11.0)
	await frames(2)
	verify("there is a crowd at 11 on a fine day", runs.crowd > 0.8)
	verify("they also sit on the chairlifts", _on_the_chairs() == runs.crowd)
	var before: float = runs.clock
	await seconds(1.0)
	verify("they go down", absf(runs.clock - before - 1.0) < 0.1)
	var route: Node3D = _downhill()[0]
	var close_ups: Node3D = route.skiers.get_child(0)
	route.review(PackedVector3Array([route.position + route.middle(20) + Vector3.UP * 30.0]))
	verify("from close up, one sees them in detail", close_ups.visible)
	route.review(PackedVector3Array([route.position + Vector3.UP * 2000.0]))
	verify("from afar, one does not", not close_ups.visible)
	var fine: float = runs.crowd
	world.weather.now.rain = 0.8
	runs._process(0.0)
	verify("there are fewer when it snows", runs.crowd > 0.0 and runs.crowd < fine * 0.7)
	world.weather.now.storm = 1.0
	runs._process(0.0)
	verify("a storm sends them all home", runs.crowd == 0.0 and not route.skiers.visible)
	world.weather.now.rain = 0.0
	world.weather.now.storm = 0.0


func _check_the_groomers() -> void:
	verify("no snow groomer at 11", not runs.groomers.visible)
	world.day_cycle.adjust(19.0)
	await frames(2)
	verify("nobody skis at 19", runs.crowd == 0.0 and _on_the_chairs() == 0.0)
	var machines: Array = runs.groomers.machines
	verify("%d snow groomers are at work" % machines.size(), runs.groomers.visible and machines.size() >= 5)
	var places := machines.map(func(machine: Node3D) -> Vector3: return machine.position)
	await seconds(3.0)
	var moving := 0
	var on_a_run := 0
	for k in machines.size():
		moving += int(machines[k].position.distance_to(places[k]) > 4.0)
		on_a_run += int(runs.routes.any(func(route: Node3D) -> bool: return _between_borders(route, machines[k].position)))
	verify("they move (%d)" % moving, moving >= machines.size() - 2)  # one or two may be turning round
	verify("they stay on the runs (%d)" % on_a_run, on_a_run == machines.size())


func _check_the_seasons() -> void:
	verify("poles mark the edges in winter", runs.routes[0].poles.visible)
	settings.adjust("season", SUMMER)
	world.day_cycle.adjust(11.0)
	await frames(2)
	verify("in summer, neither skiers, nor poles, nor groomers",
		runs.crowd == 0.0 and not runs.routes[0].poles.visible and not runs.groomers.visible)
	verify("the snow guns stay", runs.snow_guns.visible)


func _downhill() -> Array:
	return runs.routes.filter(func(route: Node3D) -> bool: return route.kind != route.NORDIC)


func _on_the_chairs() -> float:
	world.ski_lifts._process(0.0)
	return world.ski_lifts._riders.get_shader_parameter("crowd")


func _between_borders(route: Node3D, place: Vector3) -> bool:
	for k in route.left.size():
		var middle: Vector3 = route.position + route.middle(k)
		if middle.distance_to(place) < maxf(route.left[k].distance_to(route.right[k]) / 2.0, route.pace):
			return true
	return false


func _ground(p: Vector3) -> float:
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 30.0,
		0xFFFFFFFF, [world.car.get_rid()]))
	return hit.position.y if hit else INF
