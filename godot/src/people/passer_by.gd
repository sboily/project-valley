class_name PasserBy
extends MeshInstance3D
## Someone in the street. They walk along the pavements, on the right when there is room, wait for the road to be clear
## before crossing it, and get out of the way of the cars: nobody can be hurt. Others stand there, look around, make a call
## or talk to someone.

enum {WALKING, WAITING, STANDING, FLEEING}
const LEVELS: Array[float] = [10.0, 32.0]  ## distance up to which the first two levels of detail are used (m)
const SHADOWS := 70.0  ## beyond, their shadow is not seen (m)
const LEAD := 0.7  ## they walk towards a place this far ahead of them on their way (m)
const FLIGHT := 4.6  ## m/s
const TURNING := 6.0  ## rad/s
const RECOVERING := 1.8  ## time to get over a fright (s)
const PATIENCE := 40.0  ## then they give up crossing there (s)
const KERB := 0.2  ## not walked on (m)
const BLEND := 0.3  ## from one motion to the next (s)
const FEEL := 0.3  ## between two looks at the ground under their feet (s)
const BESIDE := 0.62  ## between two people who walk together (m)
const ON_THE_SPOT: Array[int] = [Figures.IDLE, Figures.LOOK, Figures.IDLE, Figures.CALL, Figures.TEXT]

var figure: Figures.Figure
var way: Walkways.Way
var s := 0.0  ## place along the way (m)
var toward := 1.0  ## 1: to the end of the way, -1: to its start
var aside := 0.0  ## where they walk: distance to the left of the line, for someone who follows the way (m)
var state := WALKING
var friend: PasserBy  ## the one they walk beside, or talk to
var stays := false  ## does not walk: stands there
var crosses := true  ## the road may be crossed
var next: Walkways.Way  ## the one they are about to take
var waited := 0.0  ## before crossing (s)

var _watch: StreetWatch
var _ways: Walkways
var _random: RandomNumberGenerator
var _pace := 1.0  ## compared with the usual pace of this figure
var _gait := Figures.WALK
var _speed := 0.0
var _heading := Vector3.BACK
var _motion := Figures.IDLE
var _row := 0.0  ## of the picture of the motion
var _previous := 0.0  ## the one that the previous motion ended with
var _blend := 0.0
var _lightness := 1.0
var _wish := 0.0  ## where they are moving to, from "aside"
var _away := Vector3.ZERO
var _fright := 0.0  ## s
var _feel := 0.0
var _lift := 0.0  ## the ground is this much higher than the way (m)
var _until := 0.0  ## time left before doing something else (s)
var _side := 1.0  ## of their friend, when they walk together: 1 for the left of the way
var _umbrella: Node3D


func _init(which: Figures.Figure, ways: Walkways, watch: StreetWatch, random: RandomNumberGenerator) -> void:
	figure = which
	_ways = ways
	_watch = watch
	_random = random
	_pace = random.randf_range(0.88, 1.12)
	_gait = Figures.STROLL if random.randf() < 0.2 else Figures.WALK
	_lightness = random.randf_range(0.82, 1.1)
	_feel = random.randf() * FEEL
	mesh = figure.meshes[-1]
	scale = Vector3.ONE * random.randf_range(0.95, 1.04)


## Puts them there. offset: of the world, see World.offset.
func set_down(where: Walkways.Way, at: float, direction: float, offset: Vector3) -> void:
	way = where
	s = at
	toward = direction
	_keep_right()
	aside = _wish
	_heading = way.forward(s) * toward
	position = _on_way(s, aside) - offset
	_turn(1.0)
	_play(_gait)


## They will stand there, their back to the houses, or facing someone.
func stay(to_the_left: float, facing: Vector3, offset: Vector3) -> void:
	stays = true
	state = STANDING
	aside = to_the_left
	_wish = aside
	_heading = facing
	position = _on_way(s, aside) - offset
	_turn(1.0)
	_do_something()


## An umbrella to open, or null: they close theirs. In the rain, nobody stands there any more.
func carry(umbrella: Node3D) -> void:
	if _umbrella != null:
		_umbrella.queue_free()
	_umbrella = umbrella
	if umbrella != null:
		add_child(umbrella)
		umbrella.visible = false  # until the hand is raised
		if stays:
			stays = false
			_until = 0.0
	_play(Figures.IDLE if umbrella == null else _suited(_motion))


func is_covered() -> bool:
	return _umbrella != null


## distance: to the nearest camera (m).
func live(delta: float, offset: Vector3, distance: float) -> void:
	_escape(delta)
	match state:
		WALKING, WAITING:
			_walk(delta, offset)
		STANDING:
			_stand(delta)
		FLEEING:
			_flee(delta)
	var push := _watch.push(position)
	position += Vector3(push.x, 0.0, push.z)
	_follow_ground(delta, offset, distance)
	_turn(delta)
	_animate(delta)
	_show(distance)


