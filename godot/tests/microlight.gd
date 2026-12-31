extends "res://tests/support/game_test.gd"
## Sightseeing by microlight: how it flies, where it cannot go, and that the car is found again where it was left.
## GAME_TEST=1 TRAFFIC=1 Godot --headless --audio-driver Dummy --path godot --fixed-fps 60 --script res://tests/microlight.gd

const PLACE := 109.70  ## a village, with ski lifts next to it (km)
const FAR := 111.9  ## further than what is loaded around the first place (km)
const UNSURE := 12.0  ## between the relief and its simplified picture (m)

var flight: Node3D
var car: RigidBody3D
var left_at: Vector3  ## where the car was left (world position)


func run() -> void:
	open_world(PLACE)
	flight = world.microlight
	car = world.car
	await wait_for_scenery()
	await wait_for_ground()
	await seconds(1.0)
	await _leave_by_the_menu()
	await _fly()
	_remember_the_car()
	await _change_views()
	await _come_back()
	await _leave_from_the_free_camera()
	await _land_and_leave_again()
	await _meet_the_mountain()
	await _fly_far_away()
	await _jump_elsewhere()
	await _refuse()


func _altitude() -> float:
	return flight.global_position.y + world.offset.y


func _car_place() -> Vector3:
	return car.global_position + world.offset


# ------------------------------------------------------------------ flight

func _leave_by_the_menu() -> void:
	left_at = _car_place()
	world.menu.open("pause")
	await frames(10)
	button_saying("Fly a microlight").pressed.emit()
	await seconds(0.5)
	verify("it flies, %.0f m above the ground" % flight.height, flight.flying and flight.visible and flight.height > 35.0)
	verify("the car is out of sight", not car.visible and car.freeze)
	verify("the game goes on", not paused and not world.still())


## What is saved for the next game is the car as it was left, not the way the microlight goes.
func _remember_the_car() -> void:
	var facing: Vector3 = flight.parked_facing()
	car.global_basis = Basis(Vector3.UP, PI) * Basis.looking_at(facing, Vector3.UP, true)
	world.menu._remember_position()
	var saved: Array = settings.last_position
	verify("the car is remembered where it was left, %.0f m away" % saved[0].distance_to(left_at), saved[0].distance_to(left_at) < 10.0)
	verify("facing the same way", saved[1].dot(facing) > 0.7)


func _fly() -> void:
	var model: RefCounted = flight.model
	var before := _altitude()
	var heading: float = model.heading
	await seconds(4.0)
	verify("hands off, it goes straight on, at %.0f km/h" % (model.speed * 3.6), absf(wrapf(model.heading - heading, -PI, PI)) < 0.05 and absf(model.speed - 23.0) < 2.0)
	verify("and level: %.1f m in 4 s" % (_altitude() - before), absf(_altitude() - before) < 3.0)
	verify("the car goes along", car.global_position.distance_to(flight.global_position) < 1.0)
	heading = model.heading
	await gestures.hold_key(KEY_RIGHT)
	await seconds(2.0)
	var turned: float = rad_to_deg(wrapf(heading - model.heading, -PI, PI))
	verify("it banks to the right by %.0f°, and has turned by %.0f°" % [rad_to_deg(model.bank), turned], model.bank > 0.5 and turned > 30.0 and turned < 120.0)
	await gestures.release_key(KEY_RIGHT)
	await seconds(3.0)
	verify("then its wings are level again", absf(model.bank) < 0.05)
	before = _altitude()
	await gestures.hold_key(KEY_E)
	await seconds(4.0)
	await gestures.release_key(KEY_E)
	verify("it climbs by %.0f m in 4 s" % (_altitude() - before), _altitude() - before > 15.0 and _altitude() - before < 60.0)
	await gestures.hold_key(KEY_UP)
	await seconds(6.0)
	await gestures.release_key(KEY_UP)
	verify("it flies faster: %.0f km/h" % (model.speed * 3.6), model.speed > 36.0)
	await gestures.hold_key(KEY_DOWN)
	await seconds(8.0)
	await gestures.release_key(KEY_DOWN)
	verify("or slower: %.0f km/h, without falling" % (model.speed * 3.6), model.speed < 17.0 and absf(flight.climb_rate) < 1.5)


func _change_views() -> void:
	var eye: Camera3D = world.camera
	await seconds(1.0)
	verify("one sees it from behind", eye.global_position.distance_to(flight.global_position) > 7.0)
	await gestures.tap_key(KEY_C)
	await seconds(0.3)
	verify("then from the seat", eye.global_position.distance_to(flight.global_transform * Vector3(0, 1.6, 0)) < 1.0)
	await gestures.tap_key(KEY_C)
	await seconds(0.3)
	var from_wing := eye.global_position.distance_to(flight.global_position)
	verify("then from the wing", from_wing > 3.0 and from_wing < 8.0)
	await gestures.tap_key(KEY_C)


func _come_back() -> void:
	await gestures.tap_key(KEY_F)
	verify("back behind the wheel", await happens_within(20.0, func() -> bool: return not flight.flying and car.visible and not car.freeze))
	await seconds(1.0)
	_check_the_car("the car is where it was")


