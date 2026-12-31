class_name CarSounds
extends Node
## What a player hears of their own car: engine, tyres, wind, crashes, horn, turn signals, wipers and refuelling, and of the
## weather around it. In the cockpit the treble is muffled; in a tunnel everything echoes (mixer.gd). The other cars:
## road_sounds.gd.

## Car -> sound, pitch.
const HORNS := {
	"concept": ["sport", 1.0], "v12": ["sport", 0.94], "coupe": ["car", 0.97], "hatchback": ["car", 1.05], "offroad": ["car", 0.90],
	"truck": ["truck", 1.0],
}
## From a scrape to an accident: change of speed that causes it, and the one that makes it loud (m/s).
const IMPACTS: Array[Vector2] = [Vector2(0.7, 3.0), Vector2(2.2, 6.0), Vector2(6.0, 12.0)]
const THUNDERS := {  ## from this distance on (m): what the thunder sounds like
	0.0: ["thunder_near_1", "thunder_near_2"], 1500.0: ["thunder_far_1", "thunder_far_2"], 4000.0: ["thunder_far_2", "thunder_far_3"],
}
const IMPACT_GAP := 0.13  ## between two impacts (s)

var _world: World
var _player: Player
var _car: Car
var _mixer: Mixer
var _engine: EngineSound
var _rolling := {}  ## name -> loop whose volume follows the driving
var _impacts: Array[AudioStreamPlayer] = []
var _glass: AudioStreamPlayer  ## a headlight, or the windscreen
var _broken := 0  ## how much glass was broken at the previous step
var _horn: AudioStreamPlayer
var _horn_name := ""  ## the sound it plays: that of the chosen car
var _tick: AudioStreamPlayer  ## turn signal relay: tick, then tock
var _tock: AudioStreamPlayer
var _flashing := false
var _wiper: AudioStreamPlayer
var _thunder: Array[AudioStreamPlayer] = []  ## one clap may follow another before it has died away
var _pump: AudioStreamPlayer
var _fuel_noises := {}  ## nozzle, starter, low fuel chime
var _inside := 0.0  ## 1 in the cockpit, smoothed
var _open := 1.0  ## nothing overhead keeps the rain off, smoothed
var _last_velocity := Vector3.ZERO  ## at the previous step, to feel crashes
var _placed := true  ## the car has just been set down: its change of speed is not a crash
var _quiet_time := 0.0  ## time before a crash can be played again


func install(world: World, player: Player) -> void:
	_world = world
	_player = player
	_car = player.car
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_mixer = Mixer.new(player.seat)
	_engine = EngineSound.new(_car, _mixer.engine)
	add_child(_engine)
	for sound: String in ["asphalt", "dirt", "wind", "screech", "scrape", "wet_road", "rain"]:
		_rolling[sound] = _add(sound, _mixer.ambience)
	_rolling.rain_on_roof = _add("rain_on_roof", _mixer.car)  # heard from under it
	for k in IMPACTS.size():
		_impacts.append(_add("impact_%d" % (k + 1), _mixer.ambience))
	_glass = _add("glass_break", _mixer.ambience)
	_horn = _add("horn_car", _mixer.ambience)
	_tick = _add("tick", _mixer.car)  # under the dashboard: nothing muffles it
	_tock = _add("tock", _mixer.car)
	_wiper = _add("wiper", _mixer.car)
	_car.wiped.connect(_play_wiper)
	for k in 3:
		_thunder.append(_add("thunder_far_1", _mixer.ambience))
	_world.weather.storm.thunder.connect(_play_thunder)
	_car.stopped_car.connect(func() -> void: _placed = true)
	Settings.change.connect(_apply_volumes)
	_apply_volumes()


func _add(sound: String, bus: String) -> AudioStreamPlayer:
	var player := Voice.create(sound, bus)
	add_child(player)
	return player


func _apply_volumes() -> void:
	_mixer.apply_volumes(_world.two_players())


## Sounds of the filling station and the starter, requested by fuel.gd.
func connect_to(fuel: Fuel) -> void:
	_pump = _add("pump", _mixer.ambience)
	for sound: Array in [["clunk", 0.8, _mixer.ambience], ["starter", 0.55, _mixer.engine], ["chime", 0.45, _mixer.ambience]]:
		_fuel_noises[sound[0]] = _add(sound[0], sound[2])
		_fuel_noises[sound[0]].volume_linear = sound[1]
	fuel.noise.connect(func(sound: String) -> void: _fuel_noises[sound].play())


## Everything stops before quitting, otherwise Godot reports sounds still playing.
func _exit_tree() -> void:
	for player in find_children("*", "AudioStreamPlayer", true, false):
		player.stop()


func _process(delta: float) -> void:
	_inside = move_toward(_inside, 1.0 if _player.in_cabin() else 0.0, delta * 6.0)
	_mixer.place_ear(_inside, _player.tunnel)
	_engine.inside = _inside
	_engine.silent = _player.aloft()
	_engine.update(delta)
	_play_rolling()
	_play_rain(delta)
	_play_horn(delta)
	_play_relay()
	if _player.fuel:
		Voice.hold(_pump, 0.55 if _player.fuel.state == Fuel.REFUELLING else 0.0, 1.0)