## Two people meet: this one gives way. Returns false if there is no room for it.
func pass_by(other: PasserBy) -> bool:
	var most := _most_aside(s)
	var side := 1.0 if aside > other.aside or aside == other.aside and toward > 0.0 else -1.0
	for direction: float in [side, -side]:
		var there := other.aside + direction * 0.68
		if absf(there) <= most + 0.05:
			_wish = there
			return true
	return false


func slow_down(pace: float) -> void:
	_speed = minf(_speed, pace)


func turn_back() -> void:
	toward = -toward
	next = null
	state = WALKING
	_keep_right()


func is_crossing() -> bool:
	return way.kind == Walkways.ZEBRA and state == WALKING


func is_waiting_at_zebra() -> bool:
	return state == WAITING and next != null and next.kind == Walkways.ZEBRA


# ------------------------------------------------------------------ on the way

func _on_way(at: float, left: float) -> Vector3:
	return way.place(at) + Vector3.UP.cross(way.forward(at)) * left


func _most_aside(at: float) -> float:
	return maxf(way.room_at(at) - KERB, 0.0)


func _keep_right() -> void:
	_wish = -toward * minf(_most_aside(s), 1.3) * _random.randf_range(0.2, 0.95)


func _walk(delta: float, offset: Vector3) -> void:
	aside = move_toward(aside, clampf(_wish, -_most_aside(s), _most_aside(s)), 0.5 * delta)
	var goal := _goal(offset)
	var gap := goal - position
	gap.y = 0.0
	var distance := gap.length()
	if friend == null:
		var tries := 0
		while distance < LEAD and state == WALKING and tries < 4:  # the goal moves on along the way
			tries += 1
			_advance(LEAD - distance + 0.02)
			gap = _goal(offset) - position
			gap.y = 0.0
			distance = gap.length()
	if state == WAITING:
		_wait_to_cross(delta, distance)
	var motion := figure.motions[_suited(Figures.WALK)]
	var wanted := motion.pace * scale.x * _pace * (1.15 if way.kind == Walkways.ZEBRA else 1.0)
	if friend != null:
		wanted = clampf(distance * 1.6, 0.0, wanted * 1.35)
	elif state == WAITING and distance < 0.35:
		wanted = 0.0
	_speed = move_toward(_speed, wanted, 3.0 * delta)
	if _speed > 0.15 and distance > 0.02:
		_heading = gap / distance
		position += _heading * minf(_speed * delta, distance)
		_play(_suited(Figures.WALK))
	else:
		_play(_suited(Figures.IDLE))


## Where they are walking to, in the scene: a little further along the way, or beside their friend.
func _goal(offset: Vector3) -> Vector3:
	if friend == null:
		return _on_way(s, aside) - offset
	way = friend.way
	s = friend.s
	toward = friend.toward
	var most := _most_aside(s) + 0.1
	for side: float in [_side, -_side]:
		if absf(friend.aside + side * BESIDE) < most:
			_side = side
			return _on_way(s, friend.aside + side * BESIDE) - offset
	return friend.position - friend._heading * 0.2  # no room for two: one behind the other


func _advance(distance: float) -> void:
	s += toward * distance
	if s >= 0.0 and s <= way.length:
		return
	s = clampf(s, 0.0, way.length)
	if next == null:
		next = _choose()
	if next == null:
		turn_back()
	elif next.kind != Walkways.ALONG_PAVEMENT and not _can_cross():
		state = WAITING
		waited = 0.0
	else:
		_take(next)


## The next way: rather straight on, and rather on the pavement.
func _choose() -> Walkways.Way:
	var node := way.end if toward > 0.0 else way.start
	var heading := way.forward(s) * toward
	var best: Walkways.Way = null
	var most := 0.0
	for other in _ways.leaving(node, way):
		if other.kind == Walkways.ZEBRA and not crosses:
			continue
		var forward := other.forward(0.0) if other.start == node else -other.forward(other.length)
		var weight := (1.3 + forward.dot(heading)) * (1.0 if other.kind == Walkways.ALONG_PAVEMENT else 0.6)
		weight *= _random.randf()
		if weight > most:
			most = weight
			best = other
	return best


func _can_cross() -> bool:
	return _watch.is_clear(next.points[0] - _offset(), next.points[-1] - _offset(), 1.2)


func _offset() -> Vector3:
	return (get_parent() as PassersBy).offset()


func _take(other: Walkways.Way) -> void:
	var node := way.end if toward > 0.0 else way.start
	way = other
	toward = 1.0 if other.start == node else -1.0
	s = 0.0 if toward > 0.0 else other.length
	next = null
	state = WALKING
	aside = clampf(aside, -_most_aside(s), _most_aside(s))
	_keep_right()


