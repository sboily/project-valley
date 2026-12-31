extends "res://tests/support/game_test.gd"
## The opponents who stay close to the player (pace_setter.gd). In front of them, an autopilot far quicker than their level: they
## follow it closely, overtake it when it stops, and let it come back. Behind them, one far slower: they wait for it.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/close_opponents.gd -- fast (or slow)

const STOP := 5.0  ## the mistake of the quick one lasts this long (s)

var race: Node
var me: Variant


func run() -> void:
	var fast := argument(0, "fast") == "fast"
	var course := "commeres" if fast else "monetier"
	settings._values.merge({race_id = course, race_kind = 0, race_traffic = false, opponents = 5, opponents_pace = 2, level = 1 if fast else 3}, true)
	open_world(53.0 if fast else 99.6)
	race = world.race
	await wait_for_scenery()
	world.menu.start_race(course, true)
	await wait_for_scenery()
	verify("the start is given", await happens_within(20.0, func() -> bool: return race.state == race.RACING))
	me = race.racer(world.players[0])
	me.driver.push = 1.0
	me.driver.wanted_shift = 0.0
	me.car.keyboard = false
	_hold_the_wheel(true)
	if fast:
		await _lead_and_stop()
	else:
		await _trail()
	verify("few had to be put back on the road (%d)" % race.opponents.restored, race.opponents.restored <= 4)


func _hold_the_wheel(yes: bool) -> void:
	me.alone = yes
	me.car.driver = me.driver if yes else null
	me.car.gas = 0.0
	me.car.brake = 0.0 if yes else 1.0


## Time between the player and each opponent (s), positive when they are ahead.
func _gaps() -> Array:
	return race.racers.filter(func(one: Variant) -> bool: return one.is_opponent()).map(func(one: Variant) -> float:
		return (one.s - me.s) / maxf(me.driver.v, 12.0))


func _drive_until(condition: Callable, longest: float, look: Callable) -> bool:
	var end: float = race.stopwatch + longest
	while race.stopwatch < end and not me.is_done():
		for i in 30:
			await physics_frame
			let_scenery_load()
		look.call()
		if condition.call():
			return true
	return false


func _lead_and_stop() -> void:
	me.driver.share = 0.9
	verify("a quick player takes the lead", await _drive_until(func() -> bool: return me.rank == 1, 70.0, func() -> void: pass))
	var seen: Array[float] = []
	var helped := [false]
	await _drive_until(func() -> bool: return false, 22.0, func() -> void:
		seen.append(-_gaps().max())
		helped[0] = helped[0] or race.racers.any(func(one: Variant) -> bool: return one.is_opponent() and one.car.extra_power > 1.0))
	seen = seen.slice(8)
	seen.sort()
	verify("the nearest opponent stays close: %.1f s behind, %.1f at most" % [seen[seen.size() / 2], seen[-1]], seen[seen.size() / 2] < 2.6 and seen[-1] < 4.5)
	verify("with some help", helped[0])
	_hold_the_wheel(false)
	await _drive_until(func() -> bool: return false, STOP, func() -> void: pass)
	# They can get in the way of each other for a few seconds, in a hairpin.
	verify("a player who stops is overtaken", await _drive_until(func() -> bool: return me.rank > 1, 10.0, func() -> void: pass))
	_hold_the_wheel(true)
	await seconds(2.0)
	var in_front: Array = race.racers.filter(func(one: Variant) -> bool: return one.is_opponent() and one.s > me.s + 30.0)
	verify("those in front get no help any more", in_front.all(func(one: Variant) -> bool: return one.car.extra_power <= 1.01 and one.car.extra_grip <= 1.01))
	var gone: float = race.stopwatch
	var trace: Array[String] = []
	var back := await _drive_until(func() -> bool: return me.rank == 1 or _gaps().max() < 1.5, 75.0, func() -> void:
		trace.append("%.1f s at %.0f km/h" % [_gaps().max(), me.driver.v * 3.6]))
	print("     to the leader, every 5 s: ", ", ".join(range(0, trace.size(), 10).map(func(k: int) -> String: return trace[k])))
	verify("the player is right behind the leader again, or ahead, after %.0f s" % (race.stopwatch - gone), back)


func _trail() -> void:
	me.driver.share = 0.35
	var seen: Array[float] = []
	var help := [1.0]
	await _drive_until(func() -> bool: return false, 80.0, func() -> void:
		if race.stopwatch > 25.0:
			seen.append(_gaps().filter(func(gap: float) -> bool: return gap > 0.0).reduce(minf, 30.0))
			for one: Variant in race.racers:
				help[0] = maxf(help[0], one.car.extra_power if one.is_opponent() and one.s > me.s + 5.0 else 1.0))
	seen.sort()
	verify("a slow player has someone just ahead: %.1f s, never more than %.1f" % [seen[seen.size() / 2], seen[-1]], seen[seen.size() / 2] < 3.5)
	verify("who gets no help (%.2f)" % help[0], help[0] < 1.6)
	var last: Variant = race.racers[0]
	verify("the leader waits: %.0f m ahead" % (last.s - me.s), last.s - me.s < 260.0)
