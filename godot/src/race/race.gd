class_name Race
extends Node3D
## A race over part of the route: the grid, the start, the order and the finish. The races: courses.gd; what makes
## someone win: race_rules.gd; the opponents: opponents.gd; gantries and paint: race_scenery.gd.
##
## Each racer, player or opponent, has a Driver (driver.gd) that knows where they are on the road. Ten times a second,
## each one chooses where to pass and how fast, from the cars around them.

signal started  ## the cars are on the grid
signal completed  ## all the players have finished: the results can be shown
signal left  ## finished or given up: driving goes on

enum {NONE, GRID, INTRO, COUNTDOWN, RACING, OVER}

const POINTS: Array[int] = [10, 8, 6, 5, 4, 3, 2, 1]  ## in finishing order; 1 for the rest
const COUNTDOWN_DURATION := 3.9  ## from the first red light to green (s)
const GAP := 7.0  ## between one car of the grid and the next, in the other row (m)
const CROWDED_GAP := 5.6  ## the same with more racers than CROWD
const CROWD := 10
const REGROUPED := 600.0  ## a player who is brought back is at most this far from the other one (m)
const REGROUPED_GAP := 14.0  ## and this far from the opponent who was ahead of them (m)
const JUMP := 400.0  ## a player who jumps ahead by more than this took a shortcut (m)
const RHYTHM := 0.1  ## between two choices of the drivers (s)
const RESULTS_AFTER := 3.5  ## time left to enjoy the finish (s)
const GENTLE_BRAKING := 3.2  ## of those who pull over (m/s²)
const LONGEST_FILM := 9.0  ## presentation of the grid (s)

var state := NONE
var spec := {}  ## the current race, see Courses.describe
var racers: Array[Racer] = []  ## in race order
var direction := 1.0  ## 1 towards Briançon, -1 towards Grenoble
var length := 0.0  ## (m)
var stopwatch := 0.0  ## (s)
var countdown := 0.0
var film := 1.0  ## progress of the presentation, from 0 to 1: the camera goes up the grid, see camera.gd
var rules: RaceRules  ## see race_rules.gd
var with_traffic := false  ## the road is not closed to other cars
var level := 1
var gains := {}  ## points scored in this race, by name
var records: Array[String] = []  ## names of the players who have just beaten their record
var courses: Courses
var opponents: Opponents
var world: World
var _film_duration := 6.0
var _start_point := 0.0  ## start line, in points of the centre line
var _wait := 0.0
var _after := 0.0  ## time since the last player finished (s)
var _scenery: RaceScenery
var _beep := AudioStreamPlayer.new()
var _start_beep := AudioStreamPlayer.new()
var _finish_sound := AudioStreamPlayer.new()
var _out_sound := AudioStreamPlayer.new()


func install(in_world: World) -> void:
	world = in_world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Courses.forget_unknown_choices()
	courses = Courses.new(world)
	opponents = Opponents.new(world)
	_scenery = RaceScenery.new(world)
	world.recentred.connect(func(d: Vector3) -> void:
		for car in cars():
			car.global_position -= d
			car.reset_physics_interpolation())
	for sound: Array in [[_beep, "beep"], [_start_beep, "start_beep"], [_finish_sound, "finish"], [_out_sound, "start_beep"]]:
		sound[0].stream = Voice.load_sound(sound[1])
		sound[0].bus = RoadSounds.BUS
		add_child(sound[0])
	_out_sound.pitch_scale = 0.5
	rules = RaceRules.new(self)


func active() -> bool:
	return state != NONE


func racer(player: Player) -> Racer:
	for one in racers:
		if one.player == player:
			return one
	return null


## The opponents' cars that are on the road.
func cars() -> Array[Car]:
	var found: Array[Car] = []
	for one in racers:
		if one.is_opponent() and not one.gone:
			found.append(one.car)
	return found


## The place on the centre line at s metres from the start line, in the direction of the race.
func point(s: float) -> float:
	return _start_point + direction * s / world.road_path.spacing


## How many red lights are on.
func lights() -> int:
	return clampi(4 - ceili(countdown), 0, 3) if state == COUNTDOWN else 0


# ------------------------------------------------------------------ start

