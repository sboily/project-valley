class_name ClosedRoadNotice
extends Control
## Well before the barrier that closes a road whose scenery is missing (closures.gd), tells the driver how far it is, and offers to download what
## follows: with some luck, the barrier is gone when they get there.

const WARNING := 3000.0  ## distance at which the driver is told (m)
const CLOSE := 900.0  ## the notice comes back at this distance (m)
const READING := 12.0  ## time it stays the first time (s)
const BETWEEN_LOOKS := 0.25  ## (s)
const FAR_FROM_ROAD := 40.0  ## from the centre line: this player is on another road (m)
const MOVING := 2.0  ## below this speed, the way the car faces counts (m/s)
const BEYOND := 0.4  ## where to look for the missing scenery, after the barrier (km)

var distance := INF  ## to the barrier (m)
var section := {}  ## the pack that would open the road; none if something else closes it
var _world: World
var _player: Player
var _wait := 0.0
var _shown := 0.0  ## for how long (s)
var _asked := ""  ## key of the pack this player asked for


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Packs.mounted.connect(_welcome)


func _process(delta: float) -> void:
	_shown += delta
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_LOOKS
	var before := distance
	_look_ahead()
	if is_inf(before):
		_shown = 0.0
	if not is_inf(before) or not is_inf(distance):
		queue_redraw()


## Finds the first barrier on the way, on the road the player follows.
func _look_ahead() -> void:
	distance = INF
	section = {}
	if _world.closures.all_open or _world.race.active() or _player.gap > FAR_FROM_ROAD or _player.car.freeze:
		return
	var car := _player.car
	var way := car.linear_velocity if car.linear_velocity.length() > MOVING else car.global_basis.z
	var direction := 1 if way.dot(_world.road_path.forward(_player.index)) >= 0.0 else -1
	var barrier := _world.closures.next_barrier(_player.index, direction)
	if barrier < 0:
		return
	var step := float(_world.route.step)
	var left := absi(barrier - _player.index) * step
	if left > WARNING:
		return
	distance = left
	section = Packs.missing_section(barrier * step / 1000.0 + BEYOND * direction)


## The key of the filling stations downloads what follows. False if there is nothing to download, or something else to do first.
func act() -> bool:
	if section.is_empty() or not _has_the_floor():
		return false
	if Packs.error != "" and Packs.state_of(section.key) == Packs.WAITING:
		Packs.retry()
	elif Packs.state_of(section.key) in [Packs.ABSENT, Packs.OUTDATED]:
		Packs.fetch([section.key])
	else:
		return false
	_asked = section.key
	queue_redraw()
	return true


## Fuel and breakdowns come first.
func _has_the_floor() -> bool:
	return _player.fuel.instruction().is_empty() and _player.assistance.reason() == Assistance.NONE


## What the driver must read: [key, text], or nothing.
func instruction() -> Array:
	if is_inf(distance) or not _has_the_floor():
		return []
	var far := L10n.distance(snappedf(distance, 100.0 if distance > CLOSE else 10.0))
	if section.is_empty():
		return ["", tr("Road closed in %s") % far] if distance < CLOSE or _shown < READING else []
	var key := Settings.controls.hint("refuel", _player.seat)
	match Packs.state_of(section.key):
		Packs.BUSY, Packs.WAITING:
			if Packs.error != "":
				return [key, tr("Road closed in %s. The download has stopped: try again") % far]
			return ["", tr("Road closed in %s. Download: %d %%") % [far, roundi(progress() * 100.0)]]
		Packs.READY:
			return ["", tr("Road closed in %s. It opens when the game restarts") % far]
	if distance > CLOSE and _shown > READING:
		return []
	return [key, tr("Road closed in %s. Download what follows: %s") % [far, PackRow.bytes(Packs.remaining([section.key]))]]


## Of the download that opens the road, from 0 to 1.
func progress() -> float:
	return 1.0 - Packs.remaining([section.key]) / maxf(Packs.size_of_update(section.key), 1.0)


func _welcome(key: String) -> void:
	if key == _asked:
		_asked = ""
		_player.camera.caption.announce(tr("The road is open: %s") % Packs.find(key).get("title", ""))


func _draw() -> void:
	var words := instruction()
	if not words.is_empty():
		KeyPlate.draw(self, words[0], words[1])
