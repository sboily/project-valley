extends Node
## What the player chose or won: settings, controls, position, fuel tanks, race points and records. Kept in
## user://settings.cfg. Loaded automatically at start-up under the name "Settings".

signal change

const FILE_PATH := "user://settings.cfg"
const VALUES := {
	language = "",  # the system's; see l10n.gd
	full_screen = false, vsync = true, distance = 1, shadows = 1, grass = 2, sharpness = 1.0, smoothing = 2, frame_counter = false,
	steering_sensitivity = 1.0, vibrations = 0.7, stability = true, dead_zone = 0.12, traffic = 2, passers_by = 2, car = "concept", engine_volume = 0.8, ambience_volume = 0.8,
	radio = false, station = "", radio_volume = 0.8, radio_muffled = false, radio_tunnels = true, music_folder = "",  # see radio.gd
	hour = 9.0, time_rate = 2, moon = 2, weather = 1, season = 1, snow = 2, view = 0, fuel_use = 2,
	car2 = "concept", view2 = 0, split = 0, swapped = false,  # with two players: player 2, layout of the pictures, swapped controls
	gearbox = 0, gearbox2 = 0, wheel_range = 720, wheel_force = 0.7,  # each player's gearbox, automatic (0) or manual (1); steering_wheel.gd
	mirrors = true, field_of_view = 62, on_screen_texts = false,  # inside view: mirrors that reflect the road, vertical field of view (degrees)
	damage = 1,  # to the car, in collisions: see DAMAGES
	mini_map = true, self_return = true,  # small round map on the screen; back on the road by itself, see Placement.OFF_ROAD
	assisted = false, assisted2 = false,  # each player's assisted driving
	paint = 0, paint2 = 0, plate = "GR-091-LM", plate2 = "BR-094-MB", department = "38", department2 = "05",  # each player's paint and number plate, see paint.gd and number_plate.gd
	race_id = "monetier", opponents = 5, level = 1, opponents_pace = 0, race_traffic = false,  # see race.gd
	race_kind = 0, race_cars = 24, race_cars_out = 4,  # first to the finish, elimination or against the clock: see race_rules.gd
	custom_from = "La Grave", custom_to = "Villar-d'Arêne",
	first_drive = false,  # a journey has been chosen at the first start, and its first drive is still to come: see first_start.gd
}
const OPPONENTS_PACES: Array[String] = ["Normal", "They wait for you", "Always close to you"]  ## in the order of pace_setter.gd
const SPLITS: Array[String] = ["Side by side", "Top and bottom"]  ## layout of the two pictures
## Name, terrain and villages (m), trees (m), size of the details that distant objects may lose (dots of a screen 3,024 dots wide).
const DISTANCES: Array[Array] = [["Near", 1500.0, 1100.0, 2.4], ["Standard", 2300.0, 1900.0, 1.6], ["Far", 3200.0, 2800.0, 1.0]]
const GRASSES: Array[Array] = [["Off", 0.0], ["Near", 70.0], ["Standard", 130.0], ["Far", 200.0]]
const TRAFFICS: Array[Array] = [["None", 0], ["Light", 9], ["Normal", 18], ["Heavy", 32]]  ## cars driving within 900 m
const PASSERS_BY: Array[Array] = [["None", 0.0], ["Few", 0.45], ["Normal", 1.0], ["Many", 1.8]]  ## share of the usual number of people in the streets
const TIME_RATES: Array[Array] = [
	["Stopped", 0.0], ["Real time (one hour per hour)", 1.0], ["One hour in 6 minutes", 10.0], ["One hour in 2 minutes", 30.0], ["One hour in 30 seconds", 120.0], ["The time it is now", 1.0],
]
const MOONS: Array[Array] = [["No moon", -1.0], ["Crescent", 48.0], ["Half moon", 92.0], ["Full moon", 172.0]]  ## angle between the Moon and the sun (degrees)
## Name, day of the year (10 August, 18 October, 26 January), clock offset from universal time.
const SEASONS: Array[Array] = [["Summer", 222, 2.0], ["Autumn", 291, 2.0], ["Winter", 26, 1.0]]
## In winter: name, altitude of the first patches.
const SNOWS: Array[Array] = [
	["From Grenoble up", -300.0], ["Above 500 m", 500.0], ["Above 700 m", 700.0], ["Above 1000 m", 1000.0], ["Above 1300 m", 1300.0],
]
const WEATHERS: Array[String] = [  ## in the order of weather.gd
	"Clear", "A few clouds", "Overcast", "Rain", "Heavy rain", "Thunderstorm", "Snowfall", "Fog", "Varies on the way", "Real weather",
]
const FUEL_RATES: Array[Array] = [["Never", 0.0], ["As in real life", 1.0], ["4 times faster", 4.0], ["8 times faster", 8.0]]  ## fuel use: name, multiplier
const DAMAGES: Array[Array] = [["None", 0.0], ["Light damage", 0.35], ["As in real life", 1.0]]  ## to the car, in collisions: share of what they really do
## Name, size of the map, distance (m), softness of the edges, darker corners where the sky hardly reaches (true or false).
const SHADOWS: Array[Array] = [["Low", 2048, 220.0, 1, false], ["Medium", 4096, 380.0, 3, true], ["Fine", 8192, 600.0, 3, true]]
const SMOOTHINGS: Array[Array] = [["None", Viewport.MSAA_DISABLED], ["Light", Viewport.MSAA_2X], ["Maximum", Viewport.MSAA_4X]]  ## of the edges of what is drawn

