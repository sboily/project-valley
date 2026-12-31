class_name AgainstTheClock
extends RaceRules
## Each player against the time: every checkpoint has to be reached before their clock comes to zero, and gives more
## time, on top of what was left. What it gives comes from the pace of an average driver of the chosen level, in the same
## car (lap_time.gd).

const MOST := 15  ## checkpoints
const STRETCH := 640.0  ## from one to the next, at least (m)
const HEAD_START := 8.0  ## given on top of the first stretch (s)
const IN_TRAFFIC := 1.12  ## more time when the road is open to other cars
const HURRY := 10.0  ## the clock turns red below this (s)
const COUNTED := 5  ## the last seconds can be heard

var _closing := {}  ## Racer -> when each checkpoint closes for them, then the finish (s after the start)


func _init(of_race: Race) -> void:
	super(of_race)
	kind = CLOCK


static func how_many(length: float) -> int:
	return clampi(roundi(length / STRETCH) - 1, 1, MOST)


func opponents() -> int:
	return 0


func gives_points() -> bool:
	return false


func prepare() -> void:
	_spread_out(how_many(race.length))


func line_up() -> void:
	var marks := gates.duplicate()
	marks.append(race.length)
	for one in race.racers:
		var times := LapTime.new(race.world, one.car, Opponents.LEVELS[race.level]).at(marks, race.point(0.0), one.driver)
		_closing[one] = times.map(func(t: float) -> float: return HEAD_START + t * (IN_TRAFFIC if race.with_traffic else 1.0))


## What is left on the clock of this racer (s): as it was when they finished or ran out of time.
func left(one: Racer) -> float:
	var now := one.time if one.has_finished() else race.stopwatch + one.late
	return 0.0 if one.out else maxf(_closing[one][one.gates] - now, 0.0)


func step() -> void:
	for one in race.racers:
		if one.is_done():
			continue
		var now := left(one)
		if now <= 0.0:
			race.put_out(one)
			var missing := L10n.distance(maxf(aim(one) - one.s, 0.0))
			var where := L10n.text("the finish was %s away") if one.gates == gates.size() else L10n.text("the next checkpoint was %s away")
			one.tell(L10n.text("Time's up"), where % missing, INF)
		elif now < COUNTED and floori(now) != floori(now + race.get_physics_process_delta_time()):
			race.beep()


## The road that they did not drive counts in their time, as if the average driver had driven it for them. Its checkpoints
## give them nothing more; what is left on their clock does not go down either.
func carried(one: Racer, from: float) -> void:
	var before := left(one)
	one.late += _due(one, one.s) - _due(one, from)
	while one.gates < gates.size() and one.s >= gates[one.gates]:
		one.gates += 1
	one.late -= maxf(before - left(one), 0.0)


## When the average driver would be there (s after the start), with their head start.
func _due(one: Racer, s: float) -> float:
	var from := 0.0
	var time := HEAD_START
	for k in gates.size() + 1:
		var mark := gates[k] if k < gates.size() else race.length
		if s <= mark:
			return lerpf(time, _closing[one][k], clampf((s - from) / (mark - from), 0.0, 1.0))
		from = mark
		time = _closing[one][k]
	return time


func passed(one: Racer) -> void:
	var given: float = _closing[one][one.gates] - _closing[one][one.gates - 1]
	one.tell("+%d s" % roundi(given), L10n.text("Checkpoint %d of %d") % [one.gates, gates.size()], race.stopwatch)
