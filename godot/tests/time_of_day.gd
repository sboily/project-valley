extends "res://tests/support/game_test.gd"
## Test of the time of day: place of the sun, keys, passing of time, headlights, street lighting, shadow of the
## mountains, menu tab; then a whole day goes by in fast motion, to check that no hour causes a flash or a black hole.
## GAME_TEST=1 Godot --path godot --script res://tests/time_of_day.gd [-- FOLDER to keep pictures]

const VALLEY := 92.0  ## (km)
const PASS := 88.2  ## far from any slope that would hide and then show the sun (km)
const VILLAGE := 101.2  ## Le Monêtier (km)
const PER_HOUR := 12  ## pictures taken during the day in fast motion

var day_cycle: Node


func run() -> void:
	folder = picture_folder()
	open_world(VALLEY)
	day_cycle = world.day_cycle
	await _settle()
	await _check_the_sun()
	await _press_the_keys()
	await _let_time_pass()
	await _check_the_shadow_of_the_mountains()
	await _check_the_night()
	await _check_a_whole_day()
	await _check_the_village()
	await _use_the_menu()


func _settle() -> void:
	await frames(5)
	await wait_for_scenery()
	await frames(5)


func _set_hour(hour: float) -> void:
	day_cycle.hour = hour
	await frames(12)


# ------------------------------------------------------------------ sun and time

## Whether that place of the route is in the sun, and not in the shadow of a mountain.
func _is_sunlit(km: float) -> bool:
	var place: Vector3 = world.points[point_at(km)]
	var shadows: Image = day_cycle._shadow.get_texture().get_image()
	var frame: Rect2 = day_cycle.frame()
	var pixel := shadows.get_pixelv(Vector2i((Vector2(place.x, place.z) - frame.position) / frame.size * Vector2(shadows.get_size())))
	return pixel.r < 5.0


func _check_the_sun() -> void:
	var day: Vector2 = day_cycle.markers()
	verify("on 10 August, the sun rises at %.2f h and sets at %.2f h (true: 6.5 and 20.8)" % [day.x, day.y],
		absf(day.x - 6.5) < 0.15 and absf(day.y - 20.8) < 0.15)
	await _set_hour(13.65)
	var due_south: bool = absf(day_cycle.sun.x) < 0.03 and day_cycle.sun.z > 0.0
	verify("highest around 13:40, due south, at %.0f° (true: 60°)" % day_cycle.height, absf(day_cycle.height - 60.3) < 1.0 and due_south)
	verify("at noon the road is in the sun, headlights off", _is_sunlit(VALLEY) and not world.car.headlights.lit)


func _press_the_keys() -> void:
	await _set_hour(14.0)
	await gestures.tap_key(KEY_H)
	verify("H, short press: ten minutes later (%s)" % day_cycle.text(), absf(day_cycle.hour - 14.1667) < 0.02)
	await gestures.tap_key(KEY_G)
	verify("G, short press: ten minutes earlier (%s)" % day_cycle.text(), absf(day_cycle.hour - 14.0) < 0.02)
	var start := Time.get_ticks_msec()
	await gestures.tap_key(KEY_H, 90)
	verify("H held for %d ms: time scrolls (%s)" % [Time.get_ticks_msec() - start, day_cycle.text()], day_cycle.hour > 14.3)


func _let_time_pass() -> void:
	settings._values.time_rate = 4  # one hour in 30 seconds
	var before: float = day_cycle.hour
	var start := Time.get_ticks_msec()
	await frames(120)
	var expected := (Time.get_ticks_msec() - start) / 1000.0 * 120.0 / 3600.0  # (h)
	var passed: float = day_cycle.hour - before
	verify("time passes at the chosen rate (%.3f h for %.3f)" % [passed, expected], absf(passed - expected) < expected * 0.1 + 0.002)
	paused = true
	before = day_cycle.hour
	await frames(30)
	verify("on pause, time stops", day_cycle.hour == before)
	paused = false
	settings._values.time_rate = 0


