class_name Radio
extends Node
## The car radio: stations of free music and the player's own, a single one for everybody on board. Off on the very
## first game, then as it was left.
##
## The stations come from assets/radio/stations.json ("workshop radio"), a pack of its own in the published game: until
## it is there, the player's own music is alone. The buttons are read by radio_remote.gd, the tiles drawn by
## radio_strip.gd.

signal changed  ## switched on or off, another station, another track

const PACK := "music"  ## see packs.gd
const FOLDER := "res://assets/radio/"
const BUS := "Radio"
const READY_BEFORE := 10.0  ## the next track is opened this long before the end of the current one (s)
const FADE := 0.25  ## (s)
const OWN_LEVEL := 0.6  ## records are mastered louder than the stations
const LEVEL := 1.75  ## at "Normal", the music is about as loud as the car at 90 km/h
const FROM_OUTSIDE := 420.0  ## what the closed windows let through (Hz)
const FAR_IN := Vector2(25.0, 160.0)  ## depth in a tunnel where the stations start to crackle, and where hardly anything is left (m)

var stations: Array[RadioStation] = []  ## in the order of the tiles; the player's own music comes last
var own := OwnMusic.new()
var credits := ""  ## the authors of the music of the stations
var station: RadioStation  ## the one chosen, even while the radio is off
var on := false
var lost := 0.0  ## signal lost in a tunnel (0 to 1)
var remote := RadioRemote.new()
var strip := RadioStrip.new()
var _world: World
var _loader := MusicLoader.new()
var _voice: AudioStreamPlayer  ## the track being played, or nothing
var _track := {}  ## the one that _voice plays
var _static: AudioStreamPlayer
var _tuning: AudioStreamPlayer
var _muffled := 0.0


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Mixer.add_bus(BUS, "Master", [AudioEffectLowPassFilter.new()])
	_static = Voice.create("radio_static", BUS)
	_tuning = Voice.create("radio_tuning", BUS)
	_tuning.volume_linear = 0.7
	add_child(_static)
	add_child(_tuning)
	_read_stations()
	on = Settings.value("radio")
	Settings.change.connect(_apply_settings)
	_apply_settings()
	add_child(strip)
	strip.install(self, world)
	add_child(remote)
	remote.install(self, world)
	Packs.mounted.connect(_welcome_pack)


## The stations have just been downloaded.
func _welcome_pack(key: String) -> void:
	if key == PACK:
		_read_stations()
		strip.list_tiles()
		changed.emit()


## The stations are still to be downloaded.
func lacks_stations() -> bool:
	return stations.size() == 1 and not Packs.find(PACK).is_empty()


func _read_stations() -> void:
	var list := FOLDER + "stations.json"
	var content: Variant = JSON.parse_string(FileAccess.get_file_as_string(list)) if FileAccess.file_exists(list) else null
	stations.clear()
	if content is Dictionary:
		credits = str(content.get("credits", ""))
		for described: Dictionary in content.get("stations", []):
			var read := RadioStation.read(described, FOLDER)
			if not read.tracks.is_empty():
				stations.append(read)
	stations.append(own)
	station = stations[0]
	for candidate in stations:
		if candidate.key == Settings.value("station"):
			station = candidate


func _apply_settings() -> void:
	own.look_in(Settings.value("music_folder"))
	var volume := float(Settings.value("radio_volume"))
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(BUS), volume * volume * LEVEL)


func _exit_tree() -> void:
	_loader.leave()
	own.leave()


# ------------------------------------------------------------------ the buttons

func switch(yes: bool) -> void:
	if yes == on:
		return
	on = yes
	_retune()


## To the next tile, or the previous one: 0 is "off", the stations follow, and after the last comes "off" again.
func turn(step: int) -> void:
	var tile := posmod(tile_shown() + step, stations.size() + 1)
	on = tile > 0
	if on:
		station = stations[tile - 1]
	_retune()


