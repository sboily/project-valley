class_name WayBack
extends RefCounted
## Where a player last was on a road and which way they were going: that is where, and how, they are put back.
## It also counts the time spent off the road, after which the car comes back by itself (Placement.OFF_ROAD).

const NEAR := 150.0  ## further than this from the place where they left it, the nearest road serves (m)
const HESITATION := 1.5  ## driving the other way for this long is a real change of direction (s), not a spin
const PACE := 3.0  ## slower than this, the speed says nothing about the direction (m/s)

var off := 0.0  ## time without a wheel on a road or a car park (s)
var _player: Player
var _place := {}  ## road, position, heading (the way they were going), half_width; along: 1 in the order of the points
var _doubt := 0.0


func _init(player: Player) -> void:
	_player = player


## The car has just been set down, facing the right way.
func reset() -> void:
	off = 0.0
	_doubt = 0.0
	_place = {}


## To be called several times a second.
func review(delta: float) -> void:
	var car := _player.car
	var r := _road_here()
	var on_road := car.global_basis.y.y > 0.5 and (not r.is_empty() or car.on_hard_ground())
	off = 0.0 if on_road else off + delta
	if r.is_empty() or not on_road:
		return
	var before := 1.0
	if not _place.is_empty():
		before = _place.along if _place.road == r.road else signf(_place.heading.dot(r.heading))
	elif car.global_basis.z.dot(r.heading) < 0.0:
		before = -1.0
	var along := before
	var v := car.linear_velocity
	if v.dot(car.global_basis.z) > PACE:  # neither reversing nor sliding backwards
		var now := signf(v.dot(r.heading))
		var turned_off: bool = not _place.is_empty() and _place.road != r.road and absf(_place.heading.dot(r.heading)) < 0.7  # into another road
		_doubt = _doubt + delta if now != before else 0.0
		if now != before and (_doubt > HESITATION or turned_off or _place.is_empty()):
			along = now
			_doubt = 0.0
	if _player.network().one_way(r.road):
		along = 1.0
	_place = {road = r.road, position = r.position, heading = r.heading * along, half_width = r.half_width, along = along}


## Where to put the car back, or {} if there is no road around.
func find() -> Dictionary:
	var here := _player.world_position()
	if not _place.is_empty() and _place.position.distance_to(here) < NEAR:
		return _place
	var r := _player.network().nearest(here, 400.0, true)
	if r.is_empty() or _player.network().one_way(r.road):
		return r
	var same: bool = not _place.is_empty() and _place.road == r.road  # in a hairpin bend, the lower stretch faces the other way
	if (_place.along if same else r.heading.dot(_player.car.global_basis.z if _place.is_empty() else _place.heading)) < 0.0:
		r.heading = -r.heading
	return r


## The road under the car, or {}. Its heading is that of the order of its points.
func _road_here() -> Dictionary:
	var r := _player.network().nearest(_player.world_position(), 12.0, true)
	return r if not r.is_empty() and r.distance < r.half_width + 0.6 else {}
