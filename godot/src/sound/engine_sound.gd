class_name EngineSound
extends Node
## The engine of a player's car: one loop about every 40% of engine speed, each one under load and off the throttle. The
## two next to the current speed are tuned to it and blended into each other.

var inside := 0.0  ## 1 in the cockpit, where the gearbox is heard better
var silent := false  ## the player has left the car
var _car: Car
var _bus: String
var _engine := ""  ## the one whose loops are loaded, see "sound" in garage.gd
var _speeds: Array[int] = []  ## at which it was recorded (rpm)
var _under_load: Array[AudioStreamPlayer] = []
var _coasting: Array[AudioStreamPlayer] = []
var _shift: AudioStreamPlayer
var _load := 0.0  ## throttle, smoothed
var _running := 1.0  ## engine running (1) or off (0), smoothed
var _gear := 1


func _init(car: Car, bus: String) -> void:
	_car = car
	_bus = bus
	_shift = Voice.create("gear_shift", bus)
	add_child(_shift)


## Loads the loops of the chosen car.
func _change_engine() -> void:
	_engine = _car.spec.sound
	for player: AudioStreamPlayer in _under_load + _coasting:
		player.queue_free()
	_speeds = Voice.engine_speeds(_engine)
	_under_load = _create_loops("on")
	_coasting = _create_loops("off")


func _create_loops(state: String) -> Array[AudioStreamPlayer]:
	var loops: Array[AudioStreamPlayer] = []
	for speed in _speeds:
		loops.append(Voice.create("%s_%d_%s" % [_engine, speed, state], _bus))
		add_child(loops[-1])
	return loops


func update(delta: float) -> void:
	if _car.spec.sound != _engine:
		_change_engine()
	var drivetrain := _car.drivetrain
	var push := drivetrain.throttle()
	if drivetrain.is_shifting() or _car.damage.is_coughing():  # the throttle cuts out during the gear change
		push = 0.0
	_load = lerpf(_load, push, 1.0 - exp(-(22.0 if push < _load else 12.0) * delta))
	_running = move_toward(_running, float(drivetrain.is_turning() and not silent), delta * 5.0)
	_blend(maxf(drivetrain.rpm, 1.0))
	if drivetrain.gear != _gear:
		if drivetrain.gear > 0 and _gear > 0:
			_shift.volume_linear = lerpf(0.10, 0.28, inside)
			_shift.pitch_scale = randf_range(0.92, 1.08)
			_shift.play()
		_gear = drivetrain.gear


func _blend(rpm: float) -> void:
	var lower := 0
	while lower < _speeds.size() - 2 and rpm > _speeds[lower + 1]:
		lower += 1
	var x := clampf(log(rpm / _speeds[lower]) / log(float(_speeds[lower + 1]) / _speeds[lower]), 0.0, 1.0)
	for i in _speeds.size():
		var share := cos(x * PI / 2.0) if i == lower else sin(x * PI / 2.0) if i == lower + 1 else 0.0
		Voice.hold(_under_load[i], share * _running * sqrt(_load), rpm / _speeds[i])
		Voice.hold(_coasting[i], share * _running * sqrt(1.0 - _load), rpm / _speeds[i])
