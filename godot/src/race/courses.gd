class_name Courses
extends RefCounted
## The races one can choose, and their length and climb.

## Start and finish in kilometres, on straights that are wide and outside tunnels. A start further than the finish
## means driving towards Grenoble. branch: side road that has to be there (branches.gd); the kilometres are then its own.
const RACES: Array[Dictionary] = [
	{key = "monetier", name = "Through Le Monêtier", from = 99.6, to = 102.8},
	{key = "commeres", name = "The Commères climb", from = 53.0, to = 58.42},
	{key = "lautaret", name = "Climb to the Lautaret", from = 77.7, to = 87.78},
	{key = "la_grave", name = "Descent to La Grave", from = 87.78, to = 77.7},
	{key = "galibier", name = "Climb of the Col du Galibier", branch = "galibier", from = 0.2, to = 8.49},
	{key = "guisane", name = "Descent to Le Monêtier", from = 88.65, to = 100.7},
	{key = "oisans", name = "From Le Bourg-d'Oisans to La Grave", from = 50.6, to = 76.88},
	{key = "granon", name = "Climb of the Col du Granon", branch = "granon", from = 0.5, to = 11.6},
	{key = "serre_chevalier", name = "From Le Monêtier to Briançon", from = 102.52, to = 115.42},
	{key = "grenoble_briancon", name = "The whole route", from = 1.2, to = 115.42},
	{key = CUSTOM, name = "Custom"},  ## from one village to another, as chosen
]
const CUSTOM := "custom"

var _world: World


func _init(world: World) -> void:
	_world = world


## The chosen race: key, name, choice (its key in RACES), from, to and km in kilometres, climb in metres, open (its scenery
## is there).
func describe(choice: String) -> Dictionary:
	var race: Dictionary = RACES.filter(func(r: Dictionary) -> bool: return r.key == choice)[0]
	var key := choice
	var from: float = race.get("from", 0.0)
	var to: float = race.get("to", 0.0)
	if race.has("branch"):
		var road := _world.branches.find(race.branch)
		if road == null:
			return {key = key, name = race.name, choice = choice, from = from, to = to, km = absf(to - from), climb = 0, open = false}
		from += road.first * _world.road_path.spacing / 1000.0
		to += road.first * _world.road_path.spacing / 1000.0
	if choice == CUSTOM:
		key = "custom_%s_%s" % [Settings.value("custom_from"), Settings.value("custom_to")]
		from = good_place(_place_km(Settings.value("custom_from")))
		to = good_place(_place_km(Settings.value("custom_to")))
	return {
		key = key, name = race.name, choice = choice, from = from, to = to, km = absf(to - from),
		climb = roundi(_height_at(to) - _height_at(from)), open = _world.closures.stretch_open(from, to),
	}


## Side road whose scenery is missing for this race; nothing if it is there, or if the race needs none.
func missing_branch(choice: String) -> String:
	var race: Dictionary = RACES.filter(func(r: Dictionary) -> bool: return r.key == choice)[0]
	var branch: String = race.get("branch", "")
	return branch if branch != "" and _world.branches.find(branch) == null else ""


## The race of a saved record: its name and its length (km); nothing if it no longer exists.
func recorded(key: String) -> Dictionary:
	if RaceRules.MARK in key:  # run another way: "Through Le Monêtier, elimination"
		var race := recorded(key.get_slice(RaceRules.MARK, 0))
		var kind := RaceRules.RECORDS.find(key.get_slice(RaceRules.MARK, 1))
		if race.is_empty() or kind < 0:
			return {}
		return race.merged({name = "%s, %s" % [race.name, L10n.text(RaceRules.NAMES[kind]).to_lower()]}, true)
	for race in RACES:
		if race.key == key and key != CUSTOM:
			return {name = TranslationServer.translate(race.name), km = absf(race.to - race.from)}
	var ends := key.trim_prefix(CUSTOM + "_").split("_")
	if not key.begins_with(CUSTOM + "_") or ends.size() != 2:
		return {}
	return {name = "%s → %s" % [ends[0], ends[1]], km = absf(good_place(_place_km(ends[1])) - good_place(_place_km(ends[0])))}


## The choices saved by another version of the game may no longer exist.
static func forget_unknown_choices() -> void:
	if not RACES.any(func(r: Dictionary) -> bool: return r.key == Settings.value("race_id")):
		Settings.note("race_id", Settings.VALUES.race_id)
	if not Settings.value("level") in range(Opponents.LEVELS.size()):
		Settings.note("level", Settings.VALUES.level)
	if not Settings.value("opponents") in range(1, Opponents.MOST + 1):
		Settings.note("opponents", Settings.VALUES.opponents)
	if not Settings.value("race_kind") in range(RaceRules.NAMES.size()):
		Settings.note("race_kind", Settings.VALUES.race_kind)
	if not int(Settings.value("race_cars")) in Elimination.CARS:
		Settings.note("race_cars", Settings.VALUES.race_cars)
	if not int(Settings.value("race_cars_out")) in Elimination.CARS_OUT:
		Settings.note("race_cars_out", Settings.VALUES.race_cars_out)


func _height_at(km: float) -> float:
	return _world.points[clampi(roundi(km * 1000.0 / _world.road_path.spacing), 0, _world.points.size() - 1)].y


## From where to where a custom race can go: the places of the route.
func places() -> Array:
	return _world.villages().filter(func(place: Dictionary) -> bool: return _world.stretches[0].holds(int(place.point)))


func _place_km(place: String) -> float:
	for village: Dictionary in places():
		if village.name == place:
			return village.km
	return places()[0].km


## A good place for a start line, a finish line or a checkpoint, less than "reach" kilometres away: straight, wide, in the
## open.
func good_place(km: float, reach := 1.0) -> float:
	var road := _world.road_path
	var ends := road.road_at(km * 1000.0 / road.spacing)
	var first := maxi(roundi((km - reach) * 1000.0 / road.spacing), ends.x + 20)
	var last := mini(roundi((km + reach) * 1000.0 / road.spacing), ends.y - 39)
	var lowest := INF
	var found := km
	for i in range(first, last, 2):
		var here := i * road.spacing / 1000.0
		var score := absf(here - km) * 1.2
		for k in range(-6, 7, 2):
			score += absf(road.curvature(RoadPath.CLOSED, i + k)) * 12.0 + maxf(3.4 - road.half_width(i + k), 0.0) * 0.2
		for tunnel: Array in _world.route.tunnels:
			if here > tunnel[0] - 0.09 and here < tunnel[1] + 0.09:
				score += 9.0
		if score < lowest:
			lowest = score
			found = here
	return found