## At the edge of the pavement, looking across the road.
func _wait_to_cross(delta: float, distance: float) -> void:
	waited += delta
	_until -= delta
	if distance < 0.35:
		_heading = (next.points[-1] - next.points[0]) * (1.0 if next.start == (way.end if toward > 0.0 else way.start) else -1.0)
		_heading.y = 0.0
		_heading = _heading.normalized()
	if waited > PATIENCE:
		turn_back()
	elif _until <= 0.0:
		_until = 0.25
		if waited > 0.6 and _can_cross():
			_take(next)


# ------------------------------------------------------------------ standing

func _stand(delta: float) -> void:
	_speed = 0.0
	_until -= delta
	if stays and friend != null and not friend.stays:  # frightened by a car, and gone
		friend = null
	if _until <= 0.0:
		if stays:
			_do_something()
		else:
			state = WALKING


func _do_something() -> void:
	_until = _random.randf_range(6.0, 14.0)
	if friend != null and is_instance_valid(friend):
		var talks := friend._motion != Figures.TALK
		_play(Figures.TALK if talks else Figures.LISTEN)
	else:
		_play(ON_THE_SPOT[_random.randi() % ON_THE_SPOT.size()])


# ------------------------------------------------------------------ cars

func _escape(delta: float) -> void:
	var away := _watch.escape(position, way.kind != Walkways.ALONG_PAVEMENT or way.liveliness == Walkways.OLD_TOWN)
	if away != Vector3.ZERO:
		if state != FLEEING:
			state = FLEEING
			next = null
			_feel = 0.0
			_away = away if not _hits_wall(away) else -away if not _hits_wall(-away) else Vector3.ZERO
		_fright = 0.35
	elif state == FLEEING:
		_fright -= delta
		if _fright <= 0.0:  # they watch the car go away, then go on
			state = STANDING
			_until = RECOVERING
			if stays:
				stays = false
				friend = null
			_play(_suited(Figures.IDLE))


func _flee(delta: float) -> void:
	if _away != Vector3.ZERO and _hits_wall(_away):
		_away = Vector3.ZERO
	if _away == Vector3.ZERO:
		_speed = 0.0
		_play(Figures.IDLE)
		return
	_speed = move_toward(_speed, FLIGHT, 14.0 * delta)
	_heading = _away
	position += _away * _speed * delta
	_play(Figures.RUN)


func _hits_wall(direction: Vector3) -> bool:
	var chest := position + Vector3.UP * 1.1
	return not _ray(chest, chest + direction * 0.9).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Car.GROUND_LAYER))


# ------------------------------------------------------------------ what one sees of them

## The altitude of the way is right on its line; close by, that of the ground is looked for.
func _follow_ground(delta: float, offset: Vector3, distance: float) -> void:
	var level := way.place(s).y - offset.y
	_feel -= delta
	if _feel <= 0.0 and distance < 45.0:
		_feel = 0.08 if state == FLEEING else FEEL
		var feet := Vector3(position.x, level + _lift, position.z)
		var ground := _ray(feet + Vector3.UP * 1.0, feet + Vector3.DOWN * 1.2)
		if not ground.is_empty():
			_lift = ground.position.y - level
	position.y = lerpf(position.y, level + _lift, minf(delta * 9.0, 1.0)) if absf(position.y - level - _lift) < 1.0 else level + _lift


func _turn(delta: float) -> void:
	var angle := atan2(_heading.x, _heading.z)
	rotation.y = rotate_toward(rotation.y, angle, TURNING * delta) if delta < 1.0 else angle


## The motion that suits them: some are in no hurry, and an umbrella keeps one hand up.
func _suited(motion: int) -> int:
	if _umbrella == null:
		return _gait if motion == Figures.WALK else motion
	return Figures.WALK_IN_RAIN if motion in [Figures.WALK, Figures.STROLL, Figures.WALK_IN_RAIN] else Figures.IDLE_IN_RAIN


func _play(motion: int) -> void:
	if motion == _motion and _row > 0.0:
		return
	_previous = _row
	_blend = 1.0 if _row > 0.0 else 0.0
	_motion = motion
	var played := figure.motions[motion]
	_row = lerpf(played.first, played.last, _random.randf() * 0.99)


func _animate(delta: float) -> void:
	var motion := figure.motions[_motion]
	_row += motion.rate * delta * (_speed / (motion.pace * scale.x) if motion.pace > 0.0 else 1.0)
	_row = motion.first + fposmod(_row - motion.first, motion.last - motion.first)
	_blend = move_toward(_blend, 0.0, delta / BLEND)
	set_instance_shader_parameter("pose", Vector4(_row, _previous, _blend, _lightness))
	if _umbrella != null:
		_umbrella.visible = not motion.grips.is_empty()
		if _umbrella.visible:
			_umbrella.position = motion.grips[int(_row - motion.first)]


func _show(distance: float) -> void:
	var level := 0 if distance < LEVELS[0] else 1 if distance < LEVELS[1] else 2
	if mesh != figure.meshes[level]:
		mesh = figure.meshes[level]
	cast_shadow = SHADOW_CASTING_SETTING_ON if distance < SHADOWS else SHADOW_CASTING_SETTING_OFF
