extends "res://tests/support/game_test.gd"
## The real weather, from a small web server held by this test: what is asked, how measures become a weather of the game,
## unsound answers, no network. Then the time that it is now in the valley. Nothing goes out on the network.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --script res://tests/live_weather.gd

const WebServer := preload("res://tests/support/web_server.gd")
const PORT := 8768
const PATH := "/v1/forecast"
const REAL := 9  ## indices in Settings.WEATHERS
const CHANGING := 8
const LIVE := 5  ## indices in Settings.TIME_RATES
const REAL_TIME := 1
const WINTER_EVENING := 1798565400  ## 29 December 2026, 17:30 universal time
const SUMMER_NOON := 1782900000  ## 1 July 2026, 10:00 universal time
const LONGEST := 20.0  ## wait for an answer (s)
const GRENOBLE := 0  ## places of LiveWeather
const PLAIN := 3
const LAUTARET := 6
const MONETIER := 7
const FAR := 40000.0  ## visibility (m)

var server := WebServer.new()
var weather: Node
var live: Node


func run() -> void:
	OS.set_environment("NOW", str(WINTER_EVENING))
	verify("web server of the test", server.start(PORT))
	open_world(3.0)
	await wait_for_scenery()
	weather = world.weather
	live = weather.live
	verify("nothing is asked as long as this weather is not chosen", live.address.begins_with("https://") and not live._asking and server.asked.is_empty())
	live.address = server.address(PATH)
	await _do_without_network()
	await _ask()
	_read_measures()
	_refuse_unsound_answers()
	await _see_the_snow()
	await _grow_old()
	await _live_now()
	server.stop()


# ----------------------------------------------------------------- answers

## A fine day everywhere, changed by what is given: place -> measures.
func _answer(changes := {}) -> String:
	var all := []
	for i in live.PLACES.size():
		var current := {
			time = _now(), interval = 900, temperature_2m = 8.0, dew_point_2m = -4.0, precipitation = 0.0, snowfall = 0.0, weather_code = 0, cloud_cover = 0,
			cloud_cover_low = 0, cloud_cover_mid = 0, visibility = FAR, wind_speed_10m = 2.0, wind_direction_10m = 270, freezing_level_height = 2500.0, snow_depth = 0.0}
		current.merge(changes.get(i, {}), true)
		all.append({current = current})
	return JSON.stringify(all)


func _now() -> int:
	return int(OS.get_environment("NOW"))


func _publish(changes := {}) -> void:
	server.files[PATH] = _answer(changes).to_utf8_buffer()


## Asks again at once, and waits for what comes of it.
func _ask_again() -> void:
	var answers := [0]
	var count := func() -> void: answers[0] += 1
	live.change.connect(count)
	live._wait = 0.0
	var end := Time.get_ticks_msec() + LONGEST * 1000.0
	while answers[0] == 0 and Time.get_ticks_msec() < end:
		server.serve()
		await process_frame
	live.change.disconnect(count)
	await frames(2)


func _do_without_network() -> void:
	settings.adjust("weather", REAL)  # the server does not know this file yet
	await _ask_again()
	verify("no answer: the weather varies on the way", live.failed and not live.known() and weather.at(34.0).rain == 1.0 and weather.at(110.0).rain == 0.0)
	verify("the menu says so: %s" % live.text(), "varies" in live.text())
	verify("it asks again before long", live._wait <= 60.0)


func _ask() -> void:
	server.asked.clear()
	_publish()
	await _ask_again()
	var asked: String = server.asked[0]
	verify("the weather arrives", live.known() and not live.failed and server.asked.size() == 1)
	verify("one question for the nine places, always the same", asked.count("45.175,45.053") == 1 and "elevation=217,366" in asked and asked.get_slice(" ", 0) == live._question().trim_prefix(server.address("")))
	verify("a clear sky everywhere", range(0, 116, 5).all(func(km: int) -> bool: return weather.at(km).rain == 0.0 and weather.at(km).deck == 0.0))
	verify("the source is named: %s" % live.text(), "Open-Meteo.com" in live.text() and "Grenoble 8" in live.text())
	server.asked.clear()
	await seconds(30.0)
	verify("then nothing more is asked for ten minutes", server.asked.is_empty() and live._wait > 500.0)


