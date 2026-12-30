class_name TowLoading
extends TowingScene
## On the road, where the car was left: the winch of the breakdown lorry pulls it up the deck, the deck comes back
## level, and the lorry drives off with it.

const READY := 0.35  ## before the winch starts (s)
const HAULING := 2.3  ## (s)
const LIFTING := 1.1  ## (s)
const LEAVING := 1.9  ## (s)
const PICK_UP := 3.0  ## of the lorry (m/s²)
const GAP := 0.5  ## between the car and the end of the deck, at first (m)
const SEARCH := 60.0  ## a straight stretch of road is looked for as far as this (m)
const STEP := 4.0  ## (m)
const LENGTH := 16.0  ## of road that the scene takes (m)
const STRAIGHT := 0.06  ## a bend turns less than this over that length (rad)

var _truck := TowTruck.new()
var _start: Vector3  ## of the lorry, in the picture
var _heading: Vector3
var _hauled := 0.0  ## share of the way up the deck
var _on_deck: Transform3D  ## of the car, once there
var _driven := 0.0  ## by the lorry (m)


## place: of the road, as RoadNetwork.nearest() gives it. The car must already be frozen.
func _init(world: World, player: Player, place: Dictionary, parent: Node3D) -> void:
	super(world, player)
	place = _straight_stretch(place)
	world.traffic.clear_way(place.position, 200.0)
	world.placement.park(player, place)
	_car.freeze = true
	_heading = (place.heading * Vector3(1, 0, 1)).normalized()
	parent.add_child(_truck)
	_truck.deploy(1.0)
	_start = _car.global_position + _heading * (_nose() + GAP - _truck.deck_end().z)
	_place_truck(0.0)
	_haul(0.0)


func clear() -> void:
	_truck.queue_free()


func moved(shift: Vector3) -> void:
	_start -= shift


## The nearest place of this road, before or after, where it hardly turns.
func _straight_stretch(place: Dictionary) -> Dictionary:
	var road: Array[Dictionary] = [place]
	for way: float in [1.0, -1.0]:
		var here := place
		for k in int((SEARCH + (LENGTH if way > 0.0 else 0.0)) / STEP):
			var next := _world.network.nearest(here.position + here.heading * STEP * way, 5.0, true, here.heading)
			if next.is_empty():
				break
			here = next
			if way > 0.0:
				road.append(here)
			else:
				road.push_front(here)
	var ahead := int(LENGTH / STEP)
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


# ------------------------------------------------------------------ what moves

func advance(delta: float) -> bool:
	time += delta
	var before := _hauled
	_hauled = smoothstep(READY, READY + HAULING, time)
	var lifted := smoothstep(0.0, LIFTING, time - READY - HAULING)
	var since := time - READY - HAULING - LIFTING * 0.85
	humming = 0.85 if time > READY and _hauled < 1.0 else 0.7 if _hauled == 1.0 and lifted < 1.0 else 0.0
	revving = 1.0 + clampf(since, 0.0, 1.0) * 0.55
	if _hauled < 1.0:
		_haul(before)
		return false
	if before < 1.0:
		_haul(before)
		_on_deck = _truck.deck.global_transform.affine_inverse() * _car.global_transform
		thud = true
	_truck.deploy(1.0 - lifted)
	_place_truck(0.5 * PICK_UP * pow(maxf(since, 0.0), 2.0))
	_car.global_transform = _truck.deck.global_transform * _on_deck
	_truck.hook(_front_hook())
	return since > LEAVING


## It is over in less than this (s).
func ends_within(delay: float) -> bool:
	return time > READY + HAULING + LIFTING * 0.85 + LEAVING - delay


## The lorry, this far from where it was (m).
func _place_truck(distance: float) -> void:
	var here := _start + _heading * distance
	var front := _on_ground(here + _heading * TowTruck.FRONT_AXLE)
	var rear := _on_ground(here + _heading * TowTruck.REAR_AXLE)
	_truck.global_transform = _resting(front, rear, Vector2(TowTruck.FRONT_AXLE, TowTruck.REAR_AXLE))
	_truck.roll(distance - _driven)
	_truck.brake(distance == 0.0)
	_driven = distance


## The car, at this share of its way up, coming from another one.
func _haul(before: float) -> void:
	var from := _truck.deck_end().z - GAP - _nose()
	var on_deck := _truck.deck.transform * Vector3(0, 0, -TowTruck.STOP - _nose())
	var z := lerpf(from, on_deck.z, _hauled)
	var axles: Vector2 = _car.spec.axles
	_set_car(_under(z + axles.x), _under(z + axles.y), (_hauled - before) * (on_deck.z - from))
	_truck.hook(_front_hook())


## What carries the wheels at this place along the lorry: the deck, or the road.
func _under(z: float) -> Vector3:
	var here := _truck.global_transform * Vector3(0, 0, z)
	var road := _on_ground(here)
	var height := _truck.deck_height(z)
	if height == -INF:
		return road
	var deck := _truck.global_transform * Vector3(0, height, z)
	return deck if deck.y > road.y else road


func _front_hook() -> Vector3:
	return _car.global_transform * Vector3(0, 0.34, _nose() - 0.1)


# ------------------------------------------------------------------ picture

## From the other side of the road, first close to the car, then as far as the lorry, which drives away.
func film(camera: Camera, point: Vector3) -> void:
	var frame := Transform3D(Basis.looking_at(_heading, Vector3.UP, true), _start)
	var share := smoothstep(0.0, READY + HAULING + LIFTING, time)
	var place := frame * Vector3(lerpf(4.6, 5.6, share), lerpf(1.7, 2.3, share), lerpf(-14.0, -3.0, share))
	var target := point.lerp(_truck.get_global_transform_interpolated() * Vector3(0, 1.2, -0.5), 0.25 + 0.5 * share)
	camera.look_at_from_position(camera.clear_way(target, place), target)
	camera.fov = lerpf(50.0, 58.0, share)
