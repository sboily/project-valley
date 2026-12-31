class_name TowingScene
extends RefCounted
## What the scenes with the breakdown lorry have in common: the car is not driven but moved by hand, its wheels on what is
## under them, in front of a camera of their own. towing.gd plays them.

const SEARCH := 60.0  ## a straight stretch of road is looked for as far as this (m)
const STRIDE := 4.0  ## (m)
const STRAIGHT := 0.06  ## a bend turns less than this over that stretch (rad)

var time := 0.0  ## since it began (s)
var humming := 0.0  ## pitch of the motor to be heard, 0: none
var revving := 0.0  ## the same for the engine of the lorry
var pouring := 0.0  ## and for the fuel that runs out of a jerrycan
var thud := false  ## something has just locked; towing.gd takes it back
var _world: World
var _player: Player
var _car: Car


func _init(world: World, player: Player) -> void:
	_world = world
	_player = player
	_car = player.car


## One physics step; true once it is over.
func advance(_delta: float) -> bool:
	return true


## It is over in less than this (s).
func ends_within(_delay: float) -> bool:
	return false


## The world has just been moved by this much under everything (m).
func moved(_shift: Vector3) -> void:
	pass


## Straight to its end.
func skip() -> void:
	pass


## Places the camera, already behind the car. car: point of the car it looks at.
func film(_camera: Camera, _point: Vector3) -> void:
	pass


## What only served here goes away.
func clear() -> void:
	pass


# ------------------------------------------------------------------ setting things on the ground

## The nearest place of this road, before or after, where it hardly turns over this length (m).
func straight_stretch(place: Dictionary, length: float) -> Dictionary:
	var road: Array[Dictionary] = [place]
	for way: float in [1.0, -1.0]:
		var here := place
		for k in int((SEARCH + (length if way > 0.0 else 0.0)) / STRIDE):
			var next := _world.network.nearest(here.position + here.heading * STRIDE * way, 5.0, true, here.heading)
			if next.is_empty():
				break
			here = next
			if way > 0.0:
				road.append(here)
			else:
				road.push_front(here)
	var ahead := int(length / STRIDE)
	var from := road.find(place)
	var best := place
	var least := INF
	for k in road.size() - ahead:
		var bend := absf(road[k].heading.signed_angle_to(road[k + ahead].heading, Vector3.UP))
		var cost := maxf(bend, STRAIGHT) + absf(k - from) * 0.0005  # as near as possible, once straight enough
		if cost < least and _world.closures.is_open(road[k].position):
			least = cost
			best = road[k]
	return best


## Height of the ground or of the floor under this place of the picture.
func _ground(p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, p + Vector3.DOWN * 4.0, Car.GROUND_LAYER, [_car.get_rid()])
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else p.y


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _ground(p), p.z)


## Something with two axles, whose wheels touch these places. axles: where they are along it, front then rear.
static func _resting(front: Vector3, rear: Vector3, axles: Vector2) -> Transform3D:
	var forward := (front - rear).normalized()
	var across := Vector3.UP.cross(forward).normalized()
	return Transform3D(Basis(across, forward.cross(across), forward), rear - forward * axles.y)


## Sets the car on these two places, after having rolled this far (m).
func _set_car(front: Vector3, rear: Vector3, rolled: float) -> void:
	var gear := _car.running_gear
	var place := _resting(front, rear, _car.spec.axles)
	var clearance := (gear.wheels[0].radius - gear.wheels[0].rest.y + gear.wheels[2].radius - gear.wheels[2].rest.y) / 2.0
	_car.global_transform = place.translated_local(Vector3.UP * clearance)
	for wheel in gear.wheels:
		wheel.compression = gear.droop
		wheel.turned = fposmod(wheel.turned + rolled / wheel.radius, TAU)


## Of its body, from the origin of the car, ahead (m).
func _nose() -> float:
	return _car.middle + _car.half_size.y
