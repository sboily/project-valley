class_name PhotoPrompt
extends Control
## On the way to the chalet: tells the driver of the next place where the family may stop for a picture, then which key takes it.

const TOLD := Vector2(0.2, 0.5)  ## between these distances before the place (km)
const AT_REST := 0.6  ## the car has stopped (m/s)
const SLOW := 9.0  ## below this speed, the driver seems to be looking for a place (m/s)
const BETWEEN_LOOKS := 0.2  ## (s)

var stop := -1  ## in photo_stops.gd: the place where the car is, if a picture can be taken there
var _world: World
var _player: Player
var _wait := 0.0
var _told := -1  ## the last one the driver was told of


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player
	name = "photo_prompt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = BETWEEN_LOOKS
	var before := instruction()
	stop = _look()
	if not before.is_empty() or not instruction().is_empty():
		queue_redraw()
	_announce()


## Is there a picture to be taken here?
func _look() -> int:
	if not _free():
		return -1
	var here := PhotoStops.at(_player.world_position())
	return here if here >= 0 and _world.voyage.album_for(PhotoStops.LIST[here].name) else -1


func _free() -> bool:
	return not _world.two_players() and not _world.race.active() and not _player.aloft() and not _player.car.freeze and not _world.chalet.arrival.busy()


## The next place, a little before one gets there.
func _announce() -> void:
	if not _world.voyage.driving() or not _free() or _player.road().is_branch():
		return
	for i in PhotoStops.LIST.size():
		var place := PhotoStops.LIST[i]
		var left: float = place.km - _player.km()
		if i != _told and left > TOLD.x and left < TOLD.y and _world.voyage.album_for(place.name):
			_told = i
			var words := tr("Picture stop in %s, on the right: %s") if PhotoStops.is_on_the_right(_world, i) else tr("Picture stop in %s, on the left: %s")
			_player.camera.caption.announce(words % [L10n.distance(snappedf(left * 1000.0, 50.0)), tr(place.sight)])


func act() -> bool:
	if stop < 0 or not _has_the_floor() or _player.speed() > AT_REST:
		return false
	_world.voyage.photos.begin(_player, PhotoStops.LIST[stop])
	stop = -1
	queue_redraw()
	return true


## Fuel, breakdowns and closed roads come first.
func _has_the_floor() -> bool:
	return _player.fuel.instruction().is_empty() and _player.assistance.reason() == Assistance.NONE and _player.closed_road.instruction().is_empty()


## What the driver must read: [key, text], or nothing.
func instruction() -> Array:
	if stop < 0 or _player.speed() > SLOW or not _has_the_floor():
		return []
	var sight := tr(PhotoStops.LIST[stop].sight)
	if _player.speed() > AT_REST:
		return ["", tr("Stop anywhere here for a picture: %s") % sight]
	return [Settings.controls.hint("refuel", _player.seat), tr("Take a picture: %s") % sight]


func _draw() -> void:
	var words := instruction()
	if not words.is_empty():
		KeyPlate.draw(self, words[0], words[1])
