extends "res://tests/support/game_test.gd"
## The car radio: its tiles, its buttons, which also serve to drive, the stations that go on by themselves, the player's
## own music, the tunnels.
## GAME_TEST=1 TRAFFIC=0 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/radio.gd -- [FOLDER]

const FOLDER_OF_MUSIC := "user://radio_test"
const NOTE_LENGTH := 2.0  ## of the pieces written for the test (s)

var radio: Node
var car: RigidBody3D


func run() -> void:
	folder = picture_folder()
	open_world(30.0)
	radio = world.radio
	car = world.car
	await wait_for_scenery()
	_check_tags()
	verify("silent on the very first game", not radio.on and radio._voice == null and not radio.strip.visible)
	verify("%d stations, each with its music, then the player's own" % (radio.stations.size() - 1), radio.stations.size() == 5
		and radio.stations.slice(0, 4).all(func(s: Variant) -> bool: return s.live and s.tracks.size() >= 8 and s.cover != null))
	await _use_keyboard()
	await _use_gamepad()
	await _change_gear_by_hand()
	await _let_time_pass()
	await _pause()
	await _play_own_music()
	await _drive_into_a_tunnel()
	await _listen_together()
	_remove_music()


func _plays(station: String) -> bool:
	return radio.on and radio.station.key == station and radio._voice != null and radio._voice.playing and is_same(radio._track, radio.station.now())


## The files are opened by a thread, in real time.
func _starts(station: String) -> bool:
	return await loads_within(5.0, _plays.bind(station))


# ------------------------------------------------------------------ buttons

func _use_keyboard() -> void:
	await gestures.tap_key(KEY_T)
	verify("T: the first station plays, the tiles are shown", await _starts("jazz") and radio.strip.is_open() and radio.strip.visible)
	await photo("jazz")
	var heard: Array[String] = []
	for i in 4:
		await gestures.tap_key(KEY_U)
		heard.append(radio.station.key if radio.on else "off")
	verify("U: from tile to tile %s" % [heard], heard == ["blues", "rock", "techno", "own"])
	await photo("own_music")
	await gestures.tap_key(KEY_U)
	verify("after the last tile, the radio is off", not radio.on)
	await gestures.tap_key(KEY_Y)
	await gestures.tap_key(KEY_Y)
	verify("Y: and back", await _starts("techno"))
	verify("what plays is written: %s" % [radio.lines()], radio.lines().size() == 2 and radio.lines()[0] == "2058 FM" and " – " in radio.lines()[1])
	await seconds(4.0)
	verify("the tiles leave, the music stays", not radio.strip.visible and _plays("techno"))
	await gestures.tap_key(KEY_T)
	verify("T again only shows the tiles", radio.strip.visible and _plays("techno"))
	paused = true
	verify("the free camera and the menus hide the tiles", not radio.strip.visible)
	paused = false
	await gestures.tap_key(KEY_T)
	verify("T shows them again", radio.strip.is_open() and radio.strip.visible)
	await gestures.tap_key(KEY_T)
	verify("once they are shown, T switches off", not radio.on)
	await seconds(4.0)
	await gestures.tap_key(KEY_U)
	verify("U alone starts the radio from its first tile", await _starts("jazz") and radio.strip.visible)
	verify("the station is remembered", settings.value("radio") and settings.value("station") == "jazz")


## The d-pad and the shoulder buttons: for driving as long as the tiles are hidden, for the radio afterwards.
func _use_gamepad() -> void:
	await seconds(4.0)
	var place := car.global_position
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("d-pad up, short: hazard lights", car.signals.hazard and not radio.strip.visible)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("then off again", not car.signals.hazard)
	await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT)
	verify("d-pad right: turn signal", car.signals.lever == -1 and radio.station.key == "jazz" and not radio.strip.visible)
	await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT)
	await _hold_dpad_up()
	verify("d-pad up, held: the tiles, no hazard lights", radio.strip.is_open() and not car.signals.hazard and _plays("jazz"))
	await gestures.tap_button(JOY_BUTTON_DPAD_RIGHT)
	verify("then d-pad right: next station, no turn signal", radio.station.key == "blues" and car.signals.lever == 0)
	await photo("gamepad")
	await gestures.tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	await gestures.tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	await gestures.tap_button(JOY_BUTTON_LEFT_SHOULDER)
	verify("RB, RB, LB: %s" % radio.station.key, await _starts("rock"))
	await gestures.tap_button(JOY_BUTTON_DPAD_DOWN)
	verify("d-pad down does not put the car back on the road", car.global_position.distance_to(place) < 0.5 and _plays("rock"))
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("d-pad up: off", not radio.on and not car.signals.hazard)
	await gestures.tap_button(JOY_BUTTON_DPAD_UP)
	verify("and on again", await _starts("rock"))


func _hold_dpad_up() -> void:
	await gestures.hold_button(JOY_BUTTON_DPAD_UP)
	await seconds(0.6)
	await gestures.release_button(JOY_BUTTON_DPAD_UP)