func _check_the_shadow_of_the_mountains() -> void:
	await _set_hour(7.0)
	verify("at 7:00 the bottom of the valley is in the shade", not _is_sunlit(VALLEY))
	await _set_hour(10.5)
	verify("at 10:30 it is in the sun", _is_sunlit(VALLEY))


func _check_the_night() -> void:
	var headlights: Node = world.car.headlights
	await _set_hour(23.5)
	await frames(30)
	verify("at night, stars and headlights are on", day_cycle._stars.visible and day_cycle.night == 1.0 and headlights.lit)
	var reach: float = headlights._lamps[0].spot_range
	await gestures.tap_key(KEY_L)
	var full_beam: float = headlights._lamps[0].spot_range
	verify("L switches to full beam (%.0f m then %.0f m)" % [reach, full_beam], full_beam > reach * 1.5)
	await gestures.tap_key(KEY_L)
	save_picture("night")


# ------------------------------------------------------------------ a day in fast motion

## Average luminance of the screen.
func _brightness() -> float:
	var picture := root.get_texture().get_image()
	picture.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 18:
		for x in 32:
			sum += picture.get_pixel(x, y).get_luminance()
	return sum / (32 * 18)


## From noon to noon.
func _check_a_whole_day() -> void:
	world.placement.go_to(PASS)
	await _settle()
	var day: Array[float] = []
	for i in 24 * PER_HOUR + 1:
		day_cycle.hour = _hour_of(i)
		await frames(1)
		await RenderingServer.frame_post_draw
		day.append(_brightness())
	var noon := day[0]
	var evening := day[9 * PER_HOUR]
	var midnight := day[12 * PER_HOUR]
	verify("brightness of the picture: %.2f at noon, %.2f at 21:00, %.3f at midnight" % [noon, evening, midnight],
		noon > evening and evening > midnight and midnight > 0.008)
	_look_for_flashes(day)


func _hour_of(picture: int) -> float:
	return fposmod(12.0 + float(picture) / PER_HOUR, 24.0)


func _look_for_flashes(day: Array[float]) -> void:
	var when := 0.0
	var flash := 0.0  # picture lighter, or darker, than those before and after it
	var sharpest := 0.0  # biggest change in five minutes: the shadow of a mountain passing by
	for i in range(1, day.size() - 1):
		var before := day[i] - day[i - 1]
		var after := day[i] - day[i + 1]
		sharpest = maxf(sharpest, absf(before))
		var stands_out := minf(absf(before), absf(after))
		if before * after > 0.0 and stands_out > flash:
			flash = stands_out
			when = _hour_of(i)
	verify("no flash or black hole during the day (%.3f around %.1f h; sharpest change in five minutes: %.2f)" % [flash, when, sharpest],
		flash < 0.02 and sharpest < 0.15)


# ------------------------------------------------------------------ village and menu

func _check_the_village() -> void:
	world.placement.go_to(VILLAGE)
	await _set_hour(21.7)
	await _settle()
	await frames(40)
	var lit: Array = world.night_lights._lamps.filter(func(lamp: Light3D) -> bool: return lamp.visible and lamp.light_energy > 1.0)
	verify("in Le Monêtier, street lamps on (%d)" % lit.size(), lit.size() >= 8)
	save_picture("village")
	await _set_hour(15.0)
	await frames(20)
	verify("by day, they are off", not world.night_lights.visible)


func _use_the_menu() -> void:
	var menu: CanvasLayer = world.menu
	menu.open("pause")
	menu.show_settings("Time")
	await frames(5)
	menu.page.find_child("sky_band", true, false).grab_focus()
	await gestures.tap_key(KEY_RIGHT)
	verify("menu: right arrow moves forward a quarter of an hour (%s)" % day_cycle.text(), is_equal_approx(day_cycle.hour, 15.25))
	button_saying("Starry night").pressed.emit()
	await frames(20)
	verify("menu: \"Starry night\" (%s)" % day_cycle.text(), is_equal_approx(day_cycle.hour, 23.5) and day_cycle.night == 1.0)
	save_picture("menu")
	menu.close()
