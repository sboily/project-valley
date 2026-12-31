extends "res://tests/support/game_test.gd"
## The ski lifts of the valley of Serre Chevalier: they stand on the ground, their cables clear it, one sees them from
## the road, and they run when they should.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/ski_lifts.gd

const LEAST := 45  ## lifts
const PLACE := 109.70  ## a gondola and a chairlift go up right next to the road there (km)
const NEARBY: Array[String] = ["Télécabine de Ratier", "Télésiège du Bletonet"]
const AROUND := 900.0  ## where the scenery is detailed enough to look for the ground (m)
const EYES := 1.3  ## above the road (m)
const BURIED := 0.6  ## at most, the ground of the scenery being simpler than the one that was surveyed (m)
const CLEARANCE := 4.5  ## under a cable, away from the stations (m)
const STATION := 30.0  ## half the length of the largest one, and some room (m)
const SUMMER := 0
const AUTUMN := 1
const WINTER := 2

var lifts: Node3D


func run() -> void:
	open_world(PLACE)
	world.car.keyboard = false
	lifts = world.ski_lifts
	verify("there are %d ski lifts" % lifts.count(), lifts.count() >= LEAST)
	await wait_for_scenery()
	for title in NEARBY:
		_check_the_line(title, _named(title))
	_check_the_colours()
	await _check_the_hours()
	await _check_the_seasons()


func _named(title: String) -> Node3D:
	return lifts.get_node(title.validate_node_name())


func _check_the_line(title: String, lift: Node3D) -> void:
	var lowest := INF
	var measured := 0
	var seen := 0
	var eye: Vector3 = world.car.global_position + Vector3.UP * EYES
	var ends: Array[Vector3] = [lift.global_transform * lift.points[0], lift.global_transform * lift.points[lift.points.size() / 2]]
	for k in range(0, lift.points.size(), 3):
		var p: Vector3 = lift.global_transform * lift.points[k]
		seen += int(_hit(eye, p).is_empty())
		if p.distance_to(eye) < AROUND and ends.all(func(end: Vector3) -> bool: return end.distance_to(p) > STATION):
			var ground := _hit(p, p + Vector3.DOWN * 200.0)
			if ground:
				measured += 1
				lowest = minf(lowest, p.y - ground.position.y)
	verify("%s: the cable stays %.1f m above the ground (%d places)" % [title, lowest, measured], measured > 20 and lowest > CLEARANCE)
	verify("%s: one sees it from the road" % title, seen > 10)
	var shafts: MultiMesh = lift.get_child(0).multimesh
	var standing := 0
	var looked_at := 0
	for k in shafts.instance_count:
		var foot: Transform3D = lift.global_transform * shafts.get_instance_transform(k)
		var top := foot * Vector3.UP
		if top.distance_to(eye) < AROUND:
			var ground := _hit(top, top + Vector3.DOWN * 200.0)
			looked_at += 1
			standing += int(not ground.is_empty() and ground.position.y > foot.origin.y - BURIED)
	verify("%s: its pylons stand on the ground (%d of %d)" % [title, standing, looked_at], looked_at > 1 and standing == looked_at)


## The gondola of Le Prorel, above Briançon, is white, and one sees it from the bottom of the valley.
func _check_the_colours() -> void:
	for title: String in ["Télécabine du Prorel", "Télécabine du Prorel 2"]:
		var cabins: MultiMeshInstance3D = _named(title).carriers
		var paint: Color = cabins.get_instance_shader_parameter("paint")
		verify("%s: its cabins are white, and drawn larger from afar" % title, paint.v > 0.9 and paint.s < 0.05 and cabins.get_instance_shader_parameter("from_afar").y > 3.0)


func _check_the_hours() -> void:
	settings.adjust("season", WINTER)
	world.day_cycle.adjust(11.0)
	var gondola := _named(NEARBY[0])
	verify("in winter, all the lifts run at 11", await happens_within(20.0, func() -> bool: return _running() == lifts.count()))
	var before: Vector3 = gondola.carrier_place(3)
	await seconds(2.0)
	var covered: float = gondola.carrier_place(3).distance_to(before)
	verify("a cabin covers %.1f m in two seconds, at %.1f m/s" % [covered, gondola.speed], absf(covered - gondola.speed * 2.0) < 1.5)
	var cable_car: Node3D = lifts.get_children().filter(func(lift: Node3D) -> bool: return lift.kind == "cable_car")[0]
	var whole: float = cable_car.points[0].distance_to(cable_car.points[cable_car.points.size() / 2])
	verify("one cabin of the cable car goes up while the other comes down", await happens_within(80.0, func() -> bool:
		return cable_car.carrier_place(0).distance_to(cable_car.carrier_place(1)) < whole * 0.8))
	world.day_cycle.adjust(20.0)
	verify("they have all stopped at 20", await happens_within(20.0, func() -> bool: return _running() == 0))
	verify("the cabins wait on the cable", gondola.carriers.visible)
	before = gondola.carrier_place(3)
	await seconds(1.0)
	verify("they do not move", gondola.carrier_place(3).is_equal_approx(before))


func _check_the_seasons() -> void:
	world.day_cycle.adjust(11.0)
	settings.adjust("season", SUMMER)
	verify("in summer, only a few run", await happens_within(20.0, func() -> bool: return _running() > 3 and _running() < 12))
	var hidden := lifts.get_children().filter(func(lift: Node3D) -> bool: return not lift.carriers.visible)
	verify("%d others have put their cabins, chairs or bars away" % hidden.size(), hidden.size() > 20)
	settings.adjust("season", AUTUMN)
	verify("in autumn, none does", await happens_within(20.0, func() -> bool: return _running() == 0))
	settings.adjust("season", WINTER)
	await happens_within(20.0, func() -> bool: return _running() == lifts.count())
	world.weather.now.storm = 1.0
	lifts._process(20.0)
	verify("a storm stops them", _running() == 0)


func _running() -> int:
	return lifts.get_children().filter(func(lift: Node3D) -> bool: return lift.running > 0.0).size()


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [world.car.get_rid()]))
