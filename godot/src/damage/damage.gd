class_name Damage
extends RefCounted
## What collisions have done to a player's car: dented bodywork, broken headlights, cracked windscreen, a car that pulls to
## one side, an engine that weakens, smokes and finally gives up. How much depends on the "damage" setting; assisted driving
## forgives everything. Each car keeps its own damage until it is repaired (assistance.gd, towing.gd).

signal changed

const HARMLESS := 4.2  ## a smaller change of speed leaves no trace: about 15 km/h into a wall (m/s)
const FATAL := 12.0  ## this much more, and the engine gives up at once (m/s)
const WORSE := 1.3  ## the harder the blow, the more it costs: exponent
const SPARED := {front = 1.0, side = 0.6, rear = 0.45, below = 0.5}  ## share of a blow that reaches the engine
const LAMP_BREAKS := 3.0  ## beyond the harmless change of speed (m/s)
const GLASS_BREAKS := 5.0
const WHEEL_BENDS := 2.5
const MOST_PULL := 0.012  ## angle of the front wheels when the steering wheel is straight (rad)
const MOST_BLOWS := 3  ## that the windscreen can show
const WEAKENING := 0.35  ## from this wear on, the engine loses its strength
const LEAST_POWER := 0.45  ## share left just before it gives up
const SMOKING := 0.5
const COUGHING := 0.7  ## from this wear on, the engine misses now and then
const PATCHED := 0.4  ## wear left by a repair on the spot
const BILL := {towing = 95.0, bodywork = 3600.0, lamp = 290.0, glass = 420.0, steering = 260.0, engine = 3400.0}  ## prices (€)

var wear := 0.0  ## of the engine and all that keeps the car going: at 1 it stops for good
var pull := 0.0  ## to the left when positive (rad)
var broken_lamps := Vector2.ZERO  ## 1 for a broken headlight: left, right
var blows: Array[Vector4] = []  ## on the windscreen, see cracks.gdshader
var dents := Dents.new()
var _cough := 0.0  ## time left until the engine runs evenly again (s)
var _chance := RandomNumberGenerator.new()


## Share of what a collision does in reality, as the player chose it; 0: nothing at all.
static func harshness() -> float:
	return Settings.DAMAGES[Settings.value("damage")][1]


func broken_down() -> bool:
	return wear >= 1.0


## How many pieces of glass are broken.
func broken_glass() -> int:
	return blows.size() + int(broken_lamps.x + broken_lamps.y)


func is_new() -> bool:
	return wear == 0.0 and dents.list.is_empty()


## blow: what the car has just felt; spec: of the car, see garage.gd.
func take(blow: Blow, spec: Dictionary) -> void:
	var share := harshness()
	var beyond := blow.change - HARMLESS
	if share <= 0.0 or beyond <= 0.0:
		return
	var from_below := blow.push.y > 0.7
	var zone: String = "below" if from_below else "front" if blow.push.z < -0.6 else "rear" if blow.push.z > 0.6 else "side"
	wear = minf(wear + pow(beyond / FATAL, WORSE) * share * float(SPARED[zone]), 1.0)
	var force := beyond * lerpf(0.55, 1.0, share)
	if not from_below:
		var dent := dents.add(blow, force)
		_break_lamps(dent, force, spec.headlights)
		_bend_wheels(blow, force)
	if force > GLASS_BREAKS and (zone == "front" or blow.place.y > spec.head.y):
		_crack_glass(blow)
	changed.emit()


func _break_lamps(dent: Dents.Dent, force: float, lamp: Vector3) -> void:
	if force < LAMP_BREAKS:
		return
	for side in 2:
		var place := lamp * Vector3(1.0 - 2.0 * side, 1.0, 1.0)
		if place.distance_to(dent.place) < dent.radius * 0.85:
			broken_lamps[side] = 1.0


## A front wheel that has been knocked no longer points straight ahead.
func _bend_wheels(blow: Blow, force: float) -> void:
	if force < WHEEL_BENDS or blow.place.z < 0.3 or absf(blow.place.x) < 0.25:
		return
	pull = clampf(pull + signf(blow.place.x) * 0.0012 * force, -MOST_PULL, MOST_PULL)


func _crack_glass(blow: Blow) -> void:
	if blows.size() == MOST_BLOWS:
		return
	var place := Vector2(clampf(blow.place.x, -0.45, 0.45) + _chance.randf_range(-0.15, 0.15), _chance.randf_range(0.14, 0.42))
	blows.append(Vector4(place.x, place.y, _chance.randf_range(0.28, 0.5), _chance.randf()))


# ------------------------------------------------------------------ the engine

## Share of its torque that the engine still gives.
func engine_share() -> float:
	if broken_down():
		return 0.0
	return lerpf(1.0, LEAST_POWER, smoothstep(WEAKENING, 1.0, wear)) * (0.1 if is_coughing() else 1.0)


## The engine misses, for a moment.
func is_coughing() -> bool:
	return _cough > 0.0


## Smoke under the bonnet, from 0 to 1.
func smoke() -> float:
	return smoothstep(SMOKING, 1.0, wear)


## A tired engine misses for a moment, more and more often.
func run(delta: float) -> void:
	_cough -= delta
	if wear > COUGHING and _cough < -0.6 and _chance.randf() < delta * lerpf(0.4, 1.6, (wear - COUGHING) / (1.0 - COUGHING)):
		_cough = _chance.randf_range(0.08, 0.3)


# ------------------------------------------------------------------ repairs

## As good as new.
func repair() -> void:
	if is_new():
		return
	wear = 0.0
	pull = 0.0
	broken_lamps = Vector2.ZERO
	blows.clear()
	dents.clear()
	changed.emit()


## Repaired on the spot: the car runs, straight, with its headlights; its bodywork stays as it is.
func patch_up() -> void:
	wear = minf(wear, PATCHED)
	pull = 0.0
	broken_lamps = Vector2.ZERO
	changed.emit()


## What a garage asks for (€).
func bill() -> float:
	var price: float = BILL.towing + BILL.engine * wear + BILL.lamp * (broken_lamps.x + broken_lamps.y) + BILL.glass * float(not blows.is_empty())
	return price + BILL.bodywork * dents.total() + (BILL.steering if pull != 0.0 else 0.0)
