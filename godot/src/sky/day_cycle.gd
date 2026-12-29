class_name DayCycle
extends Node
## The time of day and all that depends on it: colour and direction of the light, sky, haze. The sun, Moon and stars
## are where they really are (celestial.gd) on the day of the year that goes with the season (Settings.SEASONS).

const FULL_SUN := 9.4  ## sunlight outside the atmosphere, in the units of the game
## Height of the sun (degrees) -> amplification of daylight, like an eye getting used to it; exposure of the picture.
const TUNING: Array[Vector3] = [
	Vector3(-18.0, 2000.0, 1.5), Vector3(-12.0, 2000.0, 1.5), Vector3(-8.0, 480.0, 1.42), Vector3(-6.0, 190.0, 1.36), Vector3(-4.0, 42.0, 1.27),
	Vector3(-3.0, 24.0, 1.21), Vector3(-2.0, 13.0, 1.13), Vector3(0.0, 6.0, 1.05), Vector3(2.0, 3.4, 1.0), Vector3(5.0, 2.2, 0.95),
	Vector3(10.0, 1.5, 0.9), Vector3(20.0, 1.12, 0.85), Vector3(48.0, 1.0, 0.85), Vector3(90.0, 0.95, 0.85)]
const AMPLIFICATION := 1  ## columns of TUNING
const EXPOSURE := 2
## First column of each colour in the table of light.json, computed by "workshop sky" for each height of the sun.
const DIRECT := 0
const AMBIENT := 3
const HORIZON := 6
const CLOUDS := 9
const REAL_TIME := 1  ## indices in Settings.TIME_RATES
const LIVE := 5
const SUNRISE := -0.8  ## height of the sun when its edge touches the horizon (degrees)
const HAZE := 3.2e-5  ## usual density of the haze (per metre)
const DULL_HAZE := 7e-5  ## under a grey sky
const RAIN_HAZE := 6.5e-4  ## in a downpour
const SNOW_HAZE := 4.5e-3  ## when it snows as hard
const THROUGH_CLOUDS := Vector2(0.85, 0.44)  ## share of the daylight that a layer of clouds lets through: sun on the horizon, high sun
const FLASH := Vector3(0.33, 0.40, 0.53)  ## light of the nearest lightning in the clouds
const FLASH_AT_NIGHT := 0.5  ## the eye is used to the dark: less is enough
const GREY := Vector3(0.94, 0.985, 1.05)  ## its tint
## What the second player's sun and air copy from the first one's.
const SUN_COPIED: Array[StringName] = [&"visible", &"light_energy", &"light_color", &"light_specular"]
const AIR_COPIED: Array[StringName] = [&"fog_light_color", &"fog_light_energy", &"fog_sun_scatter", &"fog_density", &"adjustment_saturation"]


## The light of the moment, by origin.
class Light:
	var eye := 1.0  ## amplification of daylight
	var tint := Vector3.ONE  ## the blue hour: the eye then sees blue better than red
	var sun: Vector3
	var moon: Vector3
	var moonlight := 0.0  ## 0 to 1
	var ambient: Vector3
	var night_glow: Vector3
	var night_sky: Vector3
	var deck: Vector3  ## the grey layer of clouds, seen from below
	var fog_sun: Vector3  ## what reaches the top of the fog: from the sun or Moon, from the sky
	var fog_sky: Vector3


var hour := 15.5
var sun := Vector3.UP  ## directions, in game axes: x to the east, y up, z to the south
var moon := Vector3.DOWN
var sun_direction := Vector3.UP  ## the one that gives light and shadows at the moment
var height := 45.0  ## of the sun (degrees)
var night := 0.0  ## 0 in full daylight, 1 in the dark of night
var lamps_on := 0.0  ## street lighting and headlights: 0 off, 1 on
var exposure := 0.85
var ambience := 1.0  ## strength of the ambient light, before tunnels

var _world: World
var _env: Environment
var _lamp: DirectionalLight3D
var _sky := ShaderMaterial.new()
var _stars: StarField
var _shadow := MountainShadow.new()
var _table: Array  ## one row per degree, from 20 below the horizon
var _last_state := Vector4(INF, INF, INF, INF)
var _markers := Vector2.ZERO
var _was_live := false
var _press := 0.0  ## how long the time key has been held (s)