## Settings kept as an index in a table.
const CHOICES := {
	distance = DISTANCES, shadows = SHADOWS, smoothing = SMOOTHINGS, grass = GRASSES, traffic = TRAFFICS, passers_by = PASSERS_BY, time_rate = TIME_RATES, moon = MOONS, season = SEASONS, snow = SNOWS,
	fuel_use = FUEL_RATES, damage = DAMAGES, split = SPLITS, opponents_pace = OPPONENTS_PACES, weather = WEATHERS, paint = Paint.LIST, paint2 = Paint.LIST,
}

var testing := OS.has_environment("GAME_TEST")
var devices := Devices.new()
var controls := Controls.new(devices)
var window := GameWindow.new()
var pointer := MousePointer.new()
var last_position: Array = []  ## where the game stopped: position, direction, half width of the road, name of the place
var tanks := {}  ## car -> litres left, see fuel.gd
var points := {}  ## overall standings: name -> [points, races, wins]
var records := {}  ## race -> {player: [time, car]}
var _values := VALUES.duplicate()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if testing:
		_prepare_test()
	else:
		_load()
	L10n.apply(OS.get_environment("GAME_LANGUAGE") if OS.has_environment("GAME_LANGUAGE") else "en" if testing else _values.language)
	add_child(window)
	add_child(devices)
	add_child(pointer)
	_install_controls()
	controls.install_menus()
	window.apply_picture()
	window.apply_size()
	devices.changed.connect(func() -> void:
		_install_controls()
		change.emit())


## The settings file, or failing that the one from before the code was in English; nothing on the very first game.
func _load() -> void:
	var file := ConfigFile.new()
	if file.load(FILE_PATH) != OK:
		file = OldSettings.read()
	if file == null:
		return
	controls.read(file)
	for setting: String in VALUES:
		_values[setting] = _sound(setting, file.get_value("settings", setting, VALUES[setting]))
	_values.weather = _saved_weather(file)
	_values.opponents_pace = _saved_pace(file)
	last_position = _sound_position(file.get_value("game", "position", []))
	tanks = _dictionary(file, "game", "tanks")
	points = _dictionary(file, "races", "points")
	records = _dictionary(file, "races", "records")


## A value read from the file, or the usual one if it makes no sense: the file may come from another version of the game.
static func _sound(setting: String, v: Variant) -> Variant:
	var usual: Variant = VALUES[setting]
	if v is int and usual is float or v is float and usual is int:
		v = type_convert(v, typeof(usual))
	if typeof(v) != typeof(usual):
		return usual
	if CHOICES.has(setting) and (v < 0 or v >= CHOICES[setting].size()):
		return usual
	if setting in ["car", "car2"] and not Garage.has(v):
		return usual
	if setting in ["plate", "plate2"]:
		return NumberPlate.tidy(v) if NumberPlate.tidy(v).strip_edges() != "" else usual
	if setting in ["department", "department2"]:
		return NumberPlate.tidy_department(v, usual)
	return v


## Before there was rain, the only choice was that of the clouds: none, or a few.
static func _saved_weather(file: ConfigFile) -> int:
	return _sound("weather", file.get_value("settings", "weather", file.get_value("settings", "clouds", VALUES.weather)))


## The opponents used to have two ways only: to wait for the players, or not.
static func _saved_pace(file: ConfigFile) -> int:
	var waited: bool = file.get_value("settings", "opponents_wait", false) is bool and file.get_value("settings", "opponents_wait", false)
	return _sound("opponents_pace", file.get_value("settings", "opponents_pace", int(waited)))


static func _sound_position(v: Variant) -> Array:
	if v is Array and v.size() == 4 and v[0] is Vector3 and v[1] is Vector3 and v[2] is float and v[3] is String:
		return v
	return []


