class_name Mixer
extends RefCounted
## The three mixing buses of a player: their engine and the ambience, which the cockpit muffles, meet in "Car", where
## tunnels echo and where each player is heard on their own side.

const SIDE := 0.45  ## with two players: shift of each one towards their side (0 to 1)
const TWO_ENGINES := 0.88  ## with two players: volume of each one
const ENGINE_MUFFLED := 2400.0  ## what the cockpit lets through (Hz)
const AMBIENCE_MUFFLED := 1300.0

var car: String
var engine: String
var ambience: String


func _init(seat: int) -> void:
	var suffix := "" if seat == 0 else "2"
	car = "Car" + suffix
	engine = "Engine" + suffix
	ambience = "Ambience" + suffix
	var echo := AudioEffectReverb.new()
	echo.room_size = 0.72
	echo.damping = 0.45
	echo.predelay_msec = 45.0
	echo.hipass = 0.25
	var panner := AudioEffectPanner.new()
	panner.pan = SIDE * (2 * seat - 1)
	_add_bus(car, "Master", [echo, panner])
	_add_bus(engine, car, [AudioEffectLowPassFilter.new()])
	_add_bus(ambience, car, [AudioEffectLowPassFilter.new()])
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


## The buses outlive the players: they are created only once.
static func _add_bus(bus: String, send_to: String, effects: Array[AudioEffect]) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, send_to)
	for effect in effects:
		AudioServer.add_bus_effect(i, effect)


## The volumes chosen in the settings.
func apply_volumes(two_players: bool) -> void:
	for bus: Array in [[engine, "engine_volume"], [ambience, "ambience_volume"]]:
		var i := AudioServer.get_bus_index(bus[0])
		var volume := float(Settings.value(bus[1])) * (TWO_ENGINES if two_players else 1.0)
		AudioServer.set_bus_volume_linear(i, volume * volume * 1.25)  # the ear counts in ratios, not in differences
		AudioServer.set_bus_mute(i, volume < 0.01)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(car), 1, two_players)


## inside: 0 outside, 1 in the cockpit; tunnel: 0 in the open, 1 deep in a tunnel.
func place_ear(inside: float, tunnel: float) -> void:
	_muffle(engine, ENGINE_MUFFLED, inside)
	_muffle(ambience, AMBIENCE_MUFFLED, inside)
	var i := AudioServer.get_bus_index(car)
	AudioServer.set_bus_effect_enabled(i, 0, tunnel > 0.02)
	(AudioServer.get_bus_effect(i, 0) as AudioEffectReverb).wet = 0.42 * tunnel


static func _muffle(bus: String, muffled: float, inside: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_effect_enabled(i, 0, inside > 0.01)
	(AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter).cutoff_hz = 20000.0 * pow(muffled / 20000.0, inside)