func _check_the_car(what: String) -> void:
	verify("%s (%.2f m away)" % [what, _car_place().distance_to(left_at)], _car_place().distance_to(left_at) < 0.6)
	verify("it stands on the road again, seen and solid", car.visible and car.collision_layer != 0 and car.collision_mask != 0 and car.linear_velocity.length() < 0.5)


func _leave_from_the_free_camera() -> void:
	await gestures.tap_key(KEY_F)
	verify("the free camera is there", world.camera.drone.flying)
	world.camera.global_position += Vector3(40, 90, 30)
	var here: Vector3 = world.camera.global_position
	await gestures.tap_key(KEY_C)
	await seconds(0.2)
	verify("the microlight leaves from there", flight.flying and not world.camera.drone.flying and not paused and flight.global_position.distance_to(here) < 40.0)


# ------------------------------------------------------------------ ground

func _land_and_leave_again() -> void:
	var road: Vector3 = world.points[point_at(PLACE - 0.9)] - world.offset  # straight, among fields
	var ahead: Vector3 = (world.points[point_at(PLACE - 1.2)] - world.offset - road).normalized()
	flight.global_position = road + Vector3.UP * 8.0
	flight.model.face(ahead)
	flight.model.speed = 14.5
	var knocks: Array[float] = []
	flight.bumped.connect(func(strength: float) -> void: knocks.append(strength))
	await gestures.hold_key(KEY_Q)
	verify("it lands", await happens_within(12.0, func() -> bool: return flight.model.rolling))
	await gestures.release_key(KEY_Q)
	await gestures.hold_key(KEY_DOWN)
	verify("it stops", await happens_within(15.0, func() -> bool: return flight.model.speed < 0.1))
	await gestures.release_key(KEY_DOWN)
	verify("on its wheels, on the ground (%.2f m)" % flight.height, flight.model.rolling and flight.height < 0.1)
	await gestures.hold_key(KEY_UP)
	verify("it leaves again", await happens_within(20.0, func() -> bool: return not flight.model.rolling and flight.height > 1.0))
	await gestures.hold_key(KEY_E)
	await seconds(3.0)
	verify("and climbs to %.0f m" % flight.height, flight.height > 8.0)
	await gestures.release_key(KEY_E)
	await gestures.release_key(KEY_UP)


## Straight into the slope at full speed, then down onto it: it swings away, and never goes through.
func _meet_the_mountain() -> void:
	flight.model.face(Vector3(-1, 0, 1))
	var knocks: Array[float] = []
	flight.bumped.connect(func(strength: float) -> void: knocks.append(strength))
	await gestures.hold_key(KEY_UP)
	var sunk := await _deepest(16.0)
	verify("flown into the slope, it knocks %d times, and stays above it (%.1f m)" % [knocks.size(), -sunk], knocks.size() > 0 and sunk < UNSURE)
	await gestures.hold_key(KEY_Q)
	sunk = await _deepest(8.0)
	await gestures.release_key(KEY_Q)
	await gestures.release_key(KEY_UP)
	verify("pushed down onto it as well (%.1f m)" % -sunk, sunk < UNSURE and flight.flying)


## How far below the simplified relief it was seen (m).
func _deepest(duration: float) -> float:
	var sunk := -INF
	for k in int(duration * 4.0):
		await seconds(0.25)
		sunk = maxf(sunk, world.scenery.distant_ground(flight.global_position) - flight.global_position.y)
	return sunk


# ------------------------------------------------------------------ elsewhere

func _fly_far_away() -> void:
	var before: Vector3 = world.offset
	flight.global_position = world.points[point_at(FAR)] - world.offset + Vector3.UP * 120.0
	flight.model.rolling = false
	var here: Vector3 = flight.global_position + world.offset
	await seconds(1.0)
	var now: Vector3 = flight.global_position + world.offset
	verify("the world is centred on the flight, which did not jump (%.0f m)" % now.distance_to(here), world.offset != before and now.distance_to(here) < 45.0)
	verify("the landscape follows", await loads_within(40.0, func() -> bool: return world.scenery.ground_ready(flight.global_position + world.offset)))
	await gestures.tap_key(KEY_F)
	verify("one comes back from afar as well", not flight.flying and await loads_within(60.0, func() -> bool: return not world.menu.loading.active and not car.freeze))
	await seconds(1.0)
	_check_the_car("the car is still where it was")


func _jump_elsewhere() -> void:
	flight.take_off()
	await seconds(0.5)
	world.menu.skip(world.placement.go_to.bind(FAR))
	verify("a jump on the map ends the flight", not flight.flying and car.visible)
	verify("the car is there", await loads_within(60.0, func() -> bool: return not car.freeze) and absf(world.players[0].place().km - FAR) < 0.2)


func _refuse() -> void:
	world.play_together(true)
	await frames(5)
	flight.take_off()
	verify("no flight with two players", not flight.flying)
	world.play_together(false)
	await frames(5)
	flight.take_off()
	verify("one player can fly again", flight.flying)
	world.play_together(true)
	await frames(5)
	verify("a second player ends the flight", not flight.flying and world.players[0].car.visible)