## Puts the cars on the grid. The menu hides the screen while the scenery loads; then comes the presentation, except
## when restarting, and the countdown.
func start(choice: String, again := false) -> void:
	put_away()
	spec = courses.describe(choice)
	direction = signf(spec.to - spec.from)
	length = spec.km * 1000.0
	_start_point = spec.from * 1000.0 / world.road_path.spacing
	with_traffic = Settings.value("race_traffic")
	level = Settings.value("level")
	stopwatch = 0.0
	_after = 0.0
	gains = {}
	records = []
	state = GRID
	rules = RaceRules.chosen(self)
	rules.prepare()
	_fill_grid()
	world.placement.set_around(world.road_path.point_at(_start_point, 0.0), _align)
	_scenery.set_up(_start_point, point(length), direction, spec.name, racers.map(func(one: Racer) -> Array: return [one.driver.u, one.driver.n]))
	for k in rules.gates.size():
		_scenery.add_checkpoint(point(rules.gates[k]), direction, tr("CHECKPOINT %d") % (k + 1), rules.gate_text(k))
	film = 1.0 if again else 0.0
	var last_player: Racer = racers.filter(func(one: Racer) -> bool: return one.player != null)[-1]
	_film_duration = minf(4.0 - last_player.s / 18.0, LONGEST_FILM)
	rules.line_up()
	rank_all()
	world.traffic.count_cars()
	Settings.change.emit()
	started.emit()


## The opponents, the fastest starters in front: the pack stretches instead of bunching up. Then the players, or among
## the opponents if there are many.
func _fill_grid() -> void:
	racers = opponents.hire(rules.opponents(), Opponents.LEVELS[level], direction)
	racers.sort_custom(func(a: Racer, b: Racer) -> bool: return _launch_time(a) < _launch_time(b))
	var place := rules.opponents_in_front()
	for player in world.players:
		var one := Racer.new()
		one.name = player.saved_name()
		one.tint = Hud.TINTS[player.seat]
		one.player = player
		one.car = player.car
		one.driver = Driver.new(world, player.car, direction)
		one.driver.share = 0.4
		one.car.damage.repair()
		racers.insert(place, one)
		place += 1
	for k in racers.size():
		var one := racers[k]
		one.wait_for_turn(float(k) / racers.size(), RHYTHM)
		one.driver.line = _own_lane() if with_traffic else RoadPath.CLOSED
		one.car.warm_up = randf_range(0.0, TAU)
		one.car.retained = true


## The time they need to get going (s).
static func _launch_time(one: Racer) -> float:
	var to_hundred: float = one.car.spec.measures[1]
	return to_hundred / minf(one.driver.push * 1.6, 1.0) if to_hundred > 0.0 else 20.0 - one.driver.push


func _own_lane() -> int:
	return RoadPath.OUTBOUND if direction > 0.0 else RoadPath.INBOUND


## Two by two behind the line, or one behind the other if the road is narrow.
func _align() -> void:
	var road := world.road_path
	var wide := road.half_width(_start_point) >= 3.0
	var gap := (GAP if racers.size() <= CROWD else CROWDED_GAP) * (1.0 if wide else 1.3)
	for k in racers.size():
		var one := racers[k]
		var driver := one.driver
		one.s = -5.0 - k * gap
		driver.u = point(one.s)
		var edge := road.half_width(driver.u)
		driver.n = (edge * 0.48 if k % 2 == 1 else -edge * 0.48) * direction if wide else 0.0
		driver.stay_aside()
		driver.wanted_shift = driver.shifted
		driver.v = 0.0
		one.car.freeze = true
		driver.set_down()
		one.car.global_position.y += 0.25
		one.car.hold_still()
		if one.player:
			_look_again(one.player)


## A player's car has just been moved.
func _look_again(player: Player) -> void:
	player.way_back.reset()
	player.camera.reposition()
	player.find_axis()


# ------------------------------------------------------------------ during the race

func _physics_process(delta: float) -> void:
	match state:
		NONE:
			return
		GRID:
			if world.still():
				return
			for one in racers:
				if one.is_opponent():
					one.driver.let_go()
			state = INTRO
			countdown = COUNTDOWN_DURATION
		INTRO:
			_present(delta)
		COUNTDOWN:
			_count_down(delta)
		_:
			stopwatch += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = RHYTHM
		rank_all()
		opponents.look_around(racers)
		_scenery.paint_all()
	for one in racers.duplicate():  # a checkpoint puts them in order again
		if not one.gone:
			_follow(one, delta)
			if one.is_due(delta, RHYTHM):
				_review(one)
	if state == RACING:
		rules.step()
	if state == RACING and racers.all(func(one: Racer) -> bool: return one.is_opponent() or one.is_done()):
		_after += delta
		if _after > RESULTS_AFTER:
			_conclude()


