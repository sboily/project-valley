class_name GarageExit
extends TowingScene
## At the garage: the gate rolls up and the car drives out, turns into its lane and goes on: the player takes over.

const OPENING := 1.3  ## of the gate (s)
const START := 0.75  ## the car sets off (s)
const PICK_UP := 3.2  ## (m/s²)
const PACE := 6.0  ## fastest (m/s)
const BEHIND_GATE := 1.2  ## the nose of the car, at first (m)
const CLEAR := 1.2  ## the rear wheels are this far out before the car turns (m)
const TURN := Vector2(6.0, 9.0)  ## shortest and longest, along the road (m)
const ROUND := 0.56  ## makes a quarter of a circle of a Bézier curve
const AFTER := 3.0  ## along the lane (m)
const ACROSS := 11.5  ## the camera is this far from the front of the garage (m)

var speed := 0.0  ## (m/s)
var _shop: RepairShop
var _direction := 1.0  ## along the route: 1 towards Briançon
var _path := Curve2D.new()  ## of the rear wheels, seen from above, from the front of the garage (x, z)
var _side := 1.0  ## the car turns to the right (1) or to the left (-1) of someone who faces the garage
var _driven := 0.0  ## (m)


## heading: the way the player was going, in the world.
func _init(world: World, player: Player, shop: RepairShop, heading: Vector3) -> void:
	super(world, player)
	_shop = shop
	var x := RepairShop.gate_x()
	var u := world.road_path.locate(shop.transform * Vector3(x, 0, 0), world.nearest_point(shop.position)).x
	_direction = 1.0 if world.road_path.forward(u).dot(heading) >= 0.0 else -1.0
	_path.bake_interval = 0.1
	_path.add_point(Vector2(x, -BEHIND_GATE - _nose() + float(_car.spec.axles.y)))
	var ahead := clampf(_lane(u).y - CLEAR, TURN.x, TURN.y)
	u += _direction * ahead / world.road_path.spacing
	var lane := _lane(u)
	var along := (_lane(u + _direction * 0.2) - lane).normalized()
	_side = signf(along.x)
	_path.add_point(Vector2(x, CLEAR), Vector2.ZERO, Vector2(0.0, (lane.y - CLEAR) * ROUND))
	_path.add_point(lane, -along * ahead * ROUND)
	_path.add_point(_lane(u + _direction * AFTER / world.road_path.spacing))
	_set_off(0.0)


## The middle of the lane at this place of the route, from the front of the garage.
func _lane(u: float) -> Vector2:
	var road := _world.road_path
	var across := _direction * road.half_width(u) * 0.48
	var m := roundi(u * road.spacing)
	if _direction > 0.0 and Rondeau.in_turn(m):
		across = Rondeau.lane(m)
	var place := _shop.transform.affine_inverse() * road.point_at(u, across)
	return Vector2(place.x, place.z)


func advance(delta: float) -> bool:
	time += delta
	_shop.open = smoothstep(0.0, OPENING, time)
	humming = 0.55 if time < OPENING else 0.0
	if time > START:
		speed = minf(speed + PICK_UP * delta, PACE)
		_set_off(minf(speed * delta, _path.get_baked_length() - _driven))
	return _driven >= _path.get_baked_length()


func skip() -> void:
	speed = PACE
	_set_off(_path.get_baked_length() - _driven)


func clear() -> void:
	_shop.close()


## The car, this much further on (m).
func _set_off(distance: float) -> void:
	_driven += distance
	var wheelbase := _car.running_gear.wheelbase
	var rear := _path.sample_baked(_driven, true)
	var along := _heading_at(_driven)
	var place := _shop.global_transform * Vector3(rear.x, 0.0, rear.y)
	var forward := _shop.global_basis * Vector3(along.x, 0.0, along.y)
	_set_car(_on_ground(place + forward * wheelbase), _on_ground(place), distance)
	var bend := along.angle_to(_heading_at(_driven + 1.0))  # over the next metre, to the right of the picture
	_car.steer_input = move_toward(_car.steer_input, clampf(atan(-bend * wheelbase) / float(_car.spec.steer_angle), -1.0, 1.0), 0.03)


func _heading_at(distance: float) -> Vector2:
	var end := _path.get_baked_length()
	distance = clampf(distance, 0.1, end - 0.1)
	return (_path.sample_baked(distance + 0.1, true) - _path.sample_baked(distance - 0.1, true)).normalized()


## From across the road, on the side it does not turn to; then from behind the car, where the view will stay.
func film(camera: Camera, point: Vector3) -> void:
	var driving := camera.global_transform
	var share := _driven / _path.get_baked_length()
	var x := RepairShop.gate_x()
	var place := _shop.global_transform * Vector3(x - _side * lerpf(4.0, 6.5, share), lerpf(1.5, 2.3, share), ACROSS)
	var target := point.lerp(_shop.global_transform * Vector3(x + 1.0, 1.7, 0.0), 0.5 * (1.0 - smoothstep(0.0, 0.5, share)))
	var opening := camera.fov
	camera.look_at_from_position(place, target)
	var arrival := smoothstep(0.62, 1.0, share)
	camera.global_position = camera.global_position.lerp(driving.origin, arrival)
	camera.global_basis = Basis(camera.global_basis.get_rotation_quaternion().slerp(driving.basis.get_rotation_quaternion(), arrival))
	camera.fov = lerpf(56.0, opening, arrival)