func install(world: World) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_world = world
	_env = world.get_node("Sky").environment
	_lamp = world.get_node("Sun")
	_table = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sky/light.json")).table
	_mount_sky()
	_stars = StarField.new(_sky)
	add_child(_stars)
	add_child(_shadow)
	_follow_reality()
	if not is_live():
		hour = float(Settings.value("hour"))
	world.recentred.connect(func(_shift: Vector3) -> void: _shadow.fit(world.offset))
	Settings.change.connect(func() -> void:
		_last_state.x = INF
		_markers = Vector2.ZERO
		_follow_reality())
	_shadow.fit(world.offset)
	update_state(true)


func _mount_sky() -> void:
	const TRANSMISSION := Vector2i(256, 64)
	const SCATTERING := Vector2i(32, 32)
	const PIXEL := 16  # bytes
	var tables := FileAccess.get_file_as_bytes("res://assets/sky/atmosphere.bin")
	var section := TRANSMISSION.x * TRANSMISSION.y * PIXEL
	var table := func(size: Vector2i, bytes: PackedByteArray) -> ImageTexture:
		return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBAF, bytes))
	_sky.shader = preload("res://shaders/sky.gdshader")
	_sky.set_shader_parameter("transmission", table.call(TRANSMISSION, tables.slice(0, section)))
	_sky.set_shader_parameter("multiples", table.call(SCATTERING, tables.slice(section)))
	_sky.set_shader_parameter("clouds", load("res://assets/sky/clouds.png"))
	_sky.set_shader_parameter("milky_way", load("res://assets/sky/milky_way.hdr"))
	_sky.set_shader_parameter("moon_disc", load("res://assets/sky/moon.png"))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_env.sky = sky


# ------------------------------------------------------------- passing time

func _process(delta: float) -> void:
	_advance(delta)
	update_state(false)
	_shadow.follow(sun_direction)


func _advance(delta: float) -> void:
	var is_menu := _world.home and get_tree().paused and not _world.camera.drone.flying
	var direction := 0.0 if is_menu else Input.get_action_strength("time_forward") - Input.get_action_strength("time_back")
	if direction != 0.0:  # a short press: ten minutes; held down: faster and faster
		if _press == 0.0:
			hour = snappedf(hour, 1.0 / 6.0) + direction / 6.0
		_press += delta
		if _press > 0.35:
			hour += direction * delta * lerpf(0.8, 3.0, clampf(_press - 0.35, 0.0, 1.0))
		hour = fposmod(hour, 24.0)
	elif _press > 0.0:
		_press = 0.0
		adjust(hour)
	elif is_live():
		hour = Present.hour()
	elif not get_tree().paused:
		hour = fposmod(hour + delta * float(Settings.TIME_RATES[Settings.value("time_rate")][1]) / 3600.0, 24.0)


## The clock and the calendar are those of the real valley.
func is_live() -> bool:
	return int(Settings.value("time_rate")) == LIVE


## Here and now: the time, the season and the weather that there are in the valley.
func go_live() -> void:
	_was_live = false
	Settings.note("weather", Weather.REAL)
	Settings.adjust("time_rate", LIVE)


## The landscape takes the season of the calendar when that time is chosen; another one can still be preferred.
func _follow_reality() -> void:
	if is_live() and not _was_live:
		hour = Present.hour()
		Settings.note("season", Present.season())
	_was_live = is_live()


## The time that the player asks for; it is remembered for the next game.
func adjust(wanted: float) -> void:
	if is_live():
		Settings.adjust("time_rate", REAL_TIME)  # it is no longer the time it is
	hour = fposmod(wanted, 24.0)
	Settings.note_time(hour)
	Settings.save()


func text() -> String:
	var minutes := floori(hour * 60.0 + 0.01) % 1440
	return tr("%d:%02d") % [minutes / 60, minutes % 60]


