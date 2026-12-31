extends "res://tests/support/game_test.gd"
## A whole race, with the player or players driven by an autopilot:
## GAME_TEST=1 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/race.gd --
## lautaret 1 5 [PACE] [PLAYERS] [TRAFFIC]
## Race, level (0 to 3), opponents; pace of player 1: share of the grip they use (0.5). Counts the opponents put back on
## the road.
##
## Variables: PLACES=from,to (villages of the "custom" race), ASSISTED=1 (the players only press the accelerator),
## OPPONENTS_PACE=1 or 2 (the opponents wait for the player, or stay close to them), FOLLOW=1 (prints everyone's place every 20 s), DURATION=seconds (stops
## there), KIND=1 or 2 (elimination, with CARS at the start and CARS_OUT at each checkpoint; against the clock), FREE=1
## (with a window and without --fixed-fps: as many frames as possible, to measure them).

const FrameTimes := preload("res://tests/support/frame_times.gd")
const LONGEST := 1800.0  ## (s)
const BETWEEN_NEWS := 20.0  ## with FOLLOW (s)
const SECOND_PLAYER := 0.55  ## pace of player 2, compared with player 1's
const WIDE := 1.8  ## off their line by more than this is worth a mention (m)
const BETWEEN_MENTIONS := 4.0  ## of the same racer (s)


## How a racer followed their line.
class Trace:
	var widest := 0.0  ## offset from the line (m)
	var sum := 0.0
	var count := 0
	var over_edge := 0.0  ## of the road (m)
	var top_speed := 0.0  ## (m/s)
	var mentioned_at := -INF  ## (s)

	func average() -> float:
		return sum / maxf(count, 1.0)


var race: Node
var frame_times := FrameTimes.new(self)
var pace := 0.5
var time := 0.0  ## since everything was loaded (s)
var traces := {}  ## name of the racer -> Trace
var troubles: Array[String] = []
var _computing_since := 0  ## (ms)
var _completed := false


func run() -> void:
	_choose_settings()
	open_world(99.0)
	race = world.race
	await wait_for_scenery()
	if int(argument(4, "1")) > 1:
		world.play_together(true)
		await frames(2)
		await wait_for_scenery()
	world.menu.start_race(arguments[0])
	race.completed.connect(func() -> void: _completed = true)
	await wait_for_scenery()
	_computing_since = Time.get_ticks_msec()
	await _follow_race()
	_report()
	failures += int(race.opponents.restored > 2)  # someone can still be pushed off the road in a hairpin


