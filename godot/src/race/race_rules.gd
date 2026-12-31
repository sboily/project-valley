class_name RaceRules
extends RefCounted
## What makes someone win a race, or puts them out of it. Here, the usual race: the first at the finish wins. The other
## kinds, with checkpoints along the road: elimination.gd and against_the_clock.gd.

enum {USUAL, ELIMINATION, CLOCK}

const NAMES: Array[String] = ["First to the finish", "Elimination", "Against the clock"]
const RECORDS: Array[String] = ["", "elimination", "clock"]  ## what tells their best times apart, after the key of the race
const MARK := "+"  ## between the two
const SPREAD := 0.2  ## a checkpoint may leave its even place by this share of a stretch, for a better one
const FURTHEST := 600.0  ## and by this at most (m)
const NEWS := 2.6  ## how long the news of a checkpoint stays on the screen (s)

var kind := USUAL
var race: Race
var gates: Array[float] = []  ## the checkpoints, the finish not included (m after the start line)


func _init(of_race: Race) -> void:
	race = of_race


static func chosen(for_race: Race) -> RaceRules:
	match int(Settings.value("race_kind")):
		ELIMINATION:
			return Elimination.new(for_race)
		CLOCK:
			return AgainstTheClock.new(for_race)
	return RaceRules.new(for_race)


## Key of the best times of a race run that way.
static func record_key(race_key: String, of_kind: int) -> String:
	return race_key if of_kind == USUAL else race_key + MARK + RECORDS[of_kind]


## What the checkpoints do, in one sentence; nothing in the usual race. km: length of the race.
static func outline(of_kind: int, km: float) -> String:
	match of_kind:
		ELIMINATION:
			var places := Elimination.plan(Settings.value("race_cars"), Settings.value("race_cars_out"), km * 1000.0)
			return L10n.text("Cars left after each checkpoint: %s") % ", ".join(places.map(func(n: int) -> String: return str(n)))
		CLOCK:
			var count := AgainstTheClock.how_many(km * 1000.0)
			return L10n.plural("%d checkpoint, which gives you more time", "%d checkpoints, each one gives you more time", count) % count
	return ""


## Who the players are about to face, and at what level.
static func field(of_kind: int) -> String:
	var level := L10n.text(Opponents.LEVELS[Settings.value("level")].name).to_lower()
	match of_kind:
		ELIMINATION:
			return L10n.text("%d cars, level: %s") % [Settings.value("race_cars"), level]
		CLOCK:
			return L10n.text("%s, level: %s") % [L10n.text(NAMES[CLOCK]), level]
	var n: int = Settings.value("opponents")
	return L10n.plural("%d opponent, level: %s", "%d opponents, level: %s", n) % [n, level]


# ------------------------------------------------------------------ to be answered by each kind

func opponents() -> int:
	return Settings.value("opponents")


## How many opponents are in front of the players on the grid.
func opponents_in_front() -> int:
	return opponents()


## The race is known: from where to where. Chooses the places of the checkpoints.
func prepare() -> void:
	pass


## Everyone is on the grid.
func line_up() -> void:
	pass


## During the race, at every physics step.
func step() -> void:
	pass


## This racer has just passed the checkpoint that they were heading for.
func passed(_one: Racer) -> void:
	pass


## This player has just been brought closer to the other one: they did not drive what lies between that place (m after the
## start line) and where they are now.
func carried(_one: Racer, _from: float) -> void:
	pass


func gives_points() -> bool:
	return true


## Written under the number of a checkpoint, on its gantry.
func gate_text(_gate: int) -> String:
	return ""


# ------------------------------------------------------------------ the checkpoints

## The next one of this racer, or the finish (m after the start line).
func aim(one: Racer) -> float:
	return gates[one.gates] if one.gates < gates.size() else race.length


## So many checkpoints at equal distances, each one moved a little to where the road is straight and wide.
func _spread_out(how_many: int) -> void:
	var stretch := race.length / (how_many + 1)
	var reach := minf(stretch * SPREAD, FURTHEST) / 1000.0
	gates.clear()
	for k in range(1, how_many + 1):
		var km: float = race.spec.from + race.direction * stretch * k / 1000.0
		gates.append(absf(race.courses.good_place(km, reach) - race.spec.from) * 1000.0)
