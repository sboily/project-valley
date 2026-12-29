class_name LiveWeather
extends Node
## The weather as it is at this very moment along the road, from Open-Meteo.com (CC BY 4.0).
##
## It is asked for only while the player has chosen it, every ten minutes. The question holds the coordinates of the places
## below, always the same, and nothing about the player. Without a network the last answer serves for a while; then
## weather.gd does without.

signal change

const ADDRESS := "https://api.open-meteo.com/v1/forecast"
const PLACES: Array[Array] = [  ## name, kilometre, latitude, longitude, altitude (m)
	["Grenoble", 2.0, 45.175, 5.715, 217.0], ["Séchilienne", 26.0, 45.053, 5.837, 366.0], ["Rioupéroux", 33.6, 45.092, 5.903, 564.0],
	["Le Bourg-d'Oisans", 49.9, 45.060, 6.036, 721.0], ["Barrage du Chambon", 63.5, 45.047, 6.140, 1052.0], ["La Grave", 77.5, 45.045, 6.307, 1482.0],
	["Col du Lautaret", 88.1, 45.035, 6.405, 2056.0], ["Le Monêtier-les-Bains", 101.4, 44.976, 6.510, 1484.0], ["Briançon", 115.0, 44.904, 6.636, 1295.0],
]
const PASS := 6  ## the one of these places that parts the two valleys
const SHOWN: Array[int] = [0, 6, 8]  ## those whose temperature the menu gives
const ASKED: Array[String] = [
	"temperature_2m", "dew_point_2m", "precipitation", "snowfall", "weather_code", "cloud_cover", "cloud_cover_low", "cloud_cover_mid", "visibility",
	"wind_speed_10m", "wind_direction_10m", "freezing_level_height", "snow_depth",
]
const PERIOD := 600.0  ## between two questions (s)
const PATIENCE := 60.0  ## before asking again when there was no answer (s)
const STALE := 3.0 * 3600.0  ## an answer older than this no longer says anything about the present (s)
const MAX_ANSWER := 1 << 17  ## bytes

const DOWNPOUR := 8.0  ## what falls when the rain of the game is at its heaviest (mm per hour)
const DRIZZLE := 0.08  ## the rain of the game when hardly anything falls
const CLOSED := Vector2(60.0, 95.0)  ## share of the sky under low clouds: the grey layer begins to form at the first, and is whole at the second (%)
const RISING := 125.0  ## the clouds begin so much higher for each degree between the temperature and the dew point (m)
const CLOUD_ROOM := Vector2(250.0, 1800.0)  ## the grey layer begins at least, and at most, so high above the ground (m)
const MIDDLE := 2900.0  ## altitude of the clouds that are not low ones (m)
const THICK := 130.0  ## one sees so far in the thickest fog of the game (m)
const HAZY := Vector2(1000.0, 2500.0)  ## one sees so far where the fog is about to vanish (m)
const DAMP := Vector2(1.0, 3.0)  ## no fog when the dew point is further away than this (degrees)
const BELOW_ZERO := 300.0  ## flakes only melt so far under the altitude where it freezes (m)
const FOG_ROOM := 300.0  ## the fog goes at most so much higher than the last place that is in it (m)
const BARE := 2900.0  ## snow line when there is no snow anywhere (m)
const COVERED := 0.02  ## depth from which the snow counts (m)
const SHELTERED := 0.6  ## share of the wind left at the bottom of the valley

var address := OS.get_environment("WEATHER_ADDRESS") if OS.has_environment("WEATHER_ADDRESS") else ADDRESS  ## WEATHER_ADDRESS: for the tests
var file := "" if OS.has_environment("GAME_TEST") else "user://weather.json"  ## the last answer; tests do not touch that of the player
var failed := false  ## the last question had no answer
var snow_limit := BARE  ## altitude of the first patches of snow (m)
var measured_at := 0.0  ## when this weather was measured, see Present.seconds()

