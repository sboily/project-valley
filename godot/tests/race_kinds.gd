extends "res://tests/support/game_test.gd"
## The two kinds of race with checkpoints. Elimination: the grid of 24 cars, the last ones out at each checkpoint, the
## final, and what happens to a player who is out. Against the clock: the time that each checkpoint gives, what is left
## being kept, and what happens when it runs out. Then where the checkpoints of every race stand.
## GAME_TEST=1 PART=elimination Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot
## --script res://tests/race_kinds.gd [-- FOLDER: screenshots, with a window]
## PART=elimination, out, clock, two (players, against the clock) or places.

const PACE := 0.9  ## share of the grip used by a player's autopilot
const CARS := 24

var race: Node
var menu: Node


func run() -> void:
	folder = picture_folder()
	settings._values.merge({race_kind = 1, race_cars = CARS, race_cars_out = 4, level = 1}, true)
	open_world(98.0)
	race = world.race
	menu = world.menu
	await frames(5)
	await wait_for_scenery()
	match OS.get_environment("PART"):
		"out":
			await _go_out()
		"clock":
			await _race_against_the_clock()
		"two":
			await _race_together()
		"places":
			_check_the_plans()
			_check_the_checkpoints()
			_check_the_names()
		_:
			await _race_to_the_final()


# ------------------------------------------------------------------ helpers

func _racer(seat := 0) -> Variant:
	return race.racer(world.players[seat])


func _start(kind: int) -> void:
	settings.adjust("race_kind", kind)
	menu.start_race("monetier", true)
	await frames(3)
	await wait_for_scenery()


func _green_light() -> void:
	verify("the start is given", await happens_within(12.0, func() -> bool: return race.state == race.RACING))


## The autopilot takes the wheel of this player's car.
func _hand_over(seat := 0) -> void:
	var racer: Variant = _racer(seat)
	racer.alone = true
	racer.driver.share = PACE
	racer.driver.wanted_shift = 0.0
	racer.car.driver = racer.driver
	racer.car.keyboard = false


## Moves a player along the road without driving, in jumps too short to count as a shortcut.
func _advance(seat: int, distance: float) -> void:
	while _racer(seat).s < distance - 1.0 and not _racer(seat).is_done():
		race._reposition(_racer(seat), minf(_racer(seat).s + 300.0, distance), 20.0)
		await frames(3)
	await wait_for_ground()


func _out() -> Array:
	return race.racers.filter(func(one: Variant) -> bool: return one.out)


func _until_results(longest: float) -> bool:
	return await happens_within(longest, func() -> bool: return menu.is_open and menu.page_name == "results")


# ------------------------------------------------------------------ elimination

func _race_to_the_final() -> void:
	await _choose_in_the_menu()
	await _start(1)
	_check_the_grid()
	await photo("elimination_grid")
	await _green_light()
	_hand_over()
	await happens_within(20.0, func() -> bool: return race.stopwatch > 6.0)
	_check_the_crowd()
	await photo("elimination_start")
	for gate in race.rules.gates.size():
		await _pass_a_checkpoint(gate)
	verify("four are left for the final", race.racers.size() - _out().size() == 4)
	await _advance(0, race.length - 60.0)
	verify("the player wins", await happens_within(30.0, _racer().has_finished) and _racer().rank == 1)
	await photo("elimination_won")
	verify("the results are shown", await _until_results(12.0))
	await photo("elimination_results")
	verify("10 points, and a best time of its own",
		race.gains["Player 1"] == 10 and settings.records["monetier+elimination"]["Player 1"][0] == _racer().time and not settings.records.has("monetier"))
	menu.show_page("standings")
	await photo("standings_of_many")
	verify("%d drivers in the standings, in two halves" % settings.points.size(),
		settings.points.size() == CARS and menu.page.find_children("*", "ResultsTable", true, false).size() == 2)


func _choose_in_the_menu() -> void:
	settings.adjust("race_id", "monetier")
	menu.open("pause")
	menu.show_page("race")
	var shown := func(key: String) -> bool: return menu.page.find_child("choice_" + key, true, false).is_visible_in_tree()
	verify("elimination: the number of cars, no number of opponents", shown.call("race_cars") and shown.call("race_cars_out") and not shown.call("opponents"))
	await photo("choose_elimination")
	print("    ", menu.page.find_child("detail", true, false).text)
	settings.adjust("race_kind", 2)
	await frames(2)
	verify("against the clock: a difficulty, no opponents",
		shown.call("difficulty") and not shown.call("race_cars") and not shown.call("opponents") and not shown.call("opponents_pace"))
	await photo("choose_clock")
	print("    ", menu.page.find_child("detail", true, false).text)
	settings.adjust("race_kind", 0)
	await frames(2)
	verify("the usual race: as before", shown.call("opponents") and not shown.call("race_cars") and not shown.call("difficulty"))
	menu.close()


