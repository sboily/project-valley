class_name CrashSensor
extends RefCounted
## Feels the blows that a player's car receives: a sudden change of speed while something touches its bodywork. A blow lasts
## several steps of the physics: it is only told once it is over.

const MEMORY := 0.08  ## what is added up: the changes of speed of about this long (s)
const TOUCH := 0.05  ## something touched the car less than this long ago (s)
const LIGHTEST := 2.0  ## below this change of speed, nothing is told (m/s)

var _car: Car
var _last := Vector3.ZERO  ## velocity at the previous step
var _placed := true  ## the car has just been set down: its change of speed is not a blow
var _sum := Vector3.ZERO
var _highest := Vector3.ZERO
var _since := INF  ## the last touch (s)
var _touched := AABB()
var _middle := Vector3.ZERO  ## of the touches, by weight
var _weight := 0.0


func _init(car: Car) -> void:
	_car = car
	car.stopped_car.connect(func() -> void: _placed = true)


## To be called at each step; returns the blow that has just ended, or nothing.
func feel(delta: float) -> Blow:
	var change := _car.linear_velocity - _last
	_last = _car.linear_velocity
	if _car.freeze or _placed:
		_placed = _car.freeze
		_forget()
		return null
	_since += delta
	_note_touches()
	_sum = (_sum + change) * exp(-delta / MEMORY)
	if _since > TOUCH:
		_forget()
		return null
	if _sum.length() > _highest.length():
		_highest = _sum
		return null
	if _highest.length() < LIGHTEST:
		return null
	var blow := _tell()
	_forget()
	return blow


func _forget() -> void:
	_sum = Vector3.ZERO
	_highest = Vector3.ZERO
	_weight = 0.0


func _note_touches() -> void:
	var state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	var into_car := _car.global_transform.affine_inverse()
	for i in state.get_contact_count():
		var place := into_car * state.get_contact_local_position(i)
		var weight := state.get_contact_impulse(i).length() + 1.0
		_touched = AABB(place, Vector3.ZERO) if _weight == 0.0 else _touched.expand(place)
		_middle = place if _weight == 0.0 else _middle.lerp(place, weight / (_weight + weight))
		_weight += weight
		_since = 0.0


func _tell() -> Blow:
	var blow := Blow.new()
	blow.change = _highest.length()
	blow.push = _car.global_basis.inverse() * _highest.normalized()
	blow.place = _middle
	blow.breadth = _touched.size.length()
	return blow