var _places: Array[Conditions] = []
var _temperatures: Array[float] = []
var _request := HTTPRequest.new()
var _asking := false
var _wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_request.timeout = 15.0
	_request.body_size_limit = MAX_ANSWER
	_request.max_redirects = 0  # one of them could lead to an address that is not secure
	_request.request_completed.connect(_on_answer)
	add_child(_request)
	if FileAccess.file_exists(file):
		_read(FileAccess.get_file_as_string(file))


## Asks now and then, as long as this weather is the one shown.
func follow(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and not _asking:
		_ask()


func known() -> bool:
	return not _places.is_empty() and absf(Present.seconds() - measured_at) < STALE


## The weather at this kilometre: a bit of that of the two nearest places.
func at(km: float) -> Conditions:
	var next := PLACES.find_custom(func(p: Array) -> bool: return p[1] > km)
	if next <= 0:
		return _places[next]  # before the first one, or after the last one
	return _places[next - 1].blend(_places[next], smoothstep(PLACES[next - 1][1], PLACES[next][1], km))


## What the menu says about it.
func text() -> String:
	if known():
		var here: Array[String] = []
		for i in SHOWN:
			here.append(tr("%s %d °C") % [PLACES[i][0], roundi(_temperatures[i])])
		return tr("Weather data by Open-Meteo.com: %s.") % ", ".join(here)
	if failed:
		return tr("The weather could not be read: meanwhile, it varies on the way. Check the Internet connection.")
	return tr("Asking for the weather in the valley…")


# --------------------------------------------------------------- the question

func _ask() -> void:
	_wait = PERIOD
	if not PackDownload.safe(address) or OS.has_environment("GAME_TEST") and address == ADDRESS:  # tests stay on this computer
		return
	_asking = _request.request(_question(), ["User-Agent: project-valley"]) == OK
	if not _asking:
		_fail()


func _question() -> String:
	var column := func(i: int, digits: int) -> String:
		return ",".join(PLACES.map(func(p: Array) -> String: return String.num(p[i], digits)))
	return "%s?latitude=%s&longitude=%s&elevation=%s&current=%s&wind_speed_unit=ms&timeformat=unixtime&timezone=UTC" % [
		address, column.call(2, 3), column.call(3, 3), column.call(4, 0), ",".join(ASKED)]


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_asking = false
	var answer := body.get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not _read(answer):
		_fail()
		return
	failed = false
	if file != "":
		SafeFile.write(file, answer)
	change.emit()


func _fail() -> void:
	failed = true
	_wait = PATIENCE
	change.emit()


# ----------------------------------------------------------------- the answer

## Takes this answer if it is sound: one weather for each place.
func _read(answer: String) -> bool:
	var parser := JSON.new()
	if parser.parse(answer) != OK or not parser.data is Array or parser.data.size() != PLACES.size():
		return false
	var measures: Array[Dictionary] = []
	for place: Variant in parser.data:
		var current: Variant = place.get("current") if place is Dictionary else null
		if not current is Dictionary or not ["time", "temperature_2m", "cloud_cover"].all(func(k: String) -> bool: return current.get(k) is float):
			return false
		measures.append(current)
	measured_at = measures[0].time
	_places.clear()
	_temperatures.clear()
	for i in PLACES.size():
		_temperatures.append(_number(measures[i], "temperature_2m", -60.0, 60.0, 0.0))
		_places.append(_conditions(PLACES[i][4], measures[i]))
	_part_fog_from_clouds(range(0, PASS + 1))
	_part_fog_from_clouds(range(PASS + 1, PLACES.size()))
	snow_limit = _snow_limit(measures)
	return true


## A measure, within reasonable bounds; some are missing at times.
static func _number(measures: Dictionary, title: String, low: float, high: float, usual: float) -> float:
	var v: Variant = measures.get(title)
	return clampf(v, low, high) if v is float and is_finite(v) else usual


## What was measured at a place of this altitude, in the terms of the game.
static func _conditions(altitude: float, measures: Dictionary) -> Conditions:
	var made := Conditions.new()
	var code := int(_number(measures, "weather_code", 0.0, 99.0, 0.0))  # of the World Meteorological Organization
	var temperature := _number(measures, "temperature_2m", -60.0, 60.0, 10.0)
	var dryness := maxf(temperature - _number(measures, "dew_point_2m", -90.0, 60.0, temperature - 10.0), 0.0)
	var hours := _number(measures, "interval", 60.0, 21600.0, 900.0) / 3600.0
	made.storm = 1.0 if code >= 95 else 0.0
	made.rain = minf(sqrt(_number(measures, "precipitation", 0.0, 500.0, 0.0) / hours / DOWNPOUR), 1.0)
	if code > 50:  # drizzle, rain, snow, showers and storms
		made.rain = maxf(made.rain, DRIZZLE)
	var low := _number(measures, "cloud_cover_low", 0.0, 100.0, 0.0)
	var middle := _number(measures, "cloud_cover_mid", 0.0, 100.0, 0.0)
	made.fair = smoothstep(5.0, 40.0, _number(measures, "cloud_cover", 0.0, 100.0, 0.0))
	made.deck = 1.0 if made.rain > 0.0 else smoothstep(CLOSED.x, CLOSED.y, maxf(low, middle * 0.9))
	made.ceiling = altitude + clampf(dryness * RISING, CLOUD_ROOM.x, CLOUD_ROOM.y)
	if low < 50.0 and made.rain == 0.0:
		made.ceiling = maxf(made.ceiling, MIDDLE)
	var sight := _number(measures, "visibility", 20.0, 1e5, 2e4)
	made.fog = minf(sqrt(THICK / sight), 1.0) * (1.0 - smoothstep(HAZY.x, HAZY.y, sight)) * (1.0 - smoothstep(DAMP.x, DAMP.y, dryness))
	if code == 45 or code == 48:
		made.fog = maxf(made.fog, 0.6)
	made.snow_line = _number(measures, "freezing_level_height", 0.0, 6000.0, 3000.0) - BELOW_ZERO
	if _number(measures, "snowfall", 0.0, 100.0, 0.0) > 0.0 or code in [71, 73, 75, 77, 85, 86]:
		made.snow_line = minf(made.snow_line, altitude)
	var from := deg_to_rad(_number(measures, "wind_direction_10m", 0.0, 360.0, 270.0))
	made.wind = Vector2(-sin(from), cos(from)) * _number(measures, "wind_speed_10m", 0.0, 12.0, 0.0) * SHELTERED
	return made


## Fog lies at the bottom of a valley, up to the first place where one sees far; above such a place, it is the clouds.
func _part_fog_from_clouds(valley: Array) -> void:
	const TRACE := 0.05
	var altitude := func(i: int) -> float: return PLACES[i][4]
	var clear := valley.filter(func(i: int) -> bool: return _places[i].fog < TRACE).map(altitude)
	var top := 0.0
	for i: int in valley:
		var here: Conditions = _places[i]
		if here.fog >= TRACE and clear.any(func(a: float) -> bool: return a < PLACES[i][4]):
			here.ceiling = PLACES[i][4] - 60.0
			here.deck = 1.0
			here.fog = 0.0
		elif here.fog >= TRACE:
			top = maxf(top, PLACES[i][4])
	var above := clear.filter(func(a: float) -> bool: return a > top)
	top += minf(FOG_ROOM, (above.min() - top) * 0.5) if not above.is_empty() else FOG_ROOM
	for i: int in valley:
		_places[i].fog_top = top


## Halfway between the lowest place under the snow and the highest one below it that is not.
static func _snow_limit(measures: Array[Dictionary]) -> float:
	var white := BARE
	for i in PLACES.size():
		if _number(measures[i], "snow_depth", 0.0, 20.0, 0.0) > COVERED:
			white = minf(white, PLACES[i][4])
	if white == BARE:
		return BARE
	var bare := -300.0
	for place in PLACES:
		if place[4] < white:
			bare = maxf(bare, place[4])
	return (white + bare) * 0.5 - 100.0
