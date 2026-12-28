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
var gliding := false  ## opponent far from everyone: moves without physics
var stuck := 0.0  ## how long they have been stuck, or off the road (s)
var ghostly := 0.0  ## time during which they still pass through the others, to get clear (s)
var parking := 0.0  ## once finished, where to stop (m after the start line)
var off := false  ## a player has left the course
var wrong_way := 0.0  ## how long they have been driving the wrong way (s)


func is_opponent() -> bool:
	return player == null


func has_finished() -> bool:
	return time >= 0.0


## Order of the race: those who finished first, in order of time; then from furthest ahead to furthest behind.
static func is_ahead(a: Racer, b: Racer) -> bool:
	if a.has_finished() and b.has_finished():
		return a.time < b.time
	return a.has_finished() if a.has_finished() != b.has_finished() else a.s > b.s