## Sunrise and sunset over the horizon on that day (hours).
func markers() -> Vector2:
	if _markers == Vector2.ZERO:
		const STEP := 1.0 / 12.0
		var before := _celestial(0.0).sun_height()
		for k in range(1, 289):
			var now := _celestial(k * STEP).sun_height()
			if before < SUNRISE and now >= SUNRISE:
				_markers.x = k * STEP
			elif before >= SUNRISE and now < SUNRISE:
				_markers.y = k * STEP
			before = now
	return _markers


func day_of_year() -> int:
	return Present.day_of_year() if is_live() else int(Settings.SEASONS[Settings.value("season")][1])


## The sky at that time on the clock, which is one hour ahead of universal time in winter, two for the rest of the year.
func _celestial(clock: float) -> Celestial:
	return Celestial.new(day_of_year(), clock - (Present.clock_offset() if is_live() else float(Settings.SEASONS[Settings.value("season")][2])))


## Extent of the altitude, shadow and foliage maps (m, before recentring).
func frame() -> Rect2:
	return _shadow.frame


# ------------------------------------------------------------------- light

## Moves the sun, Moon and stars and sets all the light, if the time has changed enough to show.
func update_state(force: bool) -> void:
	var celestial := _celestial(hour)
	var altitude := _world.world_position().y / 1000.0  # km
	var state := Vector4(celestial.sun.x, celestial.sun.y, celestial.sun.z, altitude * 0.01)
	if not force and state.distance_to(_last_state) < 0.0006:
		return
	_last_state = state
	sun = celestial.sun
	height = celestial.sun_height()
	night = smoothstep(-3.0, -13.0, height)
	var closed := _world.weather.now.deck
	lamps_on = smoothstep(1.5, -1.5, height - 3.0 * closed)
	var moon_gap: float = Settings.MOONS[Settings.value("moon")][1]  # negative: no Moon
	var moon_phase := (1.0 - cos(deg_to_rad(moon_gap))) * 0.5 if moon_gap >= 0.0 else 0.0  # lit part of the disc
	moon = celestial.moon(moon_gap) if moon_gap >= 0.0 else Vector3.DOWN
	var white := _world.season.white_ground()  # snow reflects light: the sky is brighter for it, and the eye protects itself
	exposure = _tuned(EXPOSURE) * lerpf(1.0, 0.84, white * smoothstep(-6.0, 8.0, height) * (1.0 - closed)) * lerpf(1.0, 1.12, closed)
	ambience = lerpf(lerpf(lerpf(2.5, 1.7, smoothstep(4.0, 30.0, height)), 1.45, closed), 1.25, night)
	var light := _measure(moon_phase)
	_veil(light, closed, white)
	_set_lamp(light)
	_paint_sky(light, white)
	_sky.set_shader_parameter("altitude", clampf(altitude, 0.2, 5.0))
	_sky.set_shader_parameter("moon_phase", moon_phase)
	_sky.set_shader_parameter("moon_glare", lerpf(0.42, 2.6, smoothstep(2.0, -8.0, height)) * (1.0 - closed) if moon_gap >= 0.0 else 0.0)
	_sky.set_shader_parameter("celestial_north", celestial.axes.z)
	_sky.set_shader_parameter("to_stars", celestial.axes.transposed())
	_stars.set_state(celestial.axes, moon, height, night * (1.0 - closed) * (1.0 - _world.weather.air.overhead(altitude * 1000.0)), coverage(), light.moonlight)
	_set_haze(light, altitude)
	for player in _world.players.slice(1):
		_copy_to(player)


func _measure(moon_phase: float) -> Light:
	var light := Light.new()
	light.eye = FULL_SUN * _tuned(AMPLIFICATION)
	light.tint = Vector3.ONE.lerp(Vector3(0.42, 1.05, 1.3), smoothstep(3.0, -5.0, height))
	light.sun = _soften(_read(DIRECT)) * FULL_SUN * minf(_tuned(AMPLIFICATION), 1.9) / PI * smoothstep(-0.9, 0.6, height)
	light.moonlight = pow(moon_phase, 1.4) * smoothstep(-0.01, 0.12, moon.y) * smoothstep(-5.0, -12.5, height)
	light.moon = Vector3(0.62, 0.78, 1.0) * 0.55 * light.moonlight
	light.ambient = _read(AMBIENT) * light.eye * light.tint
	var dusk := smoothstep(14.0, -3.0, height) * (1.0 - night)
	light.night_glow = Vector3(0.040, 0.061, 0.096) * night + Vector3(0.036, 0.056, 0.088) * dusk + Vector3(0.016, 0.022, 0.034) * light.moonlight
	light.night_sky = Vector3(0.0022, 0.0036, 0.0072) * night * (1.0 + 1.6 * light.moonlight)
	return light


