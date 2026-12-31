class_name Placement
extends RefCounted
## Puts the cars on the road: at the start, after a jump, when they come back by themselves or stop at a closed road.
## A place is a dictionary, as RoadNetwork.nearest() gives it: position, heading, half_width.

signal departed  ## a new start has been chosen: on the map, in the menu, or the next village

const GRENOBLE := 0.078  ## straight part of Cours Lafontaine, beyond the crossing (km)
const QUEUE_GAP := 9.0  ## distance between the two cars when they line up one behind the other (m)
const OFF_ROAD := 5.0  ## time off the road after which a car comes back by itself (s), see way_back.gd
const ABOVE_GROUND := 0.25  ## the car is let go from this height (m)

var _world: World


func _init(world: World) -> void:
	_world = world


# ------------------------------------------------------------------ places

## A point of the centre line of the route, or of a side road; direction = 1 towards Briançon, -1 towards Grenoble.
func on_route(i: int, direction := 1.0) -> Dictionary:
	var road := _world.stretch_at(i)
	i = clampi(i, road.first + 1, road.last - 2)
	# A jump to a turn should put the player in the lane indicated by the
	# gantry, looking along the bend rather than across its next two chords.
	var m := roundi(i * float(_world.route.step))
	if direction > 0 and m >= Vizille.BYPASS.x and m < Vizille.BYPASS.y:
		var path := _world.road_path
		var point := path.point_at(i, path.offset_at(RoadPath.OUTBOUND, i))
		var ahead := path.point_at(i + 1, path.offset_at(RoadPath.OUTBOUND, i + 1))
		return {position = point, heading = (ahead - point).normalized(), half_width = 0.0}
	if direction > 0 and Rondeau.in_turn(m):
		var path := _world.road_path
		return {position = path.point_at(i, Rondeau.lane(m)), heading = path.forward(i), half_width = 0.0}
	var heading := (_world.points[i + 2] - _world.points[i]).normalized() * direction
	return {position = _world.points[i], heading = heading, half_width = float(_world.route.width[i]) / 2.0}


## The nearest place of the route that is not closed, facing away from the barrier.
func _open_road(i: int) -> Dictionary:
	var k := _world.closures.nearest_open(i)
	return on_route(k.x, -1.0 if k.y < 0 else 1.0)


## Kilometre of the first place where one can start: Grenoble, unless its scenery is missing.
func first_open_km() -> float:
	return maxf(_world.closures.nearest_open(1).x * float(_world.route.step) / 1000.0, GRENOBLE)


## Where a drive begins: at the start of a journey (journeys.gd) if one is close to the first open place.
func departure_km() -> float:
	var km := Journeys.start_after(first_open_km())
	return km if _world.closures.point_open(roundi(km * 1000.0 / float(_world.route.step))) else first_open_km()


## A point of the road, this far back.
func _behind(place: Dictionary, distance: float) -> Dictionary:
	var here := place
	var steps := ceili(distance / 4.0)
	for k in steps:
		var r := _world.network.nearest(here.position - here.heading * distance / steps, 6.0, true, here.heading)
		if r.is_empty():
			break
		here = r
	return here


## Where to put player 2's car: on the road, behind player 1; far from any road, on the ground behind them.
func _behind_leader(distance: float) -> Dictionary:
	var here := _world.world_position()
	var facing := _world.car.global_basis.z
	var r := _world.network.nearest(here, 400.0, true, facing)
	if not r.is_empty():
		r = _behind(r, distance)
		if r.position.distance_to(here) > distance * 0.6:
			return r
	facing = (facing * Vector3(1, 0, 1)).normalized()
	var q := _world.car.global_position - facing * distance
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 40.0, q + Vector3.DOWN * 80.0, Car.GROUND_LAYER)
	var ground := _world.get_world_3d().direct_space_state.intersect_ray(ray)
	return {position = (ground.position if not ground.is_empty() else q) + _world.offset, heading = facing, half_width = 0.0}


# ------------------------------------------------------------------ jumps

## Sets the car down on the route at a given kilometre.
func go_to(km: float, direction := 1.0) -> void:
	var place := on_route(roundi(km * 1000.0 / float(_world.route.step)), direction)
	if is_equal_approx(km, GRENOBLE) and direction > 0:
		place.half_width = 0.0  # one-way carriageway, start in the middle of the lane
	set_down(place)


## Sets the car down anywhere on a road, in the right-hand lane, once the ground is loaded. With two players, the other
## one lines up behind. A trip begins there.
func set_down(place: Dictionary) -> void:
	_world.race.put_away()
	departed.emit()
	_set_all_down(place)


func _set_all_down(place: Dictionary) -> void:
	if not _world.closures.is_open(place.position):
		place = _open_road(_world.nearest_point(place.position))
	set_around(place.position, func() -> void:
		park(_world.players[0], place)
		if _world.two_players():
			park(_world.players[1], _behind(place, QUEUE_GAP)))


