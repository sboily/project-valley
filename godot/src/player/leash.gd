class_name Leash
extends RefCounted
## With two players, the cars never stay far apart for long: beyond LENGTH, a countdown brings player 2 back next to
## player 1. During a race (race.gd), whoever is behind comes closer, without gaining a place.

const LENGTH := 2000.0  ## distance allowed between the cars (m)
const SLACK := 60.0  ## the countdown stops once they are this much closer than that (m)
const PATIENCE := 10.0  ## time given to come closer (s)

var separation := 0.0  ## how long the cars have been too far apart (s)
var _world: World


func _init(world: World) -> void:
	_world = world


## The cars have been moved: the countdown starts again from nothing.
func forget() -> void:
	separation = 0.0


## The player who would be brought back, and the one they would join.
func pushed_aside() -> Array[Player]:
	if _world.race.active():
		return _world.race.pushed_aside()
	return [_world.players[1], _world.players[0]]


func watch(delta: float) -> void:
	if not _world.two_players() or _world.get_tree().paused:
		return
	if _world.race.active() and not _world.race.to_watch():
		separation = 0.0
		return
	var d := _world.players[0].car.global_position.distance_to(_world.players[1].car.global_position)
	if d > LENGTH or separation > 0.0 and d > LENGTH - SLACK:
		separation += delta
		if separation >= PATIENCE:
			pull()
	else:
		separation = 0.0


## Brings one of the two back.
func pull() -> void:
	var who := pushed_aside()
	var news := tr("Back with player %d") % (who[1].seat + 1)
	if _world.race.active():
		var guide := _world.race.bring_closer()
		if guide.is_opponent():
			news = tr("Closer to player %d, still behind %s") % [who[1].seat + 1, guide.name]
	else:
		_world.placement.catch_up()
	who[0].camera.caption.announce(news)
	separation = 0.0
	for j in _world.players:
		j.hud.reread()
