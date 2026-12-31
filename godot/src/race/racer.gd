class_name Racer
extends RefCounted
## Someone in a race, player or opponent: who they are, their car, and where they have got to.

var name := ""
var tint := Color.WHITE  ## on screen
var player: Player  ## nothing for an opponent
var car: Car
var driver: Driver  ## knows where they are on the road; an opponent's also drives
var alone := false  ## driven by their autopilot: the opponents, and the players in the tests
var s := 0.0  ## distance from the start line (m)
var time := -1.0  ## finishing time (s), negative while still racing
var estimated := false  ## the race stopped before they finished: time computed from their pace
var rank := 1
var skill := 1.0
var reaction := 0.0  ## reaction time at the start (s)
var gliding := false  ## opponent far from the players, or among many: moves without physics
var distance := 0.0  ## of an opponent, to the nearest player (m)
var nearer := 0  ## how many opponents are nearer to the players than this one
var stuck := 0.0  ## how long they have been stuck, or off the road (s)
var ghostly := 0.0  ## time during which they still pass through the others, to get clear (s)
var parking := 0.0  ## once finished, where to stop (m after the start line)
var off := false  ## a player has left the course
var wrong_way := 0.0  ## how long they have been driving the wrong way (s)
var gates := 0  ## checkpoints they have passed
var spared := 0.0  ## road that a player did not drive, because they were brought closer to the other one (m)
var late := 0.0  ## added to their time for it, against the clock (s)
var number := 0  ## of an opponent: whom they race against when there are two players, see pace_setter.gd
var level: PaceSetter.Limits  ## what an opponent of the chosen level asks of their car
var best: PaceSetter.Limits  ## the most that they may ask of it, more than it can really do
var effort := 0.0  ## of an opponent who adapts to the player: from -1 (waits for them) to 1 (at their best)
var out := false  ## out of the race before the finish, see race_rules.gd; their rank no longer changes
var gone := false  ## out, and their car is no longer on the road
var news: Array[String] = ["", ""]  ## what has just happened to them, big then small, for the screen
var news_until := -INF  ## on the stopwatch (s)
var _choice_wait := 0.0


func is_opponent() -> bool:
	return player == null


func has_finished() -> bool:
	return time >= 0.0


## Nothing more can happen to them: they have finished, or they are out.
func is_done() -> bool:
	return out or has_finished()


## Shows them something, for a while after "now" on the stopwatch.
func tell(big: String, small: String, now: float) -> void:
	news = [big, small]
	news_until = now + RaceRules.NEWS


## True when it is time to choose again where to pass, every "rhythm" seconds: each racer in their turn, not all of them
## during the same step.
func is_due(delta: float, rhythm: float) -> bool:
	_choice_wait -= delta
	if _choice_wait > 0.0:
		return false
	_choice_wait += rhythm
	return true


## Their turn, from 0 (now) to 1 (just before the next one).
func wait_for_turn(share: float, rhythm: float) -> void:
	_choice_wait = share * rhythm


## Order of the race: those who finished first, in order of time; then from furthest ahead to furthest behind; then those
## who are out, the last to go first.
static func is_ahead(a: Racer, b: Racer) -> bool:
	if a.out or b.out:
		return a.rank < b.rank if a.out and b.out else b.out
	if a.has_finished() and b.has_finished():
		return a.time < b.time
	return a.has_finished() if a.has_finished() != b.has_finished() else a.s > b.s