func _change_gear_by_hand() -> void:
	settings.adjust("gearbox", 1)
	await steps(4)
	var gear: int = car.drivetrain.gear
	await gestures.tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	await steps(4)
	verify("manual gearbox: RB keeps changing gear, from %d to %d" % [gear, car.drivetrain.gear],
		radio.strip.is_open() and radio.station.key == "rock" and car.drivetrain.gear > gear)
	settings.adjust("gearbox", 0)
	await steps(4)


# ------------------------------------------------------------------ stations

func _let_time_pass() -> void:
	var jazz: Variant = radio.stations[0]
	var before: float = jazz.position
	var track: Dictionary = jazz.now()
	await seconds(3.0)
	verify("a station goes on while another is listened to", not is_same(jazz.now(), track) or absf(jazz.position - before - 3.0) < 0.2)
	jazz.position = float(jazz.now().seconds) - 0.5
	track = jazz.now()
	await seconds(1.0)
	verify("then plays its next track", not is_same(jazz.now(), track) and jazz.position < 1.0)
	track = radio.station.now()
	radio._on_track_over()
	verify("at the end of a track, the next one", not is_same(radio.station.now(), track) and await _starts("rock"))
	var played := {}
	for i in jazz.tracks.size():
		played[jazz.now().file] = true
		jazz.next_track()
	verify("all the tracks of a station are played, %d in all" % played.size(), played.size() >= jazz.tracks.size() - 1)


func _pause() -> void:
	world.menu.open("pause")
	await frames(3)
	var place: float = radio.station.position
	await gestures.tap_key(KEY_U)
	verify("the radio waits during the pause, and its buttons too", radio.station.position == place and radio.station.key == "rock" and not radio.can_process())
	world.menu.close()
	await frames(3)
	verify("then goes on", _plays("rock"))


# ------------------------------------------------------------------ the player's own music

func _play_own_music() -> void:
	var own: Variant = radio.own
	radio.turn(2)
	verify("without a folder: %s" % radio.what_plays(), radio.station == own and radio.lines()[0] == "My music" and "settings" in radio.what_plays())
	_write_music()
	settings.adjust("music_folder", ProjectSettings.globalize_path(FOLDER_OF_MUSIC))
	verify("a folder of music: it plays", await _starts("own"))
	verify("%d pieces found, without the hidden files nor the pictures" % own.tracks.size(), own.tracks.size() in [3, 4])
	await gestures.tap_key(KEY_O)
	var seen := {}
	for i in 8:
		if not await loads_within(5.0, _plays.bind("own")):
			break
		seen[radio.what_plays()] = true
		await gestures.tap_key(KEY_O)
	seen = {} if own.tracks.size() != 3 else seen
	verify("O: next track, and a damaged file is left out: %s" % [seen.keys()], seen.size() == 3 and seen.has("Someone – First piece"))
	await _starts("own")
	await photo("own_track")
	var track: Dictionary = own.now()
	radio.turn(-1)
	var place: float = own.position
	await seconds(1.0)
	verify("the player's music waits while a station plays", is_same(own.now(), track) and own.position == place)
	settings.adjust("music_folder", ProjectSettings.globalize_path(FOLDER_OF_MUSIC + "/empty"))
	radio.turn(1)
	await loads_within(5.0, func() -> bool: return not own.searching)
	verify("an empty folder: %s" % radio.what_plays(), radio._voice == null and "No MP3" in radio.what_plays())
	radio.turn(-1)


func _write_music() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER_OF_MUSIC + "/album")
	DirAccess.make_dir_recursive_absolute(FOLDER_OF_MUSIC + "/empty")
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(roundi(NOTE_LENGTH * sound.mix_rate) * 2)
	sound.data = samples
	sound.save_to_wav(FOLDER_OF_MUSIC + "/Someone - First piece.wav")
	sound.save_to_wav(FOLDER_OF_MUSIC + "/album/02 - Second_piece.wav")
	sound.save_to_wav(FOLDER_OF_MUSIC + "/album/third.WAV")
	sound.save_to_wav(FOLDER_OF_MUSIC + "/._hidden.wav")
	_write(FOLDER_OF_MUSIC + "/damaged.ogg", "This is no music".to_utf8_buffer())
	_write(FOLDER_OF_MUSIC + "/cover.jpg", "Neither is this".to_utf8_buffer())


func _write(path: String, bytes: PackedByteArray) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_buffer(bytes)


func _remove_music() -> void:
	for place: String in [FOLDER_OF_MUSIC + "/album", FOLDER_OF_MUSIC + "/empty", FOLDER_OF_MUSIC]:
		var inside := DirAccess.open(place)
		inside.include_hidden = true
		for file in inside.get_files():
			inside.remove(file)
		DirAccess.remove_absolute(place)


