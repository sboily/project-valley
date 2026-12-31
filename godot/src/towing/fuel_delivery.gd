class_name FuelDelivery
extends TowingScene
## On the road, behind a car that has run out of fuel: the breakdown lorry waits, its beacons on, while its driver brings a
## jerrycan along the car, pours it into the tank and waves goodbye.

enum {COMING, POURING, GOODBYE}  ## what happens, and one shot of the film for each

const GAP := 1.8  ## between the car and the lorry (m)
const WALK := 3.8  ## from the door of the lorry to the filler flap (m)
const TURN := 0.35  ## radius of the last steps, towards the car (m)
const FROM_CAR := 0.76  ## they stop at this distance from it (m)
const ASIDE := 0.14  ## the jerrycan is this far to their right (m)
const FACING := 5.0  ## how fast they turn round to the driver (rad/s)
const WAVING := 2.1  ## (s)
const STEP := 0.3  ## between what the ground does and what the car stands on: more is no place for the lorry (m)
const HIGH := 0.9  ## above the ground, where walls would be in the way (m)
const QUIET := 450.0  ## no traffic this close: nobody arrives before the end (m)

var _truck := TowTruck.new()
var _rescuer := Rescuer.new()
var _side := 1.0  ## of the car where they walk: 1 for its left
var _stand: Vector3  ## where they pour, from the car
var _shot := COMING


## place: of the road, as RoadNetwork.nearest() gives it: the car is put there if the lorry cannot come where it is.
func _init(world: World, player: Player, place: Dictionary, parent: Node3D) -> void:
	super(world, player)
	_car.freeze = true
	if not _find_room():
		_side = 1.0
		_put_on_road(place)
	world.traffic.clear_way(_car.global_position + world.offset, QUIET)
	var flap: Vector3 = _car.spec.flap
	_stand = Vector3((flap.x + FROM_CAR) * _side, 0.0, flap.z + ASIDE * _side)
	parent.add_child(_truck)
	parent.add_child(_rescuer)
	_truck.brake(true)
	revving = 0.8
	_place_truck()
	_rescuer.live(0.0)
	_place_rescuer(0.0)


func clear() -> void:
	_truck.queue_free()
	_rescuer.queue_free()
	_car.fuel_flap().shut()


# ------------------------------------------------------------------ where

## Whether the lorry can stand behind the car as it is, and someone walk along one of its sides.
func _find_room() -> bool:
	if _car.global_basis.y.y < 0.9:
		return false
	var front := _tail() - 0.4
	var back := _tail() - GAP - TowTruck.LENGTH
	for x: float in [-TowTruck.HALF_WIDTH, 0.0, TowTruck.HALF_WIDTH]:
		if not _is_clear(x, front, back):
			return false
	for side: float in [1.0, -1.0]:
		var flap: Vector3 = _car.spec.flap
		var x := (flap.x + FROM_CAR + TURN) * side
		if _is_clear(x, flap.z + 0.5, flap.z - WALK):
			_side = side
			return true
	return false


## No wall and no step along the car, from one place to another further back.
func _is_clear(x: float, from: float, to: float) -> bool:
	var steps := ceili((from - to) / 1.5)
	for k in steps + 1:
		var p := _car.global_transform * Vector3(x, 0.0, lerpf(from, to, float(k) / steps))
		if absf(_ground(p) - p.y) > STEP:
			return false
	var ends: Array[Vector3] = []
	for z: float in [from, to]:
		ends.append(_car.global_transform * Vector3(x, HIGH, z))
	var ray := PhysicsRayQueryParameters3D.create(ends[0], ends[1], Car.GROUND_LAYER, [_car.get_rid()])
	return _world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## In its lane, at the end of a straight stretch that has room for the lorry as well.
func _put_on_road(place: Dictionary) -> void:
	var length := _car.half_size.y * 2.0 + GAP + TowTruck.LENGTH
	var start := straight_stretch(place, length)
	var end := _world.network.nearest(start.position + start.heading * length, 5.0, true, start.heading)
	_world.placement.park(_player, start if end.is_empty() else end)
	var axles: Vector2 = _car.spec.axles
	_set_car(_on_ground(_car.global_transform * Vector3(0, 0, axles.x)), _on_ground(_car.global_transform * Vector3(0, 0, axles.y)), 0.0)


