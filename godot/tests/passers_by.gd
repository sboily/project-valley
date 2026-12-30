extends "res://tests/support/game_test.gd"
## The people in the streets: how many they are, where they walk, what they wear and what they carry.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=2 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/passers_by.gd

const PLACES := {"Le Monêtier" = 101.3, "Chantemerle" = 109.72}  ## km
const OLD_TOWN := 3
const FEW := 12
const DURATION := 12.0  ## at each place (s)
const FEET := 0.12  ## at most, above or below the ground (m)
const NEAR := 40.0  ## the height of their feet is looked at up to there (m)
const STRIDE := 0.35  ## between two pictures (m)
const NOT_BEFORE := 120.0  ## nobody appears closer than this (m)
const SNOW_LINE := 2  ## number of the setting
const WINTER := 2

var people: Node3D
var _feet_seen := 0


func run() -> void:
	open_world(PLACES["Le Monêtier"])
	world.car.keyboard = false
	people = world.passers_by
	verify("there are pavements (%d) to walk on" % people.ways.ways.size(), people.ways.ways.size() > 1000)
	_check_the_hours()
	for place: String in PLACES:
		world.placement.go_to(PLACES[place])
		await wait_for_scenery()
		await _watch(place)
	await _go_to_the_old_town()
	await _watch("Briançon")
	world.car.freeze = false
	verify("their feet have been looked at %d times" % _feet_seen, _feet_seen > 100)
	world.placement.go_to(PLACES["Le Monêtier"])
	await wait_for_scenery()
	await _check_the_rain()
	await _check_the_winter()
	await _check_the_setting()
	await _check_an_old_scenery()


func _check_the_hours() -> void:
	var usual: float = world.day_cycle.hour
	var share := {}
	for hour: float in [3.0, 8.0, 11.0, 17.0, 23.0]:
		world.day_cycle.hour = hour
		share[hour] = people.crowd()
	world.day_cycle.hour = usual
	verify("the streets are full at 11:00 and empty at 3:00", share[11.0] > 0.95 and share[17.0] > 0.95 and share[3.0] < 0.05)
	verify("they fill up in the morning and empty in the evening", share[8.0] > 0.2 and share[8.0] < 0.8 and share[23.0] < 0.2)


## In the middle of its longest street, on foot as it were: the route does not go there.
func _go_to_the_old_town() -> void:
	var longest: RefCounted = null
	for way: RefCounted in people.ways.ways:
		if way.liveliness == OLD_TOWN and (longest == null or way.length > longest.length):
			longest = way
	var middle: Vector3 = longest.place(longest.length / 2.0)
	world.placement.set_around(middle, func() -> void: world.car.global_position = middle - world.offset + Vector3.UP)
	await wait_for_scenery()
	world.car.freeze = true  # the street is steep


func _watch(place: String) -> void:
	people._random.seed = 3
	people.restart()
	await seconds(3.0)  # those who had to make way for the car come back
	verify("%s: %d people" % [place, people.people.size()], people.people.size() >= FEW)
	var before := {}
	for person: Node3D in people.people:
		before[person] = person.position
	var walked := {}
	var jumps := 0
	var too_near := 0
	var seen := 0
	var aside := 0
	var farthest := 0.0
	var badly_set := 0
	var looked_at := 0
	for i in int(DURATION * 60.0):
		await process_frame
		for person: Node3D in people.people:
			if not before.has(person):
				too_near += int(person.position.distance_to(world.camera.global_position) < NOT_BEFORE)
			else:
				var step: float = person.position.distance_to(before[person])
				jumps += int(step > STRIDE)
				walked[person] = walked.get(person, 0.0) + step
			before[person] = person.position
			var off := _off_the_way(person)
			seen += 1
			aside += int(off > 0.25)
			farthest = maxf(farthest, off)
			if i % 60 == 0 and person.position.distance_to(world.camera.global_position) < NEAR:
				looked_at += 1
				badly_set += int(not _stands_on_the_ground(person))
	verify("%s: nobody jumps (%d) nor appears under one's nose (%d)" % [place, jumps, too_near], jumps == 0 and too_near == 0)
	verify("%s: they stay on the pavement, but for corners cut short (%.2f m, %d times out of %d)" % [place, farthest, aside, seen],
			farthest < 0.6 and aside <= seen / 200)
	verify("%s: their feet are on the ground (%d times out of %d not)" % [place, badly_set, looked_at], badly_set <= looked_at / 25)
	_feet_seen += looked_at
	var strollers := walked.values().filter(func(d: float) -> bool: return d > DURATION * 0.7).size()
	verify("%s: %d people walk" % [place, strollers], strollers > people.people.size() / 3)


## How far someone is beyond the edge of their way (m). Two friends in a narrow place walk one behind the other.
func _off_the_way(person: Node3D) -> float:
	var p: Vector3 = person.position + world.offset
	var shortest := INF
	for way: RefCounted in people.ways.around(p, 1.0):
		for k in way.points.size() - 1:
			var on_line := Geometry3D.get_closest_point_to_segment(p, way.points[k], way.points[k + 1])
			var gap := Vector2(p.x - on_line.x, p.z - on_line.z).length()
			shortest = minf(shortest, gap - maxf(way.room[k], way.room[k + 1]))
	return shortest


func _stands_on_the_ground(person: Node3D) -> bool:
	var feet := person.position
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.9, feet + Vector3.DOWN * 2.0, 1)
	var ground: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
	return not ground.is_empty() and absf(ground.position.y - feet.y) < FEET


func _check_the_rain() -> void:
	people.restart()
	await frames(20)
	var dry: int = people.people.size()
	var weather: RefCounted = load("res://src/weather/conditions.gd").from({deck = 1.0, rain = 0.5})
	world.weather.now = weather
	world.weather.set_process(false)
	people.restart()
	await frames(20)
	var covered: int = people.people.filter(func(person: Node3D) -> bool: return person.get_child_count() > 0).size()
	verify("in the rain, fewer people (%d instead of %d), all with an umbrella (%d)" % [people.people.size(), dry, covered],
			people.people.size() < dry and covered > 0 and covered == people.people.size())
	world.weather.set_process(true)


func _check_the_winter() -> void:
	settings.adjust("season", WINTER)
	people.restart()
	await frames(20)
	var warm: int = people.people.filter(func(person: Node3D) -> bool: return person.figure.warm).size()
	verify("in winter, everyone is dressed warmly (%d out of %d)" % [warm, people.people.size()], warm > 0 and warm == people.people.size())


func _check_the_setting() -> void:
	settings.adjust("passers_by", 0)
	people.restart()
	await frames(40)
	verify("no one at all if the player wants none", people.people.is_empty())
	settings.adjust("passers_by", 2)


func _check_an_old_scenery() -> void:
	people.ways = load("res://src/people/walkways.gd").new()
	people.restart()
	await frames(40)
	verify("a scenery older than the passers-by works without them", people.people.is_empty() and people.crossings_in_use().is_empty())
