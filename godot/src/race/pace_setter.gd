class_name PaceSetter
## How hard the opponents drive, as chosen before the race: at the pace of their level, waiting for the players, or always
## close to them, whatever their level.
##
## Always close: an opponent who has fallen behind asks more and more of their car, more than it can really do if need be
## (car.gd, extra_grip and extra_power), until they are right behind the player. There, and once they have overtaken, they are
## back to the pace of their level: they only pass someone who makes a mistake, and can be caught again. Those who get away wait.
## With two players, each has their own half of the opponents.

enum {STEADY, PATIENT, CLOSE}

const TYRES := 0.84  ## share of the grip beyond which a tyre has to be helped
const BEST_GRIP := 1.08  ## what an opponent can reach, compared with the car of the player
const BEST_POWER := 1.3
const MOST_GRIP := 1.35  ## help that a car may get, at most
const MOST_POWER := 2.2
const SLOWEST := 14.0  ## of the player, to turn a distance into a time (m/s)
const BEHIND := Vector2(0.3, 2.0)  ## the first one behind the player starts to try harder at x, and is at their best after y more (s)
const AHEAD := Vector2(0.5, 3.0)  ## the first one ahead starts to wait at x, and waits the most after y more (s)
const APART := 0.6  ## between one of them and the next (s)
const WAITING := 0.45  ## share of their pace that they give up, at most
const UNSEEN := 0.2  ## far from everyone, they drive faster still by this share, at most
const HARDER := 0.05  ## what the effort gains at each review, ten times a second, and what it loses
const EASIER := 0.15


## What a driver asks of their car: shares of its grip and of its power, and a speed (m/s).
class Limits:
	var grip: float
	var power: float
	var top_speed: float

	func _init(grip_: float, power_: float, top_speed_: float) -> void:
		grip = grip_
		power = power_
		top_speed = top_speed_


## Ten times a second, for an opponent.
static func review(one: Racer, racers: Array[Racer]) -> void:
	one.driver.factor = 1.0
	match int(Settings.value("opponents_pace")):
		PATIENT:
			one.driver.factor = _patience(one, racers)
		CLOSE:
			_stay_close(one, racers)


## Slower when ahead of the players, a little faster when behind.
static func _patience(one: Racer, racers: Array[Racer]) -> float:
	var players := racers.filter(func(x: Racer) -> bool: return not x.is_opponent() and not x.out).map(func(x: Racer) -> float: return x.s)
	if players.is_empty() or one.is_done():
		return 1.0
	var ahead: float = players.max()
	var behind: float = players.min()
	if one.s > ahead:
		return 1.0 - clampf((one.s - ahead - 30.0) / 450.0, 0.0, 0.45)
	if one.s < behind:
		return 1.0 + clampf((behind - one.s - 60.0) / 1500.0, 0.0, 0.12)
	return 1.0


static func _stay_close(one: Racer, racers: Array[Racer]) -> void:
	var players := racers.filter(func(x: Racer) -> bool: return not x.is_opponent() and not x.is_done())
	var wanted := _effort(one, players, racers) if not players.is_empty() and not one.is_done() else 0.0
	one.effort = move_toward(one.effort, wanted, HARDER if wanted > maxf(one.effort, 0.0) else EASIER)
	drive_at(one, maxf(one.effort, 0.0))
	one.driver.factor = 1.0 + WAITING * minf(one.effort, 0.0)
	if one.gliding and one.distance > Opponents.FAR:
		one.driver.factor += UNSEEN * maxf(one.effort, 0.0)


## From -1 (as slow as they can be) to 1 (at their best): what brings this opponent back near the player whom they race
## against, one of these, in turn if there are two. The others who race against the same one are not all at the same place.
static func _effort(one: Racer, players: Array[Racer], racers: Array[Racer]) -> float:
	players.sort_custom(func(a: Racer, b: Racer) -> bool: return a.player.seat < b.player.seat)
	var turn := one.number % players.size()
	var rival := players[turn]
	var gap := rival.s - one.s
	var time := absf(gap) / maxf(rival.driver.v, SLOWEST)
	var between := racers.filter(func(x: Racer) -> bool:
		return x.is_opponent() and not x.is_done() and x.number % players.size() == turn and (x.s - one.s) * (rival.s - x.s) > 0.0).size()
	var limits := BEHIND if gap > 0.0 else AHEAD
	return clampf((time - limits.x - APART * between) / limits.y, 0.0, 1.0) * signf(gap)


## Between the pace of their level (0) and their best (1). What the car cannot do, it is given on the quiet.
static func drive_at(one: Racer, share: float) -> void:
	var grip := lerpf(one.level.grip, maxf(one.best.grip, one.level.grip), share)
	var power := lerpf(one.level.power, maxf(one.best.power, one.level.power), share)
	one.car.extra_grip = clampf(grip / TYRES, 1.0, MOST_GRIP) if share > 0.0 else 1.0
	one.car.extra_power = clampf(power, 1.0, MOST_POWER)
	one.driver.share = grip if share == 0.0 else minf(grip, TYRES)
	one.driver.push = minf(power, 1.0)
	one.driver.top_speed = lerpf(one.level.top_speed, maxf(one.best.top_speed, one.level.top_speed), share)