## The end of the car, from its origin (m).
func _tail() -> float:
	return _car.middle - _car.half_size.y


func _place_truck() -> void:
	var z := _tail() - GAP - TowTruck.LENGTH / 2.0
	var front := _on_ground(_car.global_transform * Vector3(0, 0, z + TowTruck.FRONT_AXLE))
	var rear := _on_ground(_car.global_transform * Vector3(0, 0, z + TowTruck.REAR_AXLE))
	_truck.global_transform = _resting(front, rear, Vector2(TowTruck.FRONT_AXLE, TowTruck.REAR_AXLE))


# ------------------------------------------------------------------ what moves

func advance(delta: float) -> bool:
	time += delta
	var walked := time * Rescuer.pace()
	var before := _shot
	_shot = COMING if walked < WALK else POURING if time < _walking() + Rescuer.duration(Rescuer.POUR) else GOODBYE
	if _shot != before:
		_rescuer.play(Rescuer.POUR if _shot == POURING else Rescuer.WAVE)
		if _shot == POURING:
			_car.fuel_flap().open(_side)
		else:
			_car.fuel_flap().shut()
			thud = true
	_place_rescuer(delta)
	_rescuer.live(delta)
	pouring = 1.0 if _shot == POURING and _rescuer.is_pouring() else 0.0
	return ends_within(0.0)


static func _walking() -> float:
	return WALK / Rescuer.pace()


func ends_within(delay: float) -> bool:
	return time > _walking() + Rescuer.duration(Rescuer.POUR) + WAVING - delay


## Along the car, then a quarter turn towards it; at the end, they look at the driver.
func _place_rescuer(delta: float) -> void:
	var left := maxf(WALK - time * Rescuer.pace(), 0.0)  # of the way (m)
	var curve := TURN * PI / 2.0
	var angle := minf(left / curve, 1.0) * PI / 2.0  # 0 facing the car, a quarter turn along it
	var place := _stand + Vector3((1.0 - cos(angle)) * TURN * _side, 0.0, -sin(angle) * TURN - maxf(left - curve, 0.0))
	var heading := Vector3(-cos(angle) * _side, 0.0, sin(angle))
	if _shot == GOODBYE:
		var driver := Vector3(0.36, 0.0, 0.5) - _stand
		heading = _car.global_basis.inverse() * _rescuer.global_basis.z
		var off := heading.signed_angle_to(driver, Vector3.UP)
		heading = heading.rotated(Vector3.UP, clampf(off, -FACING * delta, FACING * delta))
	var forward := (_car.global_basis * heading * Vector3(1, 0, 1)).normalized()
	_rescuer.global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP, true), _on_ground(_car.global_transform * place))
	_rescuer.neck = _rescuer.global_transform.affine_inverse() * _car.global_transform * _car.fuel_flap().mouth(_side)


# ------------------------------------------------------------------ picture

## Three shots: the lorry and its driver who comes along the car, the jerrycan from close by, then the goodbye.
func film(camera: Camera, _point: Vector3) -> void:
	var place: Vector3
	var target: Vector3
	var angle := 50.0
	match _shot:
		COMING:
			var share := smoothstep(0.0, _walking(), time)
			place = Vector3(lerpf(3.5, 3.0, share), lerpf(1.75, 1.6, share), lerpf(4.6, 2.9, share))
			target = Vector3(1.0, 1.05, lerpf(-3.4, -1.6, share))
		POURING:
			var share := smoothstep(0.0, Rescuer.duration(Rescuer.POUR), time - _walking())
			var flap: Vector3 = _car.spec.flap
			place = Vector3(flap.x + lerpf(2.0, 1.7, share), 1.5, flap.z - lerpf(2.0, 1.75, share))
			target = Vector3(flap.x + 0.15, lerpf(flap.y, 1.15, 0.6), flap.z + 0.1)
			angle = 37.0
		GOODBYE:
			place = Vector3(1.15, 1.65, 3.3)
			target = Vector3(1.35, 1.25, -1.0)
	place = _car.global_transform * Vector3(place.x * _side, place.y, place.z)
	target = _car.global_transform * Vector3(target.x * _side, target.y, target.z)
	camera.look_at_from_position(camera.clear_way(target, place), target)
	camera.fov = angle