func _present(delta: float) -> void:
	film = minf(film + delta / _film_duration, 1.0)
	if world.players.any(func(player: Player) -> bool: return Input.is_action_just_pressed(Controls.action("accelerate", player.seat))):
		film = 1.0
	if film >= 1.0:
		state = COUNTDOWN


func _count_down(delta: float) -> void:
	var previous := ceili(countdown)
	countdown -= delta
	if ceili(countdown) != previous and countdown > 0.0:
		_beep.play()
		_scenery.switch_on(lights())
	if countdown <= 0.0:
		state = RACING
		_start_beep.play()
		_scenery.switch_on(0, true)
		for one in racers:
			if one.player:
				one.car.retained = false


## Ten times a second for each racer: with or without physics, how fast and where to pass.
func _review(one: Racer) -> void:
	if one.is_opponent():
		opponents.choose_physics(one, racers)
		PaceSetter.review(one, racers)
		if one.out:
			opponents.retire(one)
	if one.alone and not one.is_done():
		one.driver.choose(one.ghostly > 0.0)


func rank_all() -> void:
	racers.sort_custom(Racer.is_ahead)
	for k in racers.size():
		racers[k].rank = k + 1


## Moves a racer along: their place, their finish, and what keeps them from driving.
func _follow(one: Racer, delta: float) -> void:
	var driver := one.driver
	if one.is_opponent():
		if one.car.retained and state == RACING and stopwatch > one.reaction:
			one.car.retained = false
		if one.gliding and not one.car.retained:
			opponents.glide(one, delta)
	elif one.car.keyboard:
		driver.locate()
	if one.alone and not one.out:
		opponents.rescue(one, racers, delta, state == RACING and stopwatch > racers.size() - CROWD)  # at the back of a crowd, one waits
	var s := (driver.u - _start_point) * direction * world.road_path.spacing
	one.off = one.player != null and absf(s - one.s) >= JUMP  # a shortcut does not count
	if not one.off:
		one.s = s
	if state == RACING and not one.is_done():
		if one.player:
			one.wrong_way = one.wrong_way + delta if _drives_back(one) else 0.0
		while one.gates < rules.gates.size() and one.s >= rules.gates[one.gates]:
			_pass_checkpoint(one)
		if one.s >= length:
			_finish(one)
	if one.is_done():  # they slow down and pull over
		driver.ceiling = sqrt(2.0 * GENTLE_BRAKING * maxf(one.parking - one.s, 0.0))


## Moving backwards, or facing the wrong way with the throttle open.
func _drives_back(one: Racer) -> bool:
	if one.driver.v < -3.0:
		return true
	var ahead := one.car.global_basis.z.dot(world.road_path.forward(one.driver.u)) * direction
	return ahead < -0.4 and one.driver.v < 2.0 and one.car.gas > 0.2 and one.car.drivetrain.gear > 0


func _pass_checkpoint(one: Racer) -> void:
	one.gates += 1
	rules.passed(one)
	if one.player:
		_start_beep.play()


## The last seconds of a clock.
func beep() -> void:
	_beep.play()


# ------------------------------------------------------------------ finish

func _finish(one: Racer) -> void:
	one.time = stopwatch + one.late - (one.s - length) / maxf(one.driver.v, 1.0)
	_pull_over(one, length + 45.0 + 11.0 * racers.filter(func(x: Racer) -> bool: return x.has_finished()).size())
	if one.player:
		_finish_sound.play()


## The rules put this racer out of the race, where they are.
func put_out(one: Racer) -> void:
	one.out = true
	_pull_over(one, one.s + one.driver.v * one.driver.v / (2.0 * GENTLE_BRAKING) + 4.0)
	one.driver.wanted_shift = direction * world.road_path.half_width(one.driver.u)  # at the very edge
	if one.player:
		_out_sound.play()
	else:
		opponents.retire(one)


## They stop in their own lane, at this distance from the start line. A player lets go of the wheel: the car does it by
## itself.
func _pull_over(one: Racer, parking: float) -> void:
	one.parking = parking
	one.driver.wanted_shift = 0.0
	one.driver.line = _own_lane()
	if one.player:
		one.driver.factor = 1.0
		one.driver.stay_aside()
		one.car.driver = one.driver
		one.car.keyboard = false


