class_name Trip
extends RefCounted
## The figures of one trip, from the moment a player drives off until they go elsewhere, change car, finish a race or quit.
## A Trip also holds the total of several others.

const SUMS: Array[String] = ["count", "distance", "duration", "litres", "climb", "brakings", "impacts", "breakdowns", "spent"]
const HIGHEST: Array[String] = ["top_speed", "hardest"]
const RESULTS: Array[String] = ["rank", "racers", "race_time"]
const TEXTS: Array[String] = ["began", "car", "from", "to", "race"]
const LONGEST_TEXT := 80  ## read from the file (characters)
const SAMPLES := 240  ## places at most where the altitude and the speed are kept
const FIRST_STEP := 25.0  ## between two of them, on a short trip (m)

var count := 1.0  ## trips added up here
var distance := 0.0  ## (m)
var duration := 0.0  ## time spent moving (s)
var litres := 0.0  ## really burnt: the "fuel" setting only empties the tank faster
var climb := 0.0  ## all the climbs added up (m)
var brakings := 0.0  ## hard ones
var impacts := 0.0  ## those that can damage a car
var breakdowns := 0.0  ## out of fuel, or after a collision
var spent := 0.0  ## at the pumps and in the garages (€)
var top_speed := 0.0  ## (m/s)
var hardest := 0.0  ## change of speed in the hardest impact (m/s)

var seat := 0  ## 0: player 1; 1: player 2
var began := ""  ## date and time of this computer: 2026-12-30T17:45:00
var car := ""  ## key in garage.gd
var from := ""  ## names of the places
var to := ""
var race := ""  ## its name as in courses.gd, if it was one
var rank := 0.0  ## in this race; 0: it was not finished
var racers := 0.0
var race_time := 0.0  ## (s)

var step := FIRST_STEP  ## between two samples (m)
var heights: Array[float] = []  ## altitude at each sample (m)
var speeds: Array[float] = []  ## (m/s)


## An empty total.
static func total() -> Trip:
	var sum := Trip.new()
	sum.count = 0.0
	return sum


func add(other: Trip) -> void:
	for figure in SUMS:
		set(figure, get(figure) + other.get(figure))
	for figure in HIGHEST:
		set(figure, maxf(get(figure), other.get(figure)))


## The very same trip, written down twice.
func is_twin_of(other: Trip) -> bool:
	return began != "" and began == other.began and to_dictionary() == other.to_dictionary()


func average_speed() -> float:
	return distance / maxf(duration, 1.0)


## Litres per 100 km.
func consumption() -> float:
	return litres / maxf(distance, 1.0) * 1e5


## Keeps the altitude and the speed of this place, if the last one kept is far enough. A long trip keeps them further apart.
func sample(height: float, speed: float) -> void:
	if distance < heights.size() * step:
		return
	heights.append(height)
	speeds.append(speed)
	if heights.size() > SAMPLES:
		step *= 2.0
		heights = _one_in_two(heights)
		speeds = _one_in_two(speeds)


static func _one_in_two(values: Array[float]) -> Array[float]:
	var kept: Array[float] = []
	for i in range(0, values.size(), 2):
		kept.append(values[i])
	return kept


# ------------------------------------------------------------------ in the file

func to_dictionary() -> Dictionary:
	var d := {}
	for figure: String in SUMS + HIGHEST + RESULTS:
		if get(figure) != 0.0:
			d[figure] = snappedf(get(figure), 0.01)
	for text in TEXTS:
		if get(text) != "":
			d[text] = get(text)
	if seat > 0:
		d.seat = seat
	if not heights.is_empty():
		d.step = step
		d.heights = heights.map(func(h: float) -> int: return roundi(h))
		d.speeds = speeds.map(func(v: float) -> float: return snappedf(v, 0.1))
	return d


## Whatever makes no sense is left out: the file may be damaged, or come from another version of the game.
static func from_dictionary(d: Dictionary) -> Trip:
	var trip := total()
	for figure: String in SUMS + HIGHEST + RESULTS:
		trip.set(figure, _number(d.get(figure)))
	for text in TEXTS:
		trip.set(text, str(d[text]).left(LONGEST_TEXT) if d.get(text) is String else "")
	trip.seat = clampi(int(_number(d.get("seat"))), 0, 1)
	trip.step = maxf(_number(d.get("step")), FIRST_STEP)
	if d.get("heights") is Array and d.get("speeds") is Array and d.heights.size() == d.speeds.size():
		trip.heights.assign(d.heights.slice(0, SAMPLES).map(_number))
		trip.speeds.assign(d.speeds.slice(0, SAMPLES).map(_number))
	return trip


static func _number(v: Variant) -> float:
	return maxf(float(v), 0.0) if (v is float or v is int) and is_finite(v) else 0.0