## Moves everyone: the scenery reloads around that place, and place_at arranges the cars there.
func set_around(p: Vector3, place_at: Callable) -> void:
	_world.microlight.end()
	for j in _world.players:
		j.car.freeze = true
	_world.recenter_on(p)
	place_at.call()
	_world.traffic.restart()
	_world.passers_by.restart()
	_world.leash.forget()
	_world.review_soon()


## In the right-hand lane of this place, at a standstill.
func park(j: Player, place: Dictionary) -> void:
	var heading: Vector3 = place.heading
	var aside: float = place.half_width * 0.48 if place.half_width > 2.2 else 0.0
	var spot: Vector3 = place.position + heading.cross(Vector3.UP).normalized() * aside
	j.car.global_transform = Transform3D(Basis.looking_at(heading, Vector3.UP, true), spot - _world.offset + Vector3.UP * ABOVE_GROUND)
	j.car.hold_still()
	j.way_back.reset()
	j.camera.reposition()
	j.find_axis()


## Next (1) or previous (-1) village along the route. The places of the side roads come after Briançon; from there, the
## previous one is where the side road starts.
func change_village(direction: int) -> void:
	if _world.race.active():
		return
	var km := _world.players[0].km()
	var road := _world.players[0].road()
	if direction < 0 and road.is_branch() and _world.players[0].road_km() < _first_village_km(road):
		_world.menu.skip(go_to.bind(road.junction * float(_world.route.step) / 1000.0))
		return
	var villages := _world.villages().duplicate()
	if direction < 0:
		villages.reverse()
	for v: Dictionary in villages:
		if (v.km - km) * direction > 0.3 and _world.closures.point_open(int(v.point)):
			_world.menu.skip(go_to.bind(v.km))
			return


## Kilometre of the first village of a side road, from its start; a little further, to count the car that is there.
func _first_village_km(road: Stretch) -> float:
	for village: Dictionary in _world.villages():
		if road.holds(int(village.point)):
			return (int(village.point) - road.first) * float(_world.route.step) / 1000.0 + 0.3
	return INF


# ------------------------------------------------------------------ back on the road

## Puts a car back where it left the road, main route or not, in the direction it was going.
func put_back(j: Player) -> void:
	if _world.race.active():
		_world.race.put_back(j)
		return
	var place := j.way_back.find()
	if place.is_empty():
		place = on_route(j.index)
	if _world.two_players() or _world.scenery.ground_ready(place.position) and _world.closures.is_open(place.position):
		_slip_in(j, place)  # everything else goes on
	else:
		_world.menu.skip(_set_all_down.bind(place))


## Sets a player down at this place of a road, without disturbing the other one.
func _slip_in(j: Player, place: Dictionary) -> void:
	if _world.two_players() and _world.players[1 - j.seat].world_position().distance_to(place.position) < 12.0:
		place = _behind(place, 24.0)  # the place is taken
	_world.traffic.clear_way(place.position, 25.0)
	park(j, place)
	j.car.freeze = not _world.ground_ready(j)


## Several times per second: brings back a car that has gone where it should not be.
func watch(j: Player, delta: float) -> void:
	_turn_back(j)
	_bring_in(j, delta)


## Past the barrier, or across the fields towards the missing scenery.
func _turn_back(j: Player) -> void:
	if _world.closures.all_open or j.car.freeze or j.camera.drone.flying or _world.closures.is_open(j.world_position(), 12.0):
		return
	if _world.race.active():
		_world.race.put_back(j)
		return
	var place := _open_road(j.index)
	if _world.two_players():
		_slip_in(j, place)
	else:
		_world.menu.skip(_set_all_down.bind(place))
	j.camera.caption.announce(tr("The road is closed: the scenery further on has not been downloaded."))


## Off the road for too long: the car comes back by itself.
func _bring_in(j: Player, delta: float) -> void:
	j.way_back.review(delta)
	if not Settings.value("self_return") or _left_alone(j):
		j.way_back.off = 0.0
	elif j.way_back.off >= OFF_ROAD:
		j.way_back.off = 0.0
		put_back(j)


## Nobody is driving this car, or its race is over.
func _left_alone(j: Player) -> bool:
	if _world.get_tree().paused or j.car.freeze or j.car.retained or j.camera.drone.flying or j.camera.home:
		return true
	return _world.race.active() and not _world.race.still_racing(j)


## Player 2 has just arrived: behind player 1, who does not move.
func line_up(j: Player) -> void:
	var place := _behind_leader(QUEUE_GAP)
	_world.traffic.clear_way(place.position, 14.0)
	park(j, place)
	j.car.freeze = not _world.ground_ready(j)


## Brings player 2 back on the road, right behind player 1 and rolling at the same speed.
func catch_up() -> void:
	var first := _world.players[0]
	var second := _world.players[1]
	var place := _behind_leader(QUEUE_GAP + 6.0)
	_world.traffic.clear_way(place.position, 18.0)
	park(second, place)
	second.car.freeze = not _world.ground_ready(second)
	second.car.launch_at(clampf(first.car.linear_velocity.dot(place.heading), 0.0, 36.0) * 0.95)
