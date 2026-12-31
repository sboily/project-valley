class_name Elimination
extends RaceRules
## A race with many cars where the last ones are out at each checkpoint: as soon as enough racers have passed it, it
## closes behind them. The few who are left race for the finish.

const CARS: Array[int] = [12, 16, 20, 24]  ## at the start, players included
const CARS_OUT: Array[int] = [2, 3, 4, 5, 6]  ## at each checkpoint
const FINALISTS := 4  ## in the last stretch
const SHORTEST := 500.0  ## between two checkpoints (m)

var places: Array[int] = []  ## how many may go on, at each checkpoint
var _through: Array[int] = []  ## how many have passed each one


func _init(of_race: Race) -> void:
	super(of_race)
	kind = ELIMINATION


## How many racers may go on, at each checkpoint. A short road has fewer of them: more racers are then out at each.
static func plan(cars: int, cars_out: int, length: float) -> Array[int]:
	var too_many := float(cars - FINALISTS)
	var count := ceili(too_many / cars_out)
	var most := maxi(floori(length / SHORTEST) - 1, 1)
	var found: Array[int] = []
	for k in range(1, mini(count, most) + 1):
		found.append(maxi(cars - cars_out * k, FINALISTS) if count <= most else cars - roundi(too_many * k / most))
	return found


func opponents() -> int:
	return int(Settings.value("race_cars")) - race.world.players.size()


## Neither first nor last: with so many cars, the last row would be out before it could overtake anyone.
func opponents_in_front() -> int:
	return opponents() * 2 / 3


func prepare() -> void:
	places = plan(Settings.value("race_cars"), Settings.value("race_cars_out"), race.length)
	_through.resize(places.size())
	_through.fill(0)
	_spread_out(places.size())


func gate_text(gate: int) -> String:
	return L10n.text("The first %d go on") % places[gate]


## The place of this racer lets them through the next checkpoint. There is none after the last.
func is_safe(one: Racer) -> bool:
	return one.gates >= places.size() or one.rank <= places[one.gates]


func passed(one: Racer) -> void:
	var gate := one.gates - 1
	_through[gate] += 1
	if one.player:
		one.tell(L10n.text("Checkpoint %d of %d") % [one.gates, places.size()], _standing(one, _through[gate]), race.stopwatch)
	if _through[gate] == places[gate]:
		_close(gate)


## "14th: 2 places to spare". place: in the order of this checkpoint.
func _standing(one: Racer, place: int) -> String:
	if one.gates == places.size():
		return L10n.text("You are in the final")
	var spare := places[one.gates - 1] - place
	var rank := L10n.ordinal(place)
	return L10n.text("%s, just in time") % rank if spare == 0 else L10n.text("%s, you go on") % rank


## Everyone who has not passed this checkpoint is out, the best placed of them first.
func _close(gate: int) -> void:
	race.rank_all()
	for one in race.racers.duplicate():
		if one.gates <= gate and not one.is_done():
			race.put_out(one)
			var place := L10n.ordinal(one.rank)
			one.tell(L10n.text("You are out"), L10n.text("%s of %d: checkpoint %d has closed") % [place, race.racers.size(), gate + 1], INF)