func _check_the_grid() -> void:
	verify("%d cars on the grid, player 1 in place %d" % [race.racers.size(), _racer().rank], race.racers.size() == CARS and _racer().rank == 16)
	var names := {}
	for one: Variant in race.racers:
		names[one.name] = true
	verify("each one has a name of their own", names.size() == CARS)
	var closest := INF
	for k in range(1, CARS):
		var a: Variant = race.racers[k - 1]
		var b: Variant = race.racers[k]
		closest = minf(closest, a.s - b.s - a.car.half_size.y - b.car.half_size.y)
		if absf(b.driver.n) + b.car.half_size.x > world.road_path.half_width(b.driver.u) + 0.3:
			verify("%s stands on the road" % b.name, false)
	verify("nobody touches the car in front (%.1f m)" % closest, closest > 0.3)


func _check_the_crowd() -> void:
	var opponents: Array = race.racers.filter(func(one: Variant) -> bool: return one.is_opponent())
	var real: Array = opponents.filter(func(one: Variant) -> bool: return not one.gliding)
	verify("%d opponents have a real car" % real.size(), real.size() >= 5 and real.size() <= 9)
	var furthest: float = real.map(func(one: Variant) -> float: return one.distance).max()
	verify("everyone is driving", opponents.all(func(one: Variant) -> bool: return one.driver.v > 3.0))
	verify("the others are further away (%.0f m)" % furthest, opponents.all(func(one: Variant) -> bool: return not one.gliding or one.distance > 15.0))


## The player keeps up with the best; the last four go out.
func _pass_a_checkpoint(gate: int) -> void:
	var rules: Variant = race.rules
	var before := _out().size()
	var first := func() -> float: return race.racers[0 if race.racers[0] != _racer() else 1].s
	await happens_within(60.0, func() -> bool: return first.call() > rules.gates[gate] - 40.0)
	await _advance(0, rules.gates[gate] - 20.0)
	verify("checkpoint %d closes" % (gate + 1), await happens_within(60.0, func() -> bool: return _out().size() > before))
	await photo("elimination_checkpoint_%d" % (gate + 1))
	var racing: int = race.racers.size() - _out().size()
	verify("%d go on, those who were too late are out" % racing,
		racing == rules.places[gate] and not _racer().out and _out().all(func(one: Variant) -> bool: return one.gates <= gate and one.rank > racing))


## An opponent who is out leaves the road once nobody can see them go, even one without a real car, in a crowd.
func _check_who_vanishes() -> void:
	var one: Variant = _out().filter(func(x: Variant) -> bool: return x != _racer())[0]
	var before: Array = [one.gliding, one.distance]
	one.gliding = true
	one.gone = false
	one.car.show()
	one.distance = 60.0
	race.opponents.retire(one)
	verify("an opponent who is out does not vanish in front of the player", one.car.visible and not one.gone)
	one.distance = 400.0
	race.opponents.retire(one)
	verify("but further away", one.gone and not one.car.visible)
	one.gliding = before[0]
	one.distance = before[1]


## Player 1 stays behind: out at the first checkpoint, then the results, without waiting for the end.
func _go_out() -> void:
	await _start(1)
	await _green_light()
	race._reposition(_racer(), -200.0, 0.0)
	var last := await happens_within(5.0, func() -> bool: return _racer().rank == CARS)
	verify("the last place is not enough for the next checkpoint", last and not race.rules.is_safe(_racer()))
	await photo("elimination_last")
	verify("the player is out", await happens_within(60.0, func() -> bool: return _racer().out))
	verify("out, last, and told so: %s, %s" % _racer().news, _racer().rank == CARS and _racer().news[0] != "" and not _racer().car.keyboard)
	await photo("elimination_out")
	_check_who_vanishes()
	verify("the results come without waiting for the others", await _until_results(8.0))
	await photo("elimination_out_results")
	verify("no best time, one point", not settings.records.has("monetier+elimination") and race.gains["Player 1"] == 1)
	verify("still racing: no time for the others", race.racers.all(func(one: Variant) -> bool: return one.time < 0.0))
	menu.quit_race()
	await frames(5)
	verify("driving goes on", not race.active() and world.car.keyboard and world.cars().size() == 1)