func tile_shown() -> int:
	return stations.find(station) + 1 if on else 0


## Only the player's own music can be skipped: a station plays what it wants.
func skip_track() -> void:
	if on and not station.live and not station.now().is_empty():
		_stop()
		station.next_track()
		changed.emit()


func _retune() -> void:
	_stop()
	if on and station.live:
		_tuning.play()
	Settings.note("radio", on)
	Settings.note("station", station.key)
	changed.emit()


# ------------------------------------------------------------------ playing

func _process(delta: float) -> void:
	if own.has_arrived():
		changed.emit()
	for each in stations:
		each.advance(delta, on and each == station)
	_listen(delta)
	if not on:
		return
	var track := station.now()
	if track.is_empty():
		_stop()  # the folder has changed
		return
	if _voice == null or not is_same(track, _track):
		_begin(track)
	elif float(track.seconds) - station.position < READY_BEFORE:
		_loader.want(station.coming(), station.live)


## Starts a track as soon as its file is open.
func _begin(track: Dictionary) -> void:
	_loader.want(track, station.live)
	if not _loader.is_ready(track):
		return
	_stop()
	var sound := _loader.sound_of(track)
	if sound == null:
		station.give_up(track)
		changed.emit()
		return
	track.merge(_loader.tags_of(track), true)
	track.seconds = sound.get_length()
	station.position = minf(station.position, track.seconds)
	_track = track
	_voice = AudioStreamPlayer.new()
	_voice.stream = sound
	_voice.bus = BUS
	_voice.finished.connect(_on_track_over)
	add_child(_voice)
	var level := 1.0 if station.live else OWN_LEVEL
	_voice.volume_linear = level if station.position < 0.1 else 0.0
	_voice.play(station.position)
	create_tween().tween_property(_voice, "volume_linear", level, FADE)
	changed.emit()


func _on_track_over() -> void:
	_voice.queue_free()
	_voice = null
	station.next_track()
	changed.emit()


## The current track fades out by itself.
func _stop() -> void:
	if _voice == null:
		return
	var fading := _voice
	_voice = null
	fading.finished.disconnect(_on_track_over)
	var tween := create_tween()
	tween.tween_property(fading, "volume_linear", 0.0, FADE * 0.5)
	tween.tween_callback(fading.queue_free)


# ------------------------------------------------------------------ how it is heard

## From outside, through the closed windows, if the player wants it so; in a tunnel, the stations fade into crackles.
func _listen(delta: float) -> void:
	var outside: bool = Settings.value("radio_muffled") and not _world.players.any(func(j: Player) -> bool: return j.in_cabin())
	_muffled = move_toward(_muffled, float(outside), delta * 6.0)
	Mixer.muffle(BUS, FROM_OUTSIDE, _muffled)
	var depth: float = _world.players.map(func(j: Player) -> float: return j.indoors).min()
	var receives: bool = station.live and Settings.value("radio_tunnels")
	lost = move_toward(lost, smoothstep(FAR_IN.x, FAR_IN.y, depth) if on and receives else 0.0, delta)
	if _voice and station.live and lost > 0.0:
		_voice.volume_linear = 1.0 - 0.8 * lost
	Voice.hold(_static, 0.7 * lost, 1.0)


## Station and title, for the screens: empty while the radio is off.
func lines() -> PackedStringArray:
	if not on:
		return []
	return [name_of(station), what_plays()]


func name_of(which: RadioStation) -> String:
	return which.title if which.live else tr("My music")


## Artist and title of what is being played, or why nothing is.
func what_plays() -> String:
	var track := station.now()
	if not track.is_empty():
		return "%s – %s" % [track.artist, track.title] if track.artist != "" else track.title
	if own.folder == "":
		return tr("Choose its folder in the settings, Sound tab")
	return tr("Looking for the music…") if own.searching else tr("No MP3, Ogg or WAV file in this folder")
