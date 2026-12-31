extends "res://tests/support/game_test.gd"
## A race from the menu to the results: choice, grid, start, display, wrong way, back on the road, pause, result,
## points, giving up; then with two players: whoever is behind brought back next to the other, one finishing before the
## other.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/race_menu.gd [--
## FOLDER: screenshots, with a window]
## Only one part: PART=alone or PART=two.

const PACE := 0.5  ## share of the grip used by a player's autopilot

var race: Node
var menu: Node
var car: Variant  ## player 1's


func run() -> void:
	folder = picture_folder()
	settings._values.custom_from = "La Grave"
	settings._values.custom_to = "Villar-d'Arêne"
	open_world(98.0)
	race = world.race
	menu = world.menu
	car = world.car
	await frames(5)
	await wait_for_scenery()
	var part := OS.get_environment("PART")
	if part != "two":
		await _race_alone()
	if part != "alone":
		await _race_with_two_players()


func _race_alone() -> void:
	await _open_the_standings()
	await _choose_with_the_keyboard()
	await _choose_the_villages()
	await _line_up_on_the_grid()
	await _wait_for_the_green_light()
	await _drive_the_first_metres()
	await _pause_the_race()
	await _drive_the_wrong_way()
	await _take_a_shortcut()
	await _finish()
	_check_the_points()
	await _start_again_then_give_up()


func _race_with_two_players() -> void:
	await _line_up_two_players()
	await _assist_player_2()
	await _bring_player_1_closer()
	await _finish_one_after_the_other()
	menu.quit_race()
	await frames(5)
	world.play_together(false)
	await frames(10)
	verify("back to one player", world.cars().size() == 1)


# ------------------------------------------------------------------ helpers

## A button of the open page, by its name in the scene.
func _button(title: String) -> Button:
	return menu.page.find_child(title, true, false)


func _racer(seat := 0) -> Variant:
	return race.racer(world.players[seat])


## Moves a player along the road of the race without driving (in small jumps, so that it does not count as a shortcut).
func _advance(seat: int, distance: float) -> void:
	var racer: Variant = _racer(seat)
	while racer.s < distance - 1.0:
		race._reposition(racer, minf(racer.s + 300.0, distance), 0.0)
		await frames(3)
	await wait_for_scenery()


## The autopilot takes the wheel of this player's car.
func _hand_over(seat: int) -> void:
	var racer: Variant = _racer(seat)
	racer.alone = true
	racer.driver.share = PACE
	racer.driver.wanted_shift = 0.0
	racer.car.driver = racer.driver
	racer.car.keyboard = false


func _take_back(seat: int) -> void:
	var racer: Variant = _racer(seat)
	racer.alone = false
	racer.car.keyboard = true
	racer.car.driver = null
	racer.car.hold_still()


func _until_stopwatch(time: float) -> void:
	await happens_within(40.0, func() -> bool: return race.stopwatch > time)


func _until_racing(longest: float) -> bool:
	return await happens_within(longest, func() -> bool: return race.state == race.RACING)


func _until_results(longest: float) -> bool:
	return await happens_within(longest, func() -> bool: return menu.is_open and menu.page_name == "results")


# ------------------------------------------------------------------ in the menu

func _open_the_standings() -> void:
	menu.at_home = true
	menu.open("pause")
	await photo("home")
	button_saying("Race standings").pressed.emit()
	await frames(2)
	verify("the standings open from the home screen", menu.page_name == "standings")
	await gestures.tap_key(KEY_ESCAPE)
	verify("Esc goes back to it", menu.page_name == "pause" and menu.at_home)
	menu.close()
	menu.open("pause")
	await photo("pause")
	button_saying("Race standings").pressed.emit()
	await photo("standings_empty")
	verify("the standings open from the pause menu", menu.page_name == "standings")
	await gestures.tap_key(KEY_ESCAPE)
	verify("Esc goes back to the pause menu", menu.page_name == "pause")


func _choose_with_the_keyboard() -> void:
	menu.show_page("race")
	await photo("choose")
	var races: Array = load("res://src/race/courses.gd").RACES
	verify("each race has its row", races.all(func(course: Dictionary) -> bool: return _button("race_" + course.key) != null))
	var focused := func() -> String: return root.gui_get_focus_owner().name
	await gestures.tap_key(KEY_DOWN)
	await gestures.tap_key(KEY_ENTER)
	verify("with the keyboard: the second race of the list", settings.value("race_id") == "commeres")
	await gestures.tap_key(KEY_RIGHT)
	var opponents: int = settings.value("opponents")
	var path: Array[String] = [focused.call()]
	while path[-1] != "start" and path.size() < 13:
		await gestures.tap_key(KEY_DOWN)
		path.append(focused.call())
	verify("right then down: to the start button (%d steps)" % path.size(),
		path[-1] == "start" and not path[0].begins_with("race_") and settings.value("opponents") == opponents)
	await gestures.tap_key(KEY_UP)
	verify("up: back to the chosen race", focused.call() == "race_commeres")