# ------------------------------------------------------------------ against the clock

func _race_against_the_clock() -> void:
	await _start(2)
	var one: Variant = _racer()
	var rules: Variant = race.rules
	verify("alone on the road, %d checkpoints" % rules.gates.size(), race.racers.size() == 1 and rules.gates.size() == 4)
	await photo("clock_grid")
	await _green_light()
	var given: float = rules.left(one)
	verify("the clock is running: %.1f s" % given, given > 10.0 and given < 60.0)
	await seconds(3.0)
	var spent: float = given - rules.left(one)
	verify("it goes down with the time (%.1f s)" % spent, absf(spent - 3.0) < 0.2)
	await _advance(0, rules.gates[0] - 45.0)
	await photo("clock_gantry")
	await _advance(0, rules.gates[0] - 5.0)
	var before: float = rules.left(one)
	race._reposition(one, rules.gates[0] + 2.0, 10.0)
	await frames(3)
	verify("a checkpoint gives time on top of what was left: %s, %.1f s" % [one.news[0], rules.left(one)],
		one.gates == 1 and rules.left(one) > before + 8.0 and one.news[0].begins_with("+"))
	await photo("clock_checkpoint")
	await _finish_in_time(one, rules)
	await _run_out_of_time()


func _finish_in_time(one: Variant, rules: Variant) -> void:
	await _advance(0, race.length - 120.0)
	verify("all the checkpoints are passed", one.gates == rules.gates.size())
	_hand_over()
	verify("the finish is reached in time", await happens_within(20.0, one.has_finished))
	var left: float = rules.left(one)
	await seconds(1.0)
	verify("the clock has stopped at %.1f s" % left, left > 0.0 and rules.left(one) == left)
	await photo("clock_finished")
	verify("the results are shown", await _until_results(8.0))
	await photo("clock_results")
	verify("a best time of its own, and no points", settings.records["monetier+clock"]["Player 1"][0] == one.time and settings.points.is_empty())


func _run_out_of_time() -> void:
	await _start(2)
	await _green_light()
	var limit: float = race.rules.left(_racer())
	race.stopwatch = limit - 3.0
	await seconds(1.0)
	await photo("clock_hurry")
	verify("the time runs out", await happens_within(5.0, func() -> bool: return _racer().out) and absf(race.stopwatch - limit) < 0.1)
	await photo("clock_out")
	print("    ", " / ".join(_racer().news))
	verify("the results are shown", await _until_results(8.0))
	await photo("clock_out_results")


## The road that player 2 does not drive gives them no time, and is counted.
func _bring_player_2_closer() -> void:
	var second: Variant = _racer(1)
	await _advance(0, race.rules.gates[1] + 40.0)
	var left: float = race.rules.left(second)
	var from: float = second.s
	race.bring_closer()
	await frames(2)
	var drive: float = race.rules._closing[second][1] - race.rules._closing[second][0]
	verify("player 2 is brought closer: %.0f m further, past %d checkpoints" % [second.s - from, second.gates], second.s > from + 500.0 and second.gates == 2)
	verify("their clock goes from %.1f to %.1f s, with %.1f s more to their time" % [left, race.rules.left(second), second.late],
		race.rules.left(second) >= left - 0.1 and race.rules.left(second) < left + drive and second.late > 5.0)


## The first to run out of time stops; the other one goes on.
func _race_together() -> void:
	settings._values.race_kind = 2
	world.play_together(true)
	await frames(2)
	await _start(2)
	await _green_light()
	await _bring_player_2_closer()
	await _start(2)
	await _green_light()
	var limit: float = minf(race.rules.left(_racer(0)), race.rules.left(_racer(1)))
	await _advance(1, race.rules.gates[0] + 10.0)
	race.stopwatch = limit - 1.0
	verify("player 1 runs out of time", await happens_within(3.0, func() -> bool: return _racer(0).out))
	await photo("clock_two")
	verify("player 2 goes on, and nobody is called back", race.state == race.RACING and not _racer(1).out and not race.to_watch())
	await _advance(1, race.length - 120.0)
	_hand_over(1)
	verify("player 2 finishes", await happens_within(20.0, _racer(1).has_finished))
	verify("the results are shown, player 2 first", await _until_results(8.0) and race.racers[0] == _racer(1))
	await photo("clock_results_two")
	settings.adjust("race_kind", 1)
	menu.start_race("monetier", true)
	await frames(3)
	await wait_for_scenery()
	verify("elimination with two players: %d cars" % race.racers.size(), race.racers.size() == CARS and _racer(1).rank == _racer(0).rank + 1)


