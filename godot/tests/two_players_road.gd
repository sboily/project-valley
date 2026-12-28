extends "res://tests/support/game_test.gd"
## Two autopilots in split screen, player 2 starting GAP km behind player 1 (or in front, coming the other way, if GAP
## < 0):
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script
## res://tests/two_players_road.gd -- KM GAP SECONDS
## Counts departures from the road, falls and automatic returns. With a window and without --fixed-fps: frame times.

const Autopilot := preload("res://tests/support/autopilot.gd")
const FrameTimes := preload("res://tests/support/frame_times.gd")
const TOP_SPEEDS: Array[float] = [25.0, 21.0]  ## player 2 drops behind (m/s)

var frame_times := FrameTimes.new(self)
var autopilots: Array[Autopilot] = []
var starts: Array[float] = []  ## (km)
var farthest := 0.0  ## between the two cars (m)
var returns := 0  ## times one was brought back next to the other
var troubles: Array[String] = []


func run() -> void:
	open_world(float(arguments[0]))
	await wait_for_scenery()
	await _split_the_screen(float(arguments[0]), float(arguments[1]))
	for player: Node in world.players:
		var autopilot := Autopilot.new(world, player)
		autopilot.top_speed = TOP_SPEEDS[player.seat]
		autopilot.tolerance = 2.5
		autopilot.patience = 6.0
		autopilots.append(autopilot)
		starts.append(player.km())
	frame_times.counting = true
	for i in roundi(float(arguments[2]) * STEPS_PER_SECOND):
		await physics_frame
		let_scenery_load()
		_drive(i * STEP)
	_report()
	failures += troubles.size()


func _split_the_screen(km: float, gap: float) -> void:
	world.play_together(true)
	var second: Node = world.players[1]
	if absf(gap) > 0.05:  # otherwise it is already lined up behind the first one
		world.placement.park(second, world.placement.on_route(point_at(km - gap), 1.0 if gap >= 0.0 else -1.0))
		second.car.freeze = true
	await steps(2)
	await wait_for_scenery()


func _drive(time: float) -> void:
	var gap: float = world.players[0].car.global_position.distance_to(world.players[1].car.global_position)
	farthest = maxf(farthest, gap)
	for autopilot in autopilots:
		autopilot.drive()
		var trouble := autopilot.trouble(STEP)
		if trouble != "":
			var player: Node = autopilot.player
			troubles.append("player %d: %s km %.2f at %.0f s" % [player.seat + 1, trouble, player.km(), time])
			world.placement.put_back(player)
	if world.leash.separation > 9.99:
		returns += 1


func _report() -> void:
	print("RESULT km %s, start at %s km: player 1 %.2f km, player 2 %.2f km, gap up to %.0f m, %d return(s), %d problem(s) %s" % [
		arguments[0], arguments[1], world.players[0].km() - starts[0], world.players[1].km() - starts[1], farthest, returns,
		troubles.size(), troubles.slice(0, 5)])
	if has_window():
		print(frame_times.summary())