func _play_rolling() -> void:
	var v := _car.linear_velocity.length()
	var contact := _car.ground_contact()
	var hard := contact.x
	var loose := contact.y
	var slides := _car.running_gear.slides
	var snow := _car.running_gear.snow.x  # it muffles the rolling sound and squeaks softly, and the tyres no longer howl
	Voice.hold(_rolling.asphalt, (1.0 - 0.72 * snow) * 0.95 * pow(v / 38.0, 1.3) * hard, 0.6 + v / 62.0)
	Voice.hold(_rolling.dirt, (1.1 * pow(v / 22.0, 0.9) + 0.8 * slides) * maxf(loose * (1.0 - 0.45 * snow), 0.40 * snow), 0.7 - 0.12 * snow + v / 75.0)
	Voice.hold(_rolling.wind, minf(pow(v / 52.0, 2.0), 1.6), 0.7 + v / 95.0)
	Voice.hold(_rolling.wet_road, 0.85 * _car.running_gear.water * pow(v / 30.0, 1.2) * maxf(hard, loose * 0.5), 0.75 + v / 90.0)
	Voice.hold(_rolling.screech, (1.0 - snow) * (1.0 - 0.8 * _car.running_gear.water) * 0.75 * smoothstep(0.12, 0.85, slides) * hard * clampf(v / 6.0, 0.0, 1.0), 0.86 + 0.16 * slides + v / 400.0)
	Voice.hold(_rolling.scrape, 0.9 * clampf(v / 16.0, 0.0, 1.0) if _car.get_contact_count() > 0 and v > 0.8 else 0.0, 0.8 + v / 90.0)


## The rain around, and on the roof of the car: hushed under a canopy, gone in a tunnel.
func _play_rain(delta: float) -> void:
	var rain := _world.weather.rain_at(_player)
	_open = move_toward(_open, 0.25 if _world.weather.is_covered(_player) else 1.0, delta * 4.0)
	var pace := smoothstep(5.0, 40.0, _car.linear_velocity.length())
	Voice.hold(_rolling.rain, 1.6 * pow(rain, 0.6) * lerpf(_open, 1.0, 0.4) * lerpf(1.0, 0.7, _inside), 0.92 + 0.12 * rain)
	Voice.hold(_rolling.rain_on_roof, 0.42 * pow(rain, 0.7) * _open * _inside * (1.0 + 0.5 * pace), 0.9 + 0.2 * rain + 0.1 * pace)


## haste: 0 for the slowest stroke, 1 for the fastest. The sound lasts as long as the stroke.
func _play_wiper(haste: float) -> void:
	_wiper.pitch_scale = lerpf(1.0, Windscreen.SLOW / Windscreen.FAST, haste)
	_wiper.volume_linear = lerpf(0.5, 1.0, _world.weather.now.rain) * _inside  # a downpour drums on the roof
	_wiper.play()


## Lightning has struck so far away (m), and its thunder gets here now.
func _play_thunder(distance: float) -> void:
	var sounds: Array = []
	for from: float in THUNDERS:
		if distance >= from:
			sounds = THUNDERS[from]
	var clap: AudioStreamPlayer = _thunder.pop_front()  # the one that began the longest ago
	_thunder.append(clap)
	clap.stream = Voice.load_sound(sounds.pick_random())
	clap.pitch_scale = randf_range(0.88, 1.08)
	clap.volume_linear = lerpf(1.7, 0.35, sqrt(distance / Storm.AWAY.y)) * (1.0 - 0.75 * _player.tunnel)
	clap.play()


func _play_horn(delta: float) -> void:
	var horn: Array = HORNS[_car.spec.key]
	if horn[0] != _horn_name:
		_horn_name = horn[0]
		_horn.stream = Voice.load_sound("horn_" + _horn_name)
	Voice.honk(_horn, Input.is_action_pressed(Controls.action("horn", _player.seat)), 0.62, horn[1], delta)


## The turn signal relay, which can only be heard well from inside.
func _play_relay() -> void:
	var flashing := _car.signals.flashes != Vector2.ZERO
	if flashing == _flashing:
		return
	_flashing = flashing
	var relay := _tick if flashing else _tock
	relay.volume_linear = lerpf(0.05, 0.30, _inside)
	relay.play()


## When a headlight or the windscreen breaks.
func _play_glass() -> void:
	var broken := _car.damage.broken_glass()
	if broken > _broken:
		_glass.pitch_scale = randf_range(0.9, 1.12)
		_glass.play()
	_broken = broken


## A crash is a change of speed that neither tyres nor brakes can cause in a single physics step.
func _physics_process(delta: float) -> void:
	_quiet_time -= delta
	_play_glass()
	var strike := (_car.linear_velocity - _last_velocity).length()
	_last_velocity = _car.linear_velocity
	if _car.freeze or _placed:
		_placed = _car.freeze
		return
	if strike > IMPACTS[0].x and _quiet_time <= 0.0:
		_quiet_time = IMPACT_GAP
		var k := 0 if strike < IMPACTS[1].x else 1 if strike < IMPACTS[2].x else 2
		_impacts[k].volume_linear = clampf(0.25 + strike / IMPACTS[k].y * 0.7, 0.25, 1.0)
		_impacts[k].pitch_scale = randf_range(0.88, 1.1)
		_impacts[k].play()
