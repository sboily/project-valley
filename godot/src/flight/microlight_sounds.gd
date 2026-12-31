class_name MicrolightSounds
extends Node
## What one hears on board the microlight: its engine and its propeller, at three speeds blended into each other, the wind in
## the wires, and the knocks. The car keeps silent meanwhile (car_sounds.gd).

const SPEEDS: Array[float] = [2000.0, 3400.0, 5400.0]  ## of the loops (rpm)
const IDLE := 1900.0
const TOP := 5600.0
const LOUDNESS := 0.55
const BEHIND_IT := 0.75  ## share of it that one hears from behind, compared with the seat

var _flight: Microlight
var _world: World
var _engine: Array[AudioStreamPlayer] = []
var _wind: AudioStreamPlayer
var _knock: AudioStreamPlayer
var _rpm := IDLE
var _on := 0.0  ## 1 during a flight, smoothed


func _init(flight: Microlight, world: World) -> void:
	_flight = flight
	_world = world


func _ready() -> void:
	for speed in SPEEDS:
		_engine.append(Voice.create("microlight_%d" % int(speed), "Engine"))
		add_child(_engine[-1])
	_wind = Voice.create("wind", "Ambience")
	add_child(_wind)
	_knock = Voice.create("impact_2", "Ambience")
	add_child(_knock)
	_flight.bumped.connect(_play_knock)


func _process(delta: float) -> void:
	_on = move_toward(_on, float(_flight.flying), delta * 3.0)
	var model := _flight.model
	var push := maxf(_flight.throttle, 0.0) if model.rolling else 0.55 + _flight.throttle * (0.45 if _flight.throttle > 0.0 else 0.35)
	_rpm = lerpf(_rpm, lerpf(IDLE, TOP, push), 1.0 - exp(-2.5 * delta))
	var near := 1.0 if _flight.views.view != FlightViews.BEHIND else BEHIND_IT
	var volume := _on * LOUDNESS * near
	var lower := 0 if _rpm < SPEEDS[1] else 1
	var x := clampf(log(_rpm / SPEEDS[lower]) / log(SPEEDS[lower + 1] / SPEEDS[lower]), 0.0, 1.0)
	for i in SPEEDS.size():
		var share := cos(x * PI / 2.0) if i == lower else sin(x * PI / 2.0) if i == lower + 1 else 0.0
		Voice.hold(_engine[i], share * volume, _rpm / SPEEDS[i])
	Voice.hold(_wind, _on * minf(pow(model.speed / 40.0, 1.6), 1.2) * near, 0.75 + model.speed / 80.0)


func _play_knock(strength: float) -> void:
	_knock.volume_linear = clampf(strength / 14.0, 0.15, 0.9)
	_knock.pitch_scale = randf_range(0.8, 1.05)
	_knock.play()


func _exit_tree() -> void:
	for player in find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