## All the players are in, or out. Opponents still on the road keep their place; their time is computed from their pace,
## unless some of them were still to go out.
func _conclude() -> void:
	state = OVER
	rank_all()
	var previous := -1.0
	for k in racers.size():
		var one := racers[k]
		if rules.gives_points():
			gains[one.name] = POINTS[k] if k < POINTS.size() else 1
		if one.out or one.gates < rules.gates.size():
			continue
		if not one.has_finished():
			one.estimated = true
			one.time = stopwatch + maxf(length - one.s, 1.0) / clampf(one.s / maxf(stopwatch, 1.0), 6.0, 60.0)
		one.time = maxf(one.time, previous)  # a computed time does not come before the previous one
		previous = one.time + (0.1 if one.estimated else 0.0)
		if one.player and one.spared == 0.0 and Settings.note_record(RaceRules.record_key(spec.key, rules.kind), one.name, one.time, one.car.spec.key):
			records.append(one.name)
	if rules.gives_points():
		Settings.note_points(gains)
	else:
		Settings.save()
	completed.emit()


## Removes everything that belongs to the race; everyone carries on as before, from where they are.
func put_away() -> void:
	if state == NONE:
		return
	state = NONE
	for one in racers:
		if one.player:
			one.car.keyboard = true
			one.car.driver = null
			one.car.retained = false
		else:
			one.car.process_mode = Node.PROCESS_MODE_DISABLED
			one.car.queue_free()
	racers.clear()
	_scenery.put_away()
	film = 1.0
	world.traffic.count_cars()
	Settings.change.emit()
	left.emit()


# ------------------------------------------------------------------ players

func still_racing(player: Player) -> bool:
	return state == RACING and not racer(player).is_done()


## Puts a player back on the road of the race, where they left it, facing the right way.
func put_back(player: Player) -> void:
	if still_racing(player):
		_reposition(racer(player), racer(player).s, 0.0)


## With two players: the one behind, and the one to bring them back to.
func pushed_aside() -> Array[Player]:
	var a := racer(world.players[0])
	var b := racer(world.players[1])
	if a.s >= b.s:
		return [b.player, a.player]
	return [a.player, b.player]


## The 2 km rule no longer applies once one of them has finished: the other is coming closer.
func to_watch() -> bool:
	return state == RACING and world.players.all(still_racing)


## Brings the player who is behind closer to the other one, rolling. They do not gain a place: they come back right behind
## whoever was ahead of them, and the opponents who were between the two players but too far away move up as well, in the
## same order. Returns the one they are behind.
func bring_closer() -> Racer:
	var who := pushed_aside()
	var ahead := racer(who[1])
	var late := racer(who[0])
	rank_all()
	var between := racers.slice(ahead.rank, late.rank - 1)
	for k in between.size():
		var furthest := ahead.s - REGROUPED + (between.size() - k) * REGROUPED_GAP
		if between[k].s < furthest:
			between[k].s = furthest
			opponents.carry(between[k], point(furthest), minf(between[k].driver.v, ahead.driver.v))
	var guide: Racer = ahead if between.is_empty() else between[-1]
	var before := late.s
	_reposition(late, guide.s - (GAP * 2.0 if between.is_empty() else REGROUPED_GAP), clampf(guide.driver.v, 0.0, 36.0) * 0.95)
	late.spared += late.s - before
	rules.carried(late, before)
	return guide


## s: distance from the start line (m); v: speed (m/s).
func _reposition(one: Racer, s: float, v: float) -> void:
	for trial in 6:  # not on top of another car
		if racers.all(func(x: Racer) -> bool: return x == one or x.gone or absf(x.s - s) > 6.5):
			break
		s -= 7.0
	var driver := one.driver
	driver.u = point(s)
	driver.n = world.road_path.offset_at(_own_lane(), driver.u)
	driver.v = v
	one.s = s
	one.off = false
	one.wrong_way = 0.0
	world.traffic.clear_way(world.road_path.point_at(driver.u, driver.n), 14.0)
	driver.set_down()
	one.car.global_position.y += 0.1
	one.car.hold_still()
	one.car.launch_at(v)
	one.car.freeze = not world.scenery.ground_ready(one.player.world_position())
	_look_again(one.player)
