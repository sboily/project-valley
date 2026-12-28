extends "res://tests/support/game_test.gd"
## Player's horn (left stick click, K key) and alarm of the drivers coming the other way: headlight flashes, then horn.
## GAME_TEST=1 TRAFFIC=2 Godot --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/horn.gd -- KM
## [FOLDER]

const OWN_LANE := 0
const THEIR_LANE := 1  ## of the cars coming towards Grenoble
## What the player's car does near one of them: its lane, whether it goes towards Briançon (1) or Grenoble (-1), its
## speed (m/s), how far from the other car it starts (m), and whether the other driver should get alarmed.
const CASES: Array[Dictionary] = [
	{name = "head-on at 72 km/h", lane = THEIR_LANE, direction = -1.0, speed = 20.0, gap = 190.0, alarm = true},
	{name = "slow head-on, at 30 km/h", lane = THEIR_LANE, direction = -1.0, speed = 8.3, gap = 120.0, alarm = true},
	{name = "passing each other normally", lane = OWN_LANE, direction = 1.0, speed = 20.0, gap = 190.0, alarm = false},
	{name = "following a car closely", lane = THEIR_LANE, direction = 1.0, speed = 9.0, gap = 30.0, alarm = false},
]


## How the other driver reacts, as the two cars get closer.
class Reaction:
	var first_flash := INF  ## distance between the cars when they first flash their headlights (m)
	var time_left := INF  ## before the crash, at that moment (s)
	var flashes := 0
	var first_horn := INF  ## (m)
	var heard := false
	var _lit := false

	func note(other: Variant, distance: float, closing_speed: float) -> void:
		if other._flash and not _lit:
			flashes += 1
			if first_flash == INF:
				first_flash = distance
				time_left = distance / maxf(closing_speed, 0.1)
		_lit = other._flash
		if other.horn and first_horn == INF:
			first_horn = distance


var car: RigidBody3D


func run() -> void:
	folder = picture_folder(1)
	open_world(float(argument(0, "88.2")))
	car = world.car
	await wait_for_ground()
	car.keyboard = false
	await frames(60)
	await _sound_horn("left stick click", gestures.hold_button.bind(JOY_BUTTON_LEFT_STICK), gestures.release_button.bind(JOY_BUTTON_LEFT_STICK))
	await _sound_horn("K key", gestures.hold_key.bind(KEY_K), gestures.release_key.bind(KEY_K))
	for case in CASES:
		await _meet_a_car(case)


func _sound_horn(control: String, press: Callable, release: Callable) -> void:
	var horn: Node = world.players[0].sounds._horn
	await press.call()
	await frames(18)
	var plays: bool = horn.playing and horn.volume_linear > 0.3
	await release.call()
	await frames(18)
	verify("%s: the horn sounds as long as it is pressed" % control, plays and not horn.playing)


# ------------------------------------------------------------------ oncoming cars

func _meet_a_car(case: Dictionary) -> void:
	var other := await _find_oncoming_car()
	if other == null:
		verify("%s: no car ahead" % case.name, false)
		return
	_empty_road_around(other)
	var reaction := await _glide_towards(other, case)
	if case.alarm:
		verify("%s: headlight flashes at %.0f m (%.1f s before the crash), %d in all, horn at %.0f m, heard: %s" % [
			case.name, reaction.first_flash, reaction.time_left, reaction.flashes, reaction.first_horn, "yes" if reaction.heard else "no"],
			reaction.first_flash < INF and reaction.flashes >= 2 and reaction.first_horn < INF and reaction.first_horn > 8.0 and reaction.heard)
	else:
		verify("%s: nobody gets alarmed" % case.name, reaction.first_flash == INF and reaction.first_horn == INF)


## The nearest one that drives normally, or nothing.
func _find_oncoming_car() -> RigidBody3D:
	world.traffic.restart()
	var distance := func(other: RigidBody3D) -> float: return other.global_position.distance_to(car.global_position)
	for i in 900:
		await physics_frame
		var candidates: Array = world.traffic.traffic_cars.filter(func(other: Variant) -> bool:
			return other.lane == THEIR_LANE and not other.has_crashed() and other._alarm == 0.0 and other.v > 9.0 and distance.call(other) < 420.0)
		if not candidates.is_empty():
			candidates.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return distance.call(a) < distance.call(b))
			return candidates[0]
	return null


func _empty_road_around(kept: RigidBody3D) -> void:
	for other: RigidBody3D in world.traffic.traffic_cars.duplicate():
		if other != kept:
			world.traffic.traffic_cars.erase(other)
			other.queue_free()


## Where the player's car starts, as a distance along its lane.
func _starting_place(other: Variant, case: Dictionary) -> float:
	if case.lane == THEIR_LANE:
		return other.s - case.direction * case.gap
	var lanes: Variant = world.traffic.lanes
	var beside: Vector3 = lanes.points[THEIR_LANE][int((other.s + case.gap) / lanes.SPACING)]
	return lanes.nearest(OWN_LANE, world.traffic._here[0][OWN_LANE], beside, 200) * lanes.SPACING


## Moves the player's car along its lane at a steady speed, whatever the physics, until the two cars have met.
func _glide_towards(other: Variant, case: Dictionary) -> Reaction:
	var reaction := Reaction.new()
	var place := _starting_place(other, case)
	var pictured := false
	for i in 1200:
		world.traffic._wait = 1.0  # nobody else comes
		place += case.direction * case.speed * STEP
		if case.lane == THEIR_LANE and case.direction > 0.0:
			place = minf(place, other.s - 9.0)  # stays behind
		_slide_car(case.lane, place, case.direction * case.speed)
		await physics_frame
		var distance: float = other.global_position.distance_to(car.global_position) - 4.4
		reaction.note(other, distance, other.v + case.speed)
		reaction.heard = reaction.heard or other.horn and world.road_sounds.is_horn_heard()
		if has_window() and folder != "" and other._flash and distance < 45.0 and not pictured:
			pictured = true
			await RenderingServer.frame_post_draw
			save_picture(String(case.name).left(18).replace(" ", "_"))
		var passed: bool = case.lane == OWN_LANE and (other.global_position - car.global_position).dot(car.global_basis.z) < -15.0
		if distance < 3.0 or other.has_crashed() or passed:
			break
	return reaction


## Puts the car at this place of a lane, facing the way it goes (speed < 0: against the direction of the lane).
func _slide_car(lane: int, place: float, speed: float) -> void:
	var ahead: Vector3 = world.traffic.lanes.position_at(lane, place + 1.4) - world.offset
	var behind: Vector3 = world.traffic.lanes.position_at(lane, place - 1.4) - world.offset
	var forward := (ahead - behind).normalized() * signf(speed)
	var left := Vector3.UP.cross(forward).normalized()
	car.global_transform = Transform3D(Basis(left, forward.cross(left), forward), (ahead + behind) / 2.0 + Vector3.UP * 0.02)
	car.linear_velocity = forward * absf(speed)
	car.angular_velocity = Vector3.ZERO