# ------------------------------------------------------------------ plans and places

func _check_the_plans() -> void:
	var elimination: GDScript = load("res://src/race/elimination.gd")
	for cars: int in elimination.CARS:
		for out: int in elimination.CARS_OUT:
			for length: float in [1500.0, 3200.0, 10000.0, 114000.0]:
				var places: Array = elimination.plan(cars, out, length)
				var falling := range(1, places.size()).all(func(k: int) -> bool: return places[k] < places[k - 1])
				if not falling or places[0] >= cars or places[-1] != elimination.FINALISTS:
					verify("%d cars, %d out, %.0f m: %s" % [cars, out, length, places], false)
	verify("24 cars, 4 out at each checkpoint: 20, 16, 12, 8, 4", elimination.plan(24, 4, 10000.0) == [20, 16, 12, 8, 4])
	verify("on a very short road, more are out at once", elimination.plan(24, 4, 1500.0) == [14, 4] and elimination.plan(20, 2, 3200.0) == [17, 14, 10, 7, 4])


## In every race: in order, apart, on the road of the race, out of the tunnels. And more time for an easier level.
func _check_the_checkpoints() -> void:
	for course: Dictionary in load("res://src/race/courses.gd").RACES:
		if course.key == "custom" or not race.courses.describe(course.key).open:
			continue
		race.spec = race.courses.describe(course.key)
		race.direction = signf(race.spec.to - race.spec.from)
		race.length = race.spec.km * 1000.0
		race._start_point = race.spec.from * 1000.0 / world.road_path.spacing
		for kind in [1, 2]:
			settings._values.race_kind = kind
			var rules: Variant = load("res://src/race/race_rules.gd").chosen(race)
			rules.prepare()
			_check_the_places(rules)
		_check_the_times()


func _check_the_places(rules: Variant) -> void:
	var marks: Array = [0.0] + rules.gates + [race.length]
	var shortest := INF
	for k in range(1, marks.size()):
		shortest = minf(shortest, marks[k] - marks[k - 1])
	var hidden: Array = rules.gates.filter(func(s: float) -> bool: return world.tunnels.depth(world.road_path.point_at(race.point(s), 0.0)) > 0.0)
	var where: Vector2i = world.road_path.road_at(race.point(0.0))
	var away: Array = rules.gates.filter(func(s: float) -> bool: return world.road_path.road_at(race.point(s)) != where)
	verify("%s, %d checkpoints, %.0f m apart at least" % [race.spec.name, rules.gates.size(), shortest],
		shortest > 300.0 and hidden.is_empty() and away.is_empty() and rules.gates.size() <= 15)


func _check_the_times() -> void:
	var levels: Array = load("res://src/race/opponents.gd").LEVELS
	var marks: Array[float] = [race.length * 0.5, race.length]
	var driver: Variant = load("res://src/road/driver.gd").new(world, world.car, race.direction)
	var times: Array = levels.map(func(level: Dictionary) -> float:
		return load("res://src/race/lap_time.gd").new(world, world.car, level).at(marks, race.point(0.0), driver)[1])
	var averages: Array = times.map(func(t: float) -> String: return "%.0f" % (race.length / t * 3.6))
	verify("average pace of each level: %s km/h" % ", ".join(averages),
		times[0] > times[1] and times[1] > times[2] and times[2] > times[3] and race.length / times[0] > 12.0 and race.length / times[3] < 60.0)


func _check_the_names() -> void:
	verify("a best time is told apart by the kind of race: %s" % race.courses.recorded("monetier+elimination").get("name", "?"),
		race.courses.recorded("monetier+clock").name != race.courses.recorded("monetier").name)
	verify("one that no longer means anything", race.courses.recorded("monetier+moon").is_empty() and race.courses.recorded("moon+clock").is_empty())
