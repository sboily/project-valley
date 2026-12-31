extends "res://tests/support/game_test.gd"
## Back on the road: in the direction one was driving, wherever the car points; by itself after five seconds in a field;
## not in a car park, nor when the setting says no. And the small map: shown, hidden, in the inside view.
## GAME_TEST=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/way_back.gd

const KM := 92.0
const IN_FIELD := 25.0  ## from the centre line (m)
const FAR_ENOUGH := 15.0  ## from the centre line, to be off the road (m)
const SAME_WAY := 0.9  ## cosine of the angle between the car and the road, above which it faces the right way

var player: Node
var car: RigidBody3D


func run() -> void:
	open_world(KM)
	player = world.players[0]
	car = player.car
	await _settle()
	car.keyboard = false
	for direction: float in [1.0, -1.0]:
		var way := "towards Briançon" if direction > 0.0 else "towards Grenoble"
		world.placement.go_to(KM, direction)
		await _settle()
		await _spin_round_in_the_field(way, direction)
		await _spin_round_on_the_road(way, direction)
		await _wait_in_the_field(way, direction)
	await _make_a_real_u_turn()
	await _go_further_across_the_fields()
	await _stay_when_the_setting_is_off()
	await _stop_beside_a_pump()
	_check_the_roads_around()
	_time_a_review()
	await _return_during_a_race()
	await _show_and_hide_the_small_map()


func _settle() -> void:
	await steps(1)
	await wait_for_scenery()
	await steps(20)


# ------------------------------------------------------------------ the car

## Heading of the route at the car, towards Briançon.
func _route() -> Vector3:
	return world.placement.on_route(player.index).heading


## 1 when the car faces this way along the route, -1 when it faces the other way.
func _facing(direction := 1.0) -> float:
	return car.global_basis.z.dot(_route()) * direction


## Drives along the route by itself for a while (s), in this direction.
func _drive(direction: float, duration: float) -> void:
	for i in roundi(duration * STEPS_PER_SECOND):
		player.follow_axis()
		var heading := _route() * direction
		var ahead: Vector3 = world.points[player.index + roundi(3 * direction)] + heading.cross(Vector3.UP) * 1.4
		var way: Vector3 = ((ahead - player.world_position()) * Vector3(1, 0, 1)).normalized() + Vector3.UP * heading.y
		car.global_basis = Basis.looking_at(way, Vector3.UP, true)
		car.linear_velocity = car.global_basis.z * 12.0
		await physics_frame


## Throws the car into the meadow beside the road, this far from it (m), facing the way we like.
func _throw_into_field(distance: float, facing: Vector3) -> void:
	var place: Vector3 = world.points[player.index] - world.offset + _route().cross(Vector3.UP) * distance
	var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 60.0, place + Vector3.DOWN * 80.0, car.GROUND_LAYER)
	var ground := world.get_world_3d().direct_space_state.intersect_ray(ray)
	car.global_transform = Transform3D(Basis.looking_at(facing * Vector3(1, 0, 1), Vector3.UP, true), ground.position + Vector3.UP * 0.5)
	car.hold_still()


func _put_back() -> void:
	world.placement.put_back(player)
	await seconds(0.3)


# ------------------------------------------------------------------ back on the road

func _spin_round_in_the_field(way: String, direction: float) -> void:
	await _drive(direction, 3.0)
	var left_at: int = player.index
	_throw_into_field(IN_FIELD, -_route() * direction)
	await seconds(0.5)
	await _put_back()
	var gap := absi(player.index - left_at)
	verify("%s, spun round in the field: back %.0f m from the exit, facing the right way (%.2f)" % [
		way, gap * float(world.route.step), _facing(direction)], _facing(direction) > SAME_WAY and gap < 8 and player.gap < 4.0)


func _spin_round_on_the_road(way: String, direction: float) -> void:
	await _drive(direction, 1.0)
	car.global_basis = Basis.looking_at(-_route() * direction, Vector3.UP, true)
	car.hold_still()
	await _put_back()
	verify("%s, spun round on the road: facing the right way" % way, _facing(direction) > SAME_WAY)


func _wait_in_the_field(way: String, direction: float) -> void:
	_throw_into_field(IN_FIELD, _route().cross(Vector3.UP))
	await seconds(3.0)
	var counted: float = player.way_back.off
	verify("%s, three seconds in the field: %.1f s counted, still there" % [way, counted],
		player.gap > FAR_ENOUGH and counted > 2.5 and player.hud._alert() != "")
	await seconds(2.6)
	verify("%s, after five seconds: back on the road, facing the right way" % way,
		player.gap < 4.0 and _facing(direction) > SAME_WAY and player.way_back.off < 1.0)


