class_name VoyageLog
extends RefCounted
## One journey to the chalet, as its file keeps it: where it began, the stages that are behind, the figures of all its drives added up, and
## how the car was when it stopped.

const MOMENT: Array[String] = ["hour", "distance", "duration"]  ## what is kept of the arrival at a stage
const NUMBERS: Array[String] = ["start_km", "km", "hour", "litres"]
const TEXTS: Array[String] = ["from", "here", "car"]
const MOST_PHOTOS := 20

var trip := Trip.new()
var from := ""  ## name of the place where it began
var start_km := 0.0  ## of the route, as the next one
var km := 0.0  ## where the car is, or stopped
var passed: Array[Dictionary] = []  ## stage: its number in stages.gd; hour: on the clock; distance (m) and duration (s) since the departure
var next := 0  ## number of the next stage
var photos: Array[Dictionary] = []  ## place: name in photo_stops.gd; file: in photo_album.gd; car: its key; hour: on the clock; distance (m)

var spot := {}  ## where the car stopped: position, heading, half_width
var here := ""  ## name of this place
var car := ""  ## key in garage.gd
var hour := 9.0
var season := 0
var weather := 0
var litres := 0.0  ## in the tank


## The number of the stage towards which one drives, counted from the departure, and how many there are.
func count() -> Vector2i:
	var first := Stages.after(start_km)
	return Vector2i(mini(next, Stages.LIST.size() - 1) - first + 1, Stages.LIST.size() - first)


func left_to_next() -> float:
	return Stages.left_to(mini(next, Stages.LIST.size() - 1), km)


func left() -> float:
	return Stages.left_to(Stages.LIST.size() - 1, km)


## On arriving at a stage.
func note(stage: int, clock: float) -> void:
	passed.append({stage = stage, hour = clock, distance = trip.distance, duration = trip.duration})
	next = stage + 1


## A picture has been taken there.
func add_photo(place: String, file: String, clock: float, key: String) -> Dictionary:
	var photo := {place = place, file = file, car = key, hour = clock, distance = trip.distance}
	photos.append(photo)
	return photo


func has_photo(place: String) -> bool:
	return photos.any(func(photo: Dictionary) -> bool: return photo.place == place)


# ------------------------------------------------------------------ in the file

func to_dictionary() -> Dictionary:
	var d := {trip = trip.to_dictionary(), passed = passed, photos = photos, next = next, season = season, weather = weather}
	for key: String in NUMBERS + TEXTS:
		d[key] = get(key)
	if not spot.is_empty():
		d.spot = {position = _list(spot.position), heading = _list(spot.heading), half_width = spot.half_width}
	return d


## Nothing if it makes no sense: the file may be damaged, or come from another version of the game.
static func from_dictionary(d: Dictionary) -> VoyageLog:
	var one := VoyageLog.new()
	if not d.get("trip") is Dictionary:
		return null
	one.trip = Trip.from_dictionary(d.trip)
	for key in NUMBERS:
		one.set(key, maxf(_number(d.get(key)), 0.0))
	for key in TEXTS:
		one.set(key, str(d[key]).left(Trip.LONGEST_TEXT) if d.get(key) is String else "")
	if not Garage.has(one.car):
		return null
	one.hour = fposmod(one.hour, 24.0)
	one.season = clampi(int(_number(d.get("season"))), 0, Settings.SEASONS.size() - 1)
	one.weather = clampi(int(_number(d.get("weather"))), 0, Settings.WEATHERS.size() - 1)
	one.next = clampi(int(_number(d.get("next"))), Stages.after(one.start_km), Stages.LIST.size())
	for moment: Variant in d.passed if d.get("passed") is Array else []:
		if moment is Dictionary and int(_number(moment.get("stage"))) < Stages.LIST.size():
			var kept := {stage = maxi(int(_number(moment.get("stage"))), 0)}
			for figure in MOMENT:
				kept[figure] = _number(moment.get(figure))
			one.passed.append(kept)
	for photo: Variant in d.photos if d.get("photos") is Array else []:
		if photo is Dictionary and photo.get("place") is String and photo.get("file") is String and one.photos.size() < MOST_PHOTOS:
			one.photos.append({
				place = photo.place.left(Trip.LONGEST_TEXT), file = photo.file.get_file(), car = str(photo.get("car", "")),
				hour = fposmod(_number(photo.get("hour")), 24.0), distance = maxf(_number(photo.get("distance")), 0.0),
			})
	one.spot = _place(d.get("spot"))
	return one


static func _place(v: Variant) -> Dictionary:
	if not v is Dictionary:
		return {}
	var position := _vector(v.get("position"))
	var heading := _vector(v.get("heading"))
	if position == Vector3.INF or heading == Vector3.INF or heading.length() < 0.5:
		return {}
	return {position = position, heading = heading.normalized(), half_width = _number(v.get("half_width"))}


static func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _vector(v: Variant) -> Vector3:
	if not v is Array or v.size() != 3 or not v.all(func(x: Variant) -> bool: return x is float and is_finite(x)):
		return Vector3.INF
	return Vector3(v[0], v[1], v[2])


static func _number(v: Variant) -> float:
	return float(v) if (v is float or v is int) and is_finite(v) else 0.0