func _choose_settings() -> void:
	var values: Dictionary = settings._values
	values.race_id = arguments[0]
	values.level = int(arguments[1])
	values.opponents = int(arguments[2])
	pace = float(argument(3, "0.5"))
	values.race_traffic = argument(5, "0") != "0"
	if OS.has_environment("PLACES"):
		values.custom_from = OS.get_environment("PLACES").get_slice(",", 0)
		values.custom_to = OS.get_environment("PLACES").get_slice(",", 1)
	values.race_kind = int(OS.get_environment("KIND"))
	for choice: Array in [["CARS", "race_cars"], ["CARS_OUT", "race_cars_out"]]:
		if OS.has_environment(choice[0]):
			values[choice[1]] = int(OS.get_environment(choice[0]))
	values.assisted = OS.has_environment("ASSISTED")
	values.assisted2 = OS.has_environment("ASSISTED")
	values.opponents_pace = int(OS.get_environment("OPPONENTS_PACE"))
	if OS.has_environment("FREE"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


# ------------------------------------------------------------------ driving

func _follow_race() -> void:
	var longest := float(OS.get_environment("DURATION")) if OS.has_environment("DURATION") else LONGEST
	var handed_over := false
	while not _completed and race.stopwatch < longest:
		await physics_frame
		let_scenery_load()
		time += STEP
		if race.state == race.RACING:
			if not handed_over:
				handed_over = true
				_hand_over()
			for racer: Variant in race.racers.filter(_is_worth_watching):
				_watch(racer)
		if OS.has_environment("FOLLOW") and fmod(time, BETWEEN_NEWS) < STEP:
			_print_places()
	if not _completed and race.stopwatch >= LONGEST:
		troubles.append("race too long")


## At the green light, each player's autopilot takes the wheel, unless they only press the accelerator.
func _hand_over() -> void:
	frame_times.counting = true
	for player: Node in world.players:
		if settings.value("assisted"):
			Input.action_press(settings.controls.action("accelerate", player.seat))
			continue
		var racer: Variant = race.racer(player)
		racer.driver.share = pace if player.seat == 0 else pace * SECOND_PLAYER
		racer.driver.push = 1.0
		racer.driver.wanted_shift = 0.0
		racer.alone = true
		racer.car.driver = racer.driver
		racer.car.keyboard = false
		racer.car.assisted = null


# ------------------------------------------------------------------ watching

## Those who glide are on their line by construction; assisted driving has its own.
func _is_worth_watching(racer: Variant) -> bool:
	return not racer.gliding and racer.car.assisted == null and not racer.is_done()


func _watch(racer: Variant) -> void:
	var driver: Variant = racer.driver
	var offset: float = absf(driver.n - driver.target_gap(driver.u))
	var trace: Trace = traces.get_or_add(racer.name, Trace.new())
	trace.widest = maxf(trace.widest, offset)
	trace.sum += offset
	trace.count += 1
	trace.over_edge = maxf(trace.over_edge, absf(driver.n) - world.road_path.half_width(driver.u))
	trace.top_speed = maxf(trace.top_speed, driver.v)
	if offset > WIDE and time - trace.mentioned_at > BETWEEN_MENTIONS:
		trace.mentioned_at = time
		troubles.append("%s %.1f m from their line, km %.2f, %.0f km/h, sliding %.1f, shifted %.1f" % [
			racer.name, offset, driver.u * world.road_path.spacing / 1000.0, driver.v * 3.6, racer.car.running_gear.slides, driver.shifted])


func _computing_time() -> float:
	return (Time.get_ticks_msec() - _computing_since) / 1000.0


func _print_places() -> void:
	var places: Array = race.racers.map(func(racer: Variant) -> String:
		return "%s %.0f m %.0f km/h%s" % [racer.name, racer.s, racer.driver.v * 3.6, " gliding" if racer.gliding else ""])
	print("   %.0f s: %s, traffic %d, in %.0f s" % [race.stopwatch, ", ".join(places), world.traffic.traffic_cars.size(), _computing_time()])


# ------------------------------------------------------------------ report

func _report() -> void:
	print("%s, %.1f km, level %s, %d opponents: %d put back on the road, %d gaps" % [
		race.spec.name, race.spec.km, arguments[1], int(arguments[2]), race.opponents.restored, troubles.size()])
	for racer: Variant in race.racers:
		_report_on(racer)
	if has_window():
		print("  ", frame_times.summary())
	for trouble in troubles.slice(0, 14):
		print("     ", trouble)
	print("  %.0f s of game computed in %.0f s" % [time, _computing_time()])


func _report_on(racer: Variant) -> void:
	var trace: Trace = traces.get(racer.name, Trace.new())
	var finished: bool = racer.has_finished()
	var result: String = L10n.duration(racer.time) if finished else "%s%.0f m" % ["out at " if racer.out else "", racer.s]
	if race.rules.kind == race.rules.CLOCK and finished:
		result += ", %.1f s left" % race.rules.left(racer)
	var average_speed: float = racer.s / maxf(racer.time if finished else race.stopwatch, STEP) * 3.6
	print("  %d %-10s %-15s %s%s  avg %.0f km/h, top %.0f, average offset %.2f max %.2f, over the edge by %.2f, share %.2f throttle %.2f" % [
		racer.rank, racer.name, racer.car.spec.name, "~" if racer.estimated else "", result, average_speed, trace.top_speed * 3.6,
		trace.average(), trace.widest, trace.over_edge, racer.driver.share, racer.driver.push])
