class_name Voice
extends RefCounted
## What all the sounds of the game have in common: where their files are, and how to start, tune and stop them.
## A player is an AudioStreamPlayer or an AudioStreamPlayer3D: they have no common class with these properties.

const FOLDER := "res://assets/sounds/"  ## written by the workshop ("workshop sounds")
const SHIPPED: Dictionary[String, String] = {  ## these come with the game itself, not with the scenery
	"rain": "res://sounds/rain.ogg", "rain_on_roof": "res://sounds/rain_on_roof.wav", "wet_road": "res://sounds/wet_road.wav",
	"wiper": "res://sounds/wiper.wav", "radio_static": "res://sounds/radio_static.wav", "radio_tuning": "res://sounds/radio_tuning.wav",
	"thunder_near_1": "res://sounds/thunder_near_1.wav", "thunder_near_2": "res://sounds/thunder_near_2.wav",
	"thunder_far_1": "res://sounds/thunder_far_1.wav", "thunder_far_2": "res://sounds/thunder_far_2.wav", "thunder_far_3": "res://sounds/thunder_far_3.wav",
	"waterfall": "res://sounds/waterfall.wav", "glass_break": "res://sounds/glass_break.wav", "pour": "res://sounds/pour.wav",
	"hearth": "res://sounds/hearth.wav", "shutter": "res://sounds/shutter.wav",
	"microlight_2000": "res://sounds/microlight_2000.wav", "microlight_3400": "res://sounds/microlight_3400.wav", "microlight_5400": "res://sounds/microlight_5400.wav",
}


static func load_sound(sound: String) -> AudioStream:
	return load(SHIPPED.get(sound, FOLDER + sound + ".wav"))


static func create(sound: String, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load_sound(sound)
	player.bus = bus
	return player


## Plays a loop at this volume and pitch; once inaudible, it stops.
static func hold(player: Node, volume: float, pitch: float) -> void:
	if volume < 0.003:
		if player.playing:
			player.stop()
		return
	player.volume_linear = volume
	player.pitch_scale = clampf(pitch, 0.25, 3.0)
	if not player.playing:
		player.play(randf() * player.stream.get_length() * 0.9)


## A horn, for as long as it is pressed. Rises and falls within a few hundredths of a second.
static func honk(player: Node, pressed: bool, volume: float, pitch: float, delta: float) -> void:
	if pressed and not player.playing:
		player.volume_linear = 0.0
		player.play()
	if not player.playing:
		return
	player.volume_linear = move_toward(player.volume_linear, volume if pressed else 0.0, delta / 0.03 * maxf(volume, 0.5))
	if pressed:
		player.pitch_scale = pitch
	elif player.volume_linear < 0.002:
		player.stop()


## Speeds at which an engine was recorded under load (rpm), from slowest to fastest.
static func engine_speeds(engine: String) -> Array[int]:
	var speeds: Array[int] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if file.begins_with(engine + "_") and file.ends_with("_on.wav"):
			speeds.append(int(file.get_slice("_", 1)))
	speeds.sort()
	return speeds