## Titles as other programs write them.
func _check_tags() -> void:
	var tags: Script = load("res://src/radio/music_tags.gd")
	var file := "user://radio_tags.mp3"
	var title := PackedByteArray([1]) + PackedByteArray([0xff, 0xfe]) + "Été à vélo".to_utf16_buffer()
	_write(file, _id3(3, {TIT2 = title, TPE1 = PackedByteArray([0]) + "Someone".to_ascii_buffer()}))
	verify("ID3 2.3, in UTF-16: %s" % tags.read(file), tags.read(file) == {title = "Été à vélo", artist = "Someone"})
	_write(file, _id3(4, {TPE1 = PackedByteArray([3]) + "Zoé".to_utf8_buffer() + PackedByteArray([0]),
		TIT2 = PackedByteArray([3]) + "La Meije".to_utf8_buffer()}))
	verify("ID3 2.4, in UTF-8: %s" % tags.read(file), tags.read(file) == {title = "La Meije", artist = "Zoé"})
	var old := PackedByteArray()
	old.resize(328)
	var signature := "TAGOld title".to_ascii_buffer()
	for i in signature.size():
		old[200 + i] = signature[i]
	_write(file, old)
	verify("ID3 1: %s" % tags.read(file), tags.read(file) == {title = "Old title", artist = ""})
	_write(file, "ID3".to_ascii_buffer() + PackedByteArray([3, 0, 0, 127, 127, 127, 127, 84, 73, 84, 50, 255, 255, 255, 255, 0, 0, 1]))
	verify("damaged: the name of the file, %s" % tags.read(file), tags.read(file) == {title = "radio tags", artist = ""})
	var numbered: Dictionary = tags.from_name("/x/07 - Someone - A piece.mp3")
	verify("a name with a number: %s" % numbered, numbered == {artist = "Someone", title = "A piece"}
		and tags.from_name("1984.mp3") == {artist = "", title = "1984"})
	DirAccess.remove_absolute(file)


func _id3(version: int, fields: Dictionary) -> PackedByteArray:
	var body := PackedByteArray()
	for field: String in fields:
		var size: int = fields[field].size()
		var length: Array = [size >> 7, size & 127] if version > 3 else [size >> 8, size & 255]
		body += field.to_ascii_buffer() + PackedByteArray([0, 0] + length + [0, 0]) + fields[field]
	return "ID3".to_ascii_buffer() + PackedByteArray([version, 0, 0, 0, 0, body.size() >> 7, body.size() & 127]) + body


# ------------------------------------------------------------------ places

func _drive_into_a_tunnel() -> void:
	verify("in the open, the station is clear", await _starts("techno") and radio.lost == 0.0 and not radio._static.playing)
	var deepest := 0
	for i in range(0, world.points.size(), 10):
		if world.tunnels.depth(world.points[i]) > world.tunnels.depth(world.points[deepest]):
			deepest = i
	world.placement.go_to(deepest * float(world.route.step) / 1000.0)
	await wait_for_ground()
	await seconds(3.0)
	verify("%.0f m deep in a tunnel, it crackles" % world.players[0].indoors, radio.lost > 0.9 and radio._static.playing and radio._voice.volume_linear < 0.3)
	settings.adjust("radio_tunnels", false)
	await seconds(1.5)
	verify("unless the player prefers it clear", radio.lost == 0.0 and not radio._static.playing and radio._voice.volume_linear > 0.95)
	settings.adjust("radio_tunnels", true)
	var bus := AudioServer.get_bus_index("Radio")
	verify("as clear outside the car as inside", not AudioServer.is_bus_effect_enabled(bus, 0))
	settings.adjust("radio_muffled", true)
	await seconds(1.0)
	verify("or muffled by the windows", AudioServer.is_bus_effect_enabled(bus, 0) and AudioServer.get_bus_effect(bus, 0).cutoff_hz < 500.0)
	settings.adjust("radio_muffled", false)


## With two players, one radio, and the buttons of both.
func _listen_together() -> void:
	settings.devices.simulated_ones.append(gestures.SECOND_GAMEPAD)
	world.play_together(true)
	await wait_for_ground()
	await seconds(4.0)
	var second: Variant = world.players[1].car.signals
	await gestures.tap_button(JOY_BUTTON_DPAD_UP, gestures.SECOND_GAMEPAD)
	verify("two players: the hazard lights of the one who presses", second.hazard and not car.signals.hazard and not radio.strip.visible)
	await gestures.hold_button(JOY_BUTTON_DPAD_UP, gestures.SECOND_GAMEPAD)
	await seconds(0.6)
	await gestures.release_button(JOY_BUTTON_DPAD_UP, gestures.SECOND_GAMEPAD)
	await gestures.tap_button(JOY_BUTTON_LEFT_SHOULDER, gestures.SECOND_GAMEPAD)
	verify("player 2 changes the station for both", radio.strip.is_open() and await _starts("rock"))
	await photo("two_players")
	world.play_together(false)
	await frames(5)
	verify("alone again, the radio goes on", _plays("rock"))