func _choose_the_villages() -> void:
	_button("race_custom").pressed.emit()
	await photo("custom")
	settings.adjust("custom_to", "La Grave")
	await frames(2)
	verify("the same village twice: no start", _button("start").disabled)
	settings.adjust("custom_to", "Villar-d'Arêne")
	_button("race_monetier").pressed.emit()
	await frames(2)
	verify("the chosen race is remembered", settings.value("race_id") == "monetier" and not _button("start").disabled)


# ------------------------------------------------------------------ the start

func _line_up_on_the_grid() -> void:
	_button("start").pressed.emit()
	await frames(3)
	await wait_for_scenery()
	verify("five opponents and me on the grid", race.racers.size() == 6 and race.active())
	verify("road closed: nobody else", world.traffic.traffic_cars.is_empty())
	await photo("grid")


func _wait_for_the_green_light() -> void:
	var grid_place: Vector3 = car.global_position
	var from_camera := func() -> float: return world.camera.global_position.distance_to(car.global_position)
	var shown := await happens_within(8.0, func() -> bool: return race.state == race.INTRO and race.film > 0.25)
	verify("the presentation shows the grid", shown and from_camera.call() > 12.0)
	await photo("presentation")
	Input.action_press("accelerate")
	verify("accelerating skips it", await happens_within(1.0, func() -> bool: return race.state == race.COUNTDOWN and race.countdown > 3.0))
	await frames(5)
	verify("the camera is back behind the car", from_camera.call() < 12.0)
	verify("the countdown starts", await happens_within(12.0, func() -> bool: return race.state == race.COUNTDOWN and race.countdown < 1.8))
	await photo("lights")
	var moved: float = car.global_position.distance_to(grid_place)
	verify("before the green light, the car stays put (%.2f m), engine at %d rpm" % [moved, car.drivetrain.rpm], moved < 0.5 and car.drivetrain.rpm > 2500.0)
	verify("the start is given", await _until_racing(5.0))
	await photo("green")
	Input.action_release("accelerate")


func _drive_the_first_metres() -> void:
	_hand_over(0)
	await _until_stopwatch(4.0)
	await photo("first_metres")
	var speeds: Array = race.racers.map(func(racer: Variant) -> String: return "%.0f" % (racer.driver.v * 3.6))
	verify("everyone is driving: %s km/h" % ", ".join(speeds), race.racers.all(func(racer: Variant) -> bool: return racer.driver.v > 5.0))
	await _until_stopwatch(9.0)
	await photo("racing")
	verify("the opponents can be heard", world.road_sounds.is_opponent_heard())
	verify("fuel does not go down during a race", world.players[0].fuel.factor() == 0.0)


# ------------------------------------------------------------------ during the race

func _pause_the_race() -> void:
	await gestures.tap_key(KEY_M)
	verify("no map during a race", not menu.is_open)
	menu.open("pause")
	await photo("race_pause")
	var time: float = race.stopwatch
	await frames(30)
	verify("on pause, the stopwatch stops", race.stopwatch == time)
	menu.close()
	await frames(2)


func _drive_the_wrong_way() -> void:
	var racer: Variant = _racer()
	_take_back(0)
	# well behind the others: they would push a car that stops in front of them, and turn it round again
	racer.s = race.racers.map(func(one: Variant) -> float: return one.s).min() - 60.0
	race.put_back(world.players[0])
	car.rotate_y(PI)
	Input.action_press("accelerate")
	verify("the wrong way, the player is warned", await happens_within(6.0, func() -> bool: return racer.wrong_way > 2.0))
	await photo("u_turn")
	Input.action_release("accelerate")
	await gestures.tap_key(KEY_R)
	await frames(20)
	var facing: float = car.global_basis.z.dot(world.road_path.forward(racer.driver.u)) * race.direction
	verify("back on the road, the right way", facing > 0.95 and racer.wrong_way == 0.0)


func _take_a_shortcut() -> void:
	var racer: Variant = _racer()
	var before: float = racer.s
	var further: float = racer.driver.u + 100.0  # points of the route, 6 m apart
	world.placement.park(world.players[0],
		{position = world.road_path.point_at(further, 0.0), heading = world.road_path.forward(further), half_width = 3.0})
	await frames(10)
	verify("a 600 m shortcut does not count", racer.off and absf(racer.s - before) < 5.0)
	await photo("shortcut")
	await gestures.tap_key(KEY_R)
	await frames(20)
	verify("back to where the race was left", not racer.off and absf(racer.s - before) < 20.0)


# ------------------------------------------------------------------ the finish

func _finish() -> void:
	await _advance(0, race.length - 150.0)
	_hand_over(0)
	verify("finish", await happens_within(30.0, _racer().has_finished))
	await frames(40)
	await photo("finish")
	verify("the result is shown", await _until_results(12.0))
	await photo("result")