func _read_measures() -> void:
	var wet := {temperature_2m = 6.0, dew_point_2m = 5.0, precipitation = 2.0, weather_code = 63, cloud_cover = 100, cloud_cover_low = 100}
	live._read(_answer({GRENOBLE: wet}))
	var there: RefCounted = weather.at(1.0)
	verify("8 mm an hour in Grenoble: a downpour under a low grey sky", there.rain == 1.0 and there.deck == 1.0 and there.ceiling < 600.0)
	verify("halfway to the next place, a bit of both", weather.at(14.0).rain > 0.4 and weather.at(14.0).rain < 0.6)
	verify("and nothing further on", weather.at(26.0).rain == 0.0)
	verify("the west wind carries the rain eastwards", there.wind.x > 1.0 and absf(there.wind.y) < 0.01)
	live._read(_answer({GRENOBLE: {weather_code = 51, cloud_cover_low = 100}}))
	verify("drizzle: just a few drops", weather.at(1.0).rain > 0.05 and weather.at(1.0).rain < 0.15)
	live._read(_answer({PLAIN: wet.merged({weather_code = 95}, true)}))
	verify("a storm where it is measured, and only there", live._places[PLAIN].storm == 1.0 and live._places[MONETIER].storm == 0.0)
	live._read(_answer({LAUTARET: wet.merged({snowfall = 1.0, weather_code = 75}, true)}))
	verify("snowflakes at the pass", weather.at(88.1).rain == 1.0 and weather.at(88.1).snow_line <= 2056.0)

	var fog := {visibility = 150.0, dew_point_2m = 7.8}
	var foggy := {}
	for i in PLAIN + 1:
		foggy[i] = fog
	live._read(_answer(foggy))
	verify("fog up to Le Bourg-d'Oisans, top at %d m" % weather.at(47.0).fog_top, weather.at(47.0).fog > 0.8 and weather.at(47.0).fog_top > 740.0 and weather.at(47.0).fog_top < 1052.0)
	verify("none higher up, nor in the other valley", weather.at(63.5).fog == 0.0 and weather.at(101.4).fog == 0.0)
	live._read(_answer({GRENOBLE: {visibility = 150.0}}))
	verify("dry air: a short visibility is not fog", weather.at(1.0).fog == 0.0)
	live._read(_answer({LAUTARET: fog}))
	verify("fog at the pass alone: it is in the clouds", weather.at(88.1).fog == 0.0 and weather.at(88.1).deck == 1.0 and weather.at(88.1).ceiling < 2056.0)


func _refuse_unsound_answers() -> void:
	live._read(_answer())
	for text: String in ["", "<html>", "[]", "{}", "[1,2,3,4,5,6,7,8,9]", _answer({3: {cloud_cover = "many"}}), _answer({3: {temperature_2m = null}})]:
		verify("refused: %s" % text.left(20), not live._read(text) and live.known())
	verify("missing measures are done without", live._read(_answer({0: {visibility = null, snow_depth = null, freezing_level_height = null}})))
	verify("absurd ones are brought back to reason", live._read(_answer({0: {precipitation = 1e30, wind_speed_10m = -5e9}})) and weather.at(1.0).rain == 1.0 and weather.at(1.0).wind.length() < 10.0)


# ------------------------------------------------------------------ effects

func _see_the_snow() -> void:
	settings.adjust("season", 2)
	_publish({LAUTARET: {snow_depth = 0.8}})
	await _ask_again()
	var season: Node = world.season
	verify("snow at the pass only: it begins at %d m" % season.snow_line(), season.snow_line() > 1484.0 and season.snow_line() < 2056.0)
	verify("the pass is white, not Le Monêtier", season.snow_coat(2056.0) > 0.3 and season.snow_coat(1484.0) < 0.0)
	settings.adjust("weather", 0)
	verify("another weather: the snow line that was chosen is back", season.snow_line() == settings.SNOWS[settings.value("snow")][1])
	settings.adjust("weather", REAL)
	settings.adjust("season", 0)


func _grow_old() -> void:
	verify("the answer still serves after an hour without a network", _known_after(3600))
	verify("no longer after a night", not _known_after(12 * 3600))
	await frames(2)


func _known_after(duration: int) -> bool:
	OS.set_environment("NOW", str(WINTER_EVENING + duration))
	var is_known: bool = live.known()
	OS.set_environment("NOW", str(WINTER_EVENING))
	return is_known


# ----------------------------------------------------------------- the time

func _live_now() -> void:
	settings.adjust("weather", 0)
	var day_cycle: Node = world.day_cycle
	verify("an hour chosen by the player, in summer", day_cycle.hour == 15.5 and day_cycle.day_of_year() == 222)
	world.menu._tab = "Time"
	world.menu.open("settings")
	await frames(2)
	var button := button_saying("Now")
	button.pressed.emit()
	await frames(3)
	verify("Now: %s in the valley, in winter, with the real weather" % day_cycle.text(), day_cycle.text() == "18:30" and settings.value("season") == 2 and settings.value("weather") == REAL)
	verify("the sun is that of 29 December: it sets at %.1f h" % day_cycle.markers().y, day_cycle.day_of_year() == 363 and absf(day_cycle.markers().y - 17.0) < 0.3)
	OS.set_environment("NOW", str(WINTER_EVENING + 600))
	await frames(2)
	verify("the clock goes on, even in the menu", day_cycle.text() == "18:40")
	day_cycle.adjust(12.0)
	await frames(2)
	verify("another hour: time goes on from there", day_cycle.text() == "12:00" and settings.value("time_rate") == REAL_TIME)
	OS.set_environment("NOW", str(SUMMER_NOON))
	settings.adjust("time_rate", LIVE)
	await frames(2)
	verify("in July, summer time: %s" % day_cycle.text(), day_cycle.text() == "12:00" and settings.value("season") == 0 and day_cycle.day_of_year() == 182)
	world.menu.close()