static func _dictionary(file: ConfigFile, section: String, key: String) -> Dictionary:
	var v: Variant = file.get_value(section, key, {})
	return v if v is Dictionary else {}


## Tests always start from the same settings, except those given by environment variables: see docs/tests.md.
func _prepare_test() -> void:
	_values.traffic = int(OS.get_environment("TRAFFIC"))
	_values.passers_by = int(OS.get_environment("PASSERS_BY"))
	_values.hour = float(OS.get_environment("HOUR")) if OS.has_environment("HOUR") else 15.5
	_values.time_rate = 0
	_values.season = int(OS.get_environment("SEASON"))
	_values.snow = int(OS.get_environment("SNOW")) if OS.has_environment("SNOW") else VALUES.snow
	_values.weather = int(OS.get_environment("WEATHER")) if OS.has_environment("WEATHER") else VALUES.weather
	_values.fuel_use = int(OS.get_environment("FUEL"))
	_values.damage = int(OS.get_environment("DAMAGE"))
	_values.moon = int(OS.get_environment("MOON")) if OS.has_environment("MOON") else VALUES.moon
	_values.car = Garage.MODELS[int(OS.get_environment("CAR"))].key


func save() -> void:
	if testing:
		return
	var file := ConfigFile.new()
	controls.write(file)
	for setting: String in _values:
		file.set_value("settings", setting, _values[setting])
	file.set_value("game", "position", last_position)
	file.set_value("game", "tanks", tanks)
	file.set_value("races", "points", points)
	file.set_value("races", "records", records)
	SafeFile.write(FILE_PATH, file.encode_to_text())


func _input(e: InputEvent) -> void:
	if devices.to_ignore(e):
		return
	if GameWindow.is_full_screen_shortcut(e):
		get_viewport().set_input_as_handled()
		window.toggle_full_screen()
		return
	devices.note(e)


# ------------------------------------------------------------------ values

func value(setting: String) -> Variant:
	return _values[setting]


## Name of a setting that each player has: "car" for player 1, "car2" for player 2.
func key_of(setting: String, seat: int) -> String:
	return setting if seat == 0 else setting + "2"


## The value of such a setting for this player.
func of_player(setting: String, seat: int) -> Variant:
	return _values[key_of(setting, seat)]


func adjust(setting: String, v: Variant) -> void:
	note(setting, v)
	match setting:
		"dead_zone":
			_install_controls()
		"full_screen":
			window.apply_size()
		"language":
			L10n.apply(v)
	window.apply_picture()
	change.emit()


## Remembers a value that is already applied, without telling the whole game.
func note(setting: String, v: Variant) -> void:
	_values[setting] = v
	save()


## Changes the time, many times per second, without even saving it: only day_cycle.gd uses it.
func note_time(h: float) -> void:
	_values.hour = h


## Remembers where the game stops, for "Continue" next time. position: see last_position.
func save_position(position: Array) -> void:
	last_position = position
	save()


# ------------------------------------------------------------------ controls

func _install_controls() -> void:
	controls.install(float(_values.dead_zone))


## Assigns a key, a button or an axis to an action; null clears it.
func bind(action: String, slot: int, control: Variant) -> void:
	if control == null:
		controls.clear_slot(action, slot)
	else:
		controls.bind(action, slot, control)
	_controls_changed()


func reset_controls() -> void:
	controls.reset()
	_controls_changed()


func _controls_changed() -> void:
	_install_controls()
	save()
	change.emit()


## Gives each player their controls, or gives them all back to player 1.
func share_out(yes: bool) -> void:
	if yes and not devices.two_players:
		devices.deal_out(_values.swapped)
	devices.two_players = yes
	_install_controls()


## The two players swap their controls.
func swap() -> void:
	note("swapped", not _values.swapped)
	devices.swap()


# ------------------------------------------------------------------ races

## Adds the points of a race to the overall standings. gains: name -> points.
func note_points(gains: Dictionary) -> void:
	var leader: int = gains.values().max()
	for driver: String in gains:
		var p: Array = points.get(driver, [0, 0, 0])
		points[driver] = [p[0] + gains[driver], p[1] + 1, p[2] + int(gains[driver] == leader)]
	save()


## True if this time beats the one this player had in this race.
func note_record(race: String, driver: String, time: float, car: String) -> bool:
	var r: Dictionary = records.get_or_add(race, {})
	if r.has(driver) and r[driver][0] <= time:
		return false
	r[driver] = [time, car]
	return true


func forget_points() -> void:
	points = {}
	save()