## Driving the other way on the road changes the direction; a spin does not.
func _make_a_real_u_turn() -> void:
	await _drive(1.0, 3.0)
	_throw_into_field(20.0, -_route())
	await _put_back()
	verify("after a U-turn and three seconds the other way: the new direction", _facing() > SAME_WAY)


## Far from where the road was left: the nearest road, still the right way.
func _go_further_across_the_fields() -> void:
	await _drive(1.0, 1.0)
	player.index += 60
	_throw_into_field(IN_FIELD, -_route())
	var beside: int = player.index
	await _put_back()
	var gap := absi(player.index - beside)
	verify("360 m further on across the fields: back beside the car (%.0f m), the right way" % (gap * float(world.route.step)),
		gap < 10 and _facing() > SAME_WAY)


func _stay_when_the_setting_is_off() -> void:
	settings.adjust("self_return", false)
	_throw_into_field(IN_FIELD, _route())
	await seconds(6.0)
	verify("setting off: the car stays in the field", player.gap > FAR_ENOUGH and player.hud._alert() == "")
	settings.adjust("self_return", true)


## A filling station is not a field.
func _stop_beside_a_pump() -> void:
	var station: Dictionary = world.route.stations[0]
	var pump := Vector3(station.pumps[0][0], station.pumps[0][1], station.pumps[0][2])
	world.placement.go_to(station.km)
	await _settle()
	var heading := _route()  # some pumps are solid: next to them, as when filling up
	var place: Vector3 = pump + heading.cross(Vector3.UP).normalized() * (car.half_size.x + 1.0) + Vector3.UP * 0.6
	car.global_transform = Transform3D(Basis.looking_at(heading, Vector3.UP, true), place - world.offset)
	car.hold_still()
	await seconds(6.0)
	verify("beside a pump for six seconds: %.1f s counted" % player.way_back.off,
		player.way_back.off == 0.0 and pump.distance_to(player.world_position()) < 6.0)


## Every road of the map holds the car, except the private ones.
func _check_the_roads_around() -> void:
	var network: Object = world.network
	var here: Vector3 = player.world_position()
	var seen := 0
	var unknown := 0
	for i: int in network.around(Vector2(here.x, here.z), 500.0):
		if network.types[network.road(i)] & network.PRIVATE or i % 5:
			continue
		seen += 1
		var nearest: Dictionary = network.nearest(network.points[i], 12.0, true)
		unknown += int(nearest.is_empty() or nearest.distance > nearest.half_width)
	verify("%d places on the roads around: %d not recognised" % [seen, unknown], seen > 50 and unknown == 0)


## For information: it takes place several times per second.
func _time_a_review() -> void:
	var start := Time.get_ticks_usec()
	for i in 200:
		player.way_back.review(0.0)
	print("        one review: %.0f µs" % ((Time.get_ticks_usec() - start) / 200.0))


func _return_during_a_race() -> void:
	var race: Node = world.race
	race.start("monetier")
	await _settle()
	while race.state != race.RACING:
		await physics_frame
	await seconds(0.5)
	player.find_axis()
	_throw_into_field(20.0, _route())
	await seconds(5.6)
	verify("in a race too: back on the road (%.1f m from the middle)" % player.gap, race.active() and player.gap < 4.0)
	race.put_away()


# ------------------------------------------------------------------ the small map

func _show_and_hide_the_small_map() -> void:
	var small_map: Control = player.hud._map
	world.placement.go_to(KM)
	await _settle()
	await frames(1)
	var area := small_map.get_rect()
	var in_corner: bool = area.position.x < 30.0 and area.end.y < small_map.get_viewport_rect().size.y
	var below_text: bool = player.hud.get_node("Trip").get_rect().end.y <= area.position.y
	verify("small map: shown, in the corner", small_map.is_visible_in_tree() and small_map._plan._drawn.points.size() > 20 and in_corner and below_text)
	await gestures.tap_key(KEY_I)
	verify("hidden by its key", not small_map.visible and not settings.value("mini_map"))
	settings.adjust("mini_map", true)
	player.camera.view = player.camera.View.INTERIOR
	await frames(5)
	verify("inside view: the dashboard already has one (screen: %s)" % player.on_map(), small_map.visible != player.on_map())