func _check_the_points() -> void:
	var me: Variant = _racer()
	var total: int = race.gains.values().reduce(func(sum: int, points: int) -> int: return sum + points, 0)
	verify("points in finishing order (%d)" % total, total == 10 + 8 + 6 + 5 + 4 + 3 and race.gains["Player 1"] == race.POINTS[me.rank - 1])
	verify("times in order", range(1, 6).all(func(i: int) -> bool: return race.racers[i].time >= race.racers[i - 1].time))
	verify("record noted, points in the standings",
		settings.records.monetier["Player 1"][0] == me.time and settings.points["Player 1"][0] == race.gains["Player 1"])


func _start_again_then_give_up() -> void:
	menu.show_page("standings")
	await photo("standings")
	await gestures.tap_key(KEY_ESCAPE)
	verify("Esc goes back to the result", menu.page_name == "results")
	_button("restart").pressed.emit()
	await frames(3)
	await wait_for_scenery()
	verify("starting again, without the presentation", race.racers.size() == 6 and race.stopwatch == 0.0 and race.film == 1.0)
	menu.quit_race()
	await frames(5)
	verify("giving up: the road is free again", not race.active() and world.cars().size() == 1 and car.keyboard and not car.retained)


# ------------------------------------------------------------------ two players

func _line_up_two_players() -> void:
	settings.adjust("race_id", "la_grave")
	settings.adjust("opponents", 3)
	settings.adjust("level", 0)
	settings.adjust("assisted2", true)
	world.play_together(true)
	await frames(20)
	await wait_for_scenery()
	menu.open("pause")
	menu.show_page("race")
	await photo("choose_two")
	menu.show_page("two_players")
	await photo("page_two")
	menu.start_race("la_grave")
	await frames(3)
	await wait_for_scenery()
	verify("three opponents and two players", race.racers.size() == 5)
	await happens_within(8.0, func() -> bool: return race.film > 0.4)
	await photo("presentation_two")
	verify("the start is given", await _until_racing(15.0))


func _assist_player_2() -> void:
	_hand_over(0)
	Input.action_press("accelerate_2")
	await _until_stopwatch(9.0)
	await photo("two")
	var second: Variant = _racer(1)
	verify("assisted player 2: drives on the road (%.0f m, offset %.1f m)" % [second.s, second.driver.n],
		second.s > 40.0 and absf(second.driver.n) < world.road_path.half_width(second.driver.u))
	Input.action_release("accelerate_2")


func _order() -> Array:
	return race.racers.map(func(one: Variant) -> String: return one.name)


## Whoever is behind comes back, even if it is player 1, but does not gain a place.
func _bring_player_1_closer() -> void:
	var first: Variant = _racer(0)
	var second: Variant = _racer(1)
	_take_back(0)
	for one: Variant in race.racers:  # two of the opponents are between the players, the third one is behind
		if one.is_opponent():
			one.driver.top_speed = 0.0
	var ahead: Array = race.racers.filter(func(one: Variant) -> bool: return one.is_opponent())
	for k in 3:
		race.opponents.carry(ahead[k], race.point(first.s + [900.0, 300.0, -60.0][k]), 0.0)
	await _advance(1, first.s + 2300.0)
	race.rank_all()
	var before := _order()
	var separated := await happens_within(6.0, func() -> bool: return world.leash.separation > 1.0)
	verify("at %.0f m, the countdown starts for player 1" % (second.s - first.s), separated and world.leash.pushed_aside()[0] == world.players[0])
	await photo("too_far")
	var together := await happens_within(14.0, func() -> bool: return world.leash.separation == 0.0 and second.s - first.s < race.REGROUPED + 10.0)
	verify("they are brought back %.0f m behind player 2" % (second.s - first.s), together and second.s > first.s)
	race.rank_all()
	verify("everyone keeps their place: %s" % ", ".join(_order()), _order() == before and first.rank == 4)
	verify("right behind the opponent who was ahead of them (%.0f m)" % (ahead[1].s - first.s), ahead[1].s - first.s < 30.0 and ahead[1].s > first.s)
	verify("the message tells them so", ahead[1].name in world.players[0].camera.caption.get_child(0).text)
	verify("the road they did not drive is remembered (%.0f m)" % first.spared, first.spared > 1600.0)
	for one: Variant in ahead:
		one.driver.top_speed = 25.0
	await wait_for_scenery()
	await photo("brought_back")


## While the other is still driving, nobody is brought back any more.
func _finish_one_after_the_other() -> void:
	await _advance(1, race.length - 120.0)
	_hand_over(1)
	world.players[1].car.assisted = null
	verify("player 2 finishes", await happens_within(30.0, _racer(1).has_finished))
	await frames(60)
	await photo("one_finished")
	verify("player 1 is no longer called back", not race.to_watch() and world.leash.separation == 0.0)
	await _advance(0, race.length - 120.0)
	_hand_over(0)
	verify("the result is shown once both are in", await _until_results(40.0))
	await photo("result_two")
	verify("two players in the standings", settings.points.has("Player 1") and settings.points.has("Player 2"))
	verify("no best time for the one who was brought closer", settings.records.la_grave.has("Player 2") and not settings.records.la_grave.has("Player 1"))