## The clouds close: no more sun nor shadows, all the light comes evenly from a grey sky, brighter above
## the snow, which sends it back. closed: 0 to 1; white: share of the ground covered by snow.
func _veil(light: Light, closed: float, white: float) -> void:
	const EYE := Vector3(0.3, 0.5, 0.2)
	var above := light.sun * maxf(sun.y, 0.0) + light.ambient
	var through := lerpf(THROUGH_CLOUDS.x, THROUGH_CLOUDS.y, smoothstep(0.0, 25.0, height))
	var rain := lerpf(1.0, 0.6, _world.weather.now.rain * (1.0 - 0.5 * white))
	light.deck = GREY * above.dot(EYE) * through * rain * (1.0 + 0.45 * white) + light.night_sky * 1.5 + light.moon * 0.03
	var clear := (1.0 - closed) * (1.0 - closed)
	light.sun *= clear
	light.moon *= clear
	light.ambient = light.ambient.lerp(light.deck, closed)
	light.fog_sun = (light.sun + light.moon) * 0.85
	light.fog_sky = light.ambient.lerp(GREY * light.ambient.dot(EYE), 0.65) + light.night_glow * 0.35 + light.night_sky * 2.0


## The lamp of the game is the sun, then the Moon once night has fallen.
func _set_lamp(light: Light) -> void:
	var is_daytime := height > -4.0
	sun_direction = sun if is_daytime or light.moonlight <= 0.0 else moon
	var color := light.sun if is_daytime else light.moon
	var energy := maxf(color.x, maxf(color.y, color.z))
	_lamp.visible = energy > 0.0005
	if _lamp.visible:
		_lamp.light_energy = energy
		_lamp.light_color = _color(color / energy)
	_lamp.light_specular = lerpf(0.22, 1.0, smoothstep(6.0, 42.0, height)) if is_daytime else 0.5  # grazing sun: the road shines, but is not wet
	var origin := Vector3(sun_direction.x, maxf(sun_direction.y, 0.012), sun_direction.z).normalized()  # close to the horizon, shadows can still be computed
	_lamp.look_at_from_position(origin * 100.0, Vector3.ZERO, Vector3.UP if absf(origin.y) < 0.99 else Vector3.RIGHT)
	RenderingServer.global_shader_parameter_set("sun_direction", origin)
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("lamps_on", lamps_on)


## white: share of the ground covered by snow.
func _paint_sky(light: Light, white: float) -> void:
	var soil := Vector3(0.11, 0.115, 0.075).lerp(Vector3(0.56, 0.58, 0.62), white)
	var settings := {
		sun = sun,
		moon = moon,
		glare = light.eye * light.tint,
		spread = smoothstep(9.0, -1.0, height),
		vault = light.ambient + light.night_glow * 0.6,
		ground = (light.sun * maxf(sun.y, 0.0) + light.ambient) * soil + light.night_glow * lerpf(0.4, 0.8, white),
		night_background = light.night_sky,
		night_light = light.night_glow,
		milky_way_strength = night * night * 1.1 * (1.0 - 0.55 * light.moonlight) * (1.0 - _world.weather.now.deck),
		cloud_daylight = _soften(_read(CLOUDS)) * light.eye / PI,
		cloud_moonlight = light.moon * 0.8,
		coverage = coverage(),
		deck = _world.weather.now.deck,
	}
	for setting: String in settings:
		_sky.set_shader_parameter(setting, settings[setting])


