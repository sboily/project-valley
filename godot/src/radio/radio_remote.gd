class_name RadioRemote
extends Node
## The buttons of the radio. Any player may use them, and the one who drives keeps both sticks free: one button shows
## the tiles, others go from one to the next, and the music changes at once.
##
## A button that also serves to drive, like those of the d-pad, belongs to the radio only while the tiles are shown.
## The button that shows them also has two uses on a gamepad: a short press switches the hazard lights on, as always.

const HOLD := 0.35  ## length of a long press (s)
const ACTIONS: Array[String] = ["radio", "previous_station", "next_station", "next_track"]

var _radio: Radio
var _world: World
var _warner := -1  ## player whose hazard lights share the button being held, or -1
var _since := 0.0


func install(radio: Radio, world: World) -> void:
	_radio = radio
	_world = world


func _input(e: InputEvent) -> void:
	if e.is_echo() or _world.menu.loading.active:
		return
	if e.is_action_pressed("radio"):
		_press(e)
	elif _asks_for(e, "next_station") or _is_paddle(e, "gear_up"):
		_turn(1)
	elif _asks_for(e, "previous_station") or _is_paddle(e, "gear_down"):
		_turn(-1)
	elif _asks_for(e, "next_track"):
		_radio.skip_track()
		_radio.strip.appear()
	else:
		return
	Settings.devices.note(e)  # it will not hear of this event
	get_viewport().set_input_as_handled()


## The button of the radio: shows the tiles, and starts the radio if it was off; once they are shown, on or off.
func _press(e: InputEvent) -> void:
	_warner = -1
	if not _radio.strip.is_open():
		for j in _world.players:
			if e.is_action(Controls.action("hazard", j.seat)):
				_warner = j.seat
				_since = 0.0
				return
	_push()


func _push() -> void:
	if _radio.strip.is_open() or not _radio.on:
		_radio.switch(not _radio.on)
	_radio.strip.appear()


func _turn(step: int) -> void:
	_radio.turn(step)
	_radio.strip.appear()


func _process(delta: float) -> void:
	if _warner < 0:
		return
	_since += delta
	if _since > HOLD:
		_warner = -1
		_push()
	elif not Input.is_action_pressed("radio"):
		if _warner < _world.players.size():
			var signals := _world.players[_warner].car.signals
			signals.hazard = not signals.hazard
		_warner = -1


func _asks_for(e: InputEvent, action: String) -> bool:
	return e.is_action_pressed(action) and (_radio.strip.is_open() or not _serves_to_drive(e))


## While the tiles are shown, the buttons of the gears change station, unless this player changes gear by hand.
func _is_paddle(e: InputEvent, action: String) -> bool:
	return _radio.strip.is_open() and _world.players.any(func(j: Player) -> bool:
		return e.is_action_pressed(Controls.action(action, j.seat)) and not j.car.drivetrain.manual)


func _serves_to_drive(e: InputEvent) -> bool:
	for action: String in Controls.ACTIONS:
		if action in ACTIONS:
			continue
		for j in _world.players:
			var id := Controls.action(action, j.seat)
			if InputMap.has_action(id) and e.is_action(id):
				return true
	return false