## Lightning at this place of the game: the clouds light up, above all around it, and the scenery with them.
func flash(place: Vector3, strength: float) -> void:
	strength *= lerpf(0.8, FLASH_AT_NIGHT, night)
	_world.weather.air.flash(FLASH * strength)
	var towards := place - _world.players[0].camera.global_position
	towards.y = 0.0
	towards = (towards.normalized() + Vector3.UP * 0.25).normalized()
	_sky.set_shader_parameter("flash", Vector4(towards.x, towards.y, towards.z, strength))


## The haze takes the colour of the horizon.
func _set_haze(light: Light, altitude: float) -> void:
	var color := _read(HORIZON) * light.eye * light.tint * 0.72 + light.ambient * 0.25 + light.night_sky * 2.0 + light.moon * 0.05
	var weather := _world.weather.now
	color = color.lerp(light.deck * 0.86, weather.deck)
	var energy := maxf(color.x, maxf(color.y, maxf(color.z, 1e-5)))
	_env.fog_light_color = _color(color / energy)
	_env.fog_light_energy = energy
	_env.fog_sun_scatter = 0.12 * smoothstep(25.0, 4.0, height) * smoothstep(-2.0, 1.0, height) * (1.0 - weather.deck)
	var falling := weather.rain * lerpf(RAIN_HAZE, SNOW_HAZE, _world.season.frozen(altitude * 1000.0))
	var air := _world.weather.air
	air.haze = lerpf(HAZE, DULL_HAZE, weather.deck) + falling + HAZE * 5.0 * _morning_mist(altitude)
	air.show(weather, color, light.sun * _env.fog_sun_scatter, light.fog_sun, light.fog_sky, light.deck)
	_env.fog_density = air.density(altitude * 1000.0)  # for the few materials that are not the game's own
	_env.adjustment_saturation = lerpf(lerpf(1.12, 1.04, weather.deck), 0.95, night)


## On autumn mornings, mist lingers at the bottom of the valleys.
func _morning_mist(altitude: float) -> float:
	if int(Settings.value("season")) != Season.AUTUMN:
		return 0.0
	var sunrise := markers().x
	return smoothstep(sunrise - 1.0, sunrise + 0.5, hour) * (1.0 - smoothstep(sunrise + 1.5, sunrise + 3.5, hour)) * (1.0 - smoothstep(0.7, 1.6, altitude))


## Player 2 has their own sun and haze, identical.
func _copy_to(player: Player) -> void:
	player.sun.transform = _lamp.transform
	for property in SUN_COPIED:
		player.sun.set(property, _lamp.get(property))
	for property in AIR_COPIED:
		player.ambience.set(property, _env.get(property))


## Share of the clouds in the photo: those of a fine day grow during the morning and fade away in the evening.
func coverage() -> float:
	var day := markers()
	return _world.weather.now.fair * smoothstep(day.x + 0.4, day.x + 6.4, hour) * (1.0 - smoothstep(day.y - 0.6, day.y + 1.1, hour))


# ------------------------------------------------------------------ tables

static func _color(light: Vector3) -> Color:
	return Color(light.x, light.y, light.z).linear_to_srgb()


## A colour of the table for the current height of the sun.
func _read(column: int) -> Vector3:
	var row := clampf(height + 20.0, 0.0, _table.size() - 1.001)
	var low: Array = _table[floori(row)]
	var high: Array = _table[floori(row) + 1]
	return Vector3(low[column], low[column + 1], low[column + 2]).lerp(Vector3(high[column], high[column + 1], high[column + 2]), row - floorf(row))


## The low sun as seen by the eye, which partly makes up for the colour of the light: orange, then pink, never bright
## red.
static func _soften(light: Vector3) -> Vector3:
	var seen := Vector3(pow(light.x, 0.8), pow(light.y, 0.72), pow(light.z, 0.7))
	return seen.lerp(Vector3.ONE * seen.dot(Vector3(0.3, 0.5, 0.2)), 0.12)


func _tuned(column: int) -> float:
	for i in TUNING.size() - 1:
		if height < TUNING[i + 1].x:
			var share := clampf(inverse_lerp(TUNING[i].x, TUNING[i + 1].x, height), 0.0, 1.0)
			return exp(lerpf(log(TUNING[i][column]), log(TUNING[i + 1][column]), share))
	return TUNING[-1][column]
