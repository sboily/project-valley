class_name Driver
extends RefCounted
## Autopilot. It knows where its car is on the road, aims for the line of road_path.gd a little further ahead, and
## chooses its pace from the bends to come. It is used by race opponents, for assisted driving, and to follow
## everyone's progress. What it sees around it: road_view.gd.
##
## Near the players, it holds the wheel and pedals of a real car (drive). Far from them, where the ground is not
## loaded, the car moves along the road without physics (slide).

const REACTION := 0.42  ## it aims for the point where it will be after this time (s)
const PACE_RHYTHM := 0.05  ## between two looks at the bends to come (s)
const CHOICE_RHYTHM := 0.1  ## assisted driving: between two looks at the other cars (s)
const HALT := Vector2(0.1, 0.5)  ## it holds the car still below this pace, wanted and real (m/s)
const HARDEST := 8.5  ## braking without physics (m/s²)
const JAM := 4.0  ## assisted driving: nose to nose for this long, the other one gives way (s)

var car: Car
var road_path: RoadPath
var world: World
var direction := 1.0  ## 1 towards Briançon, -1 towards Grenoble
var line: int = RoadPath.CLOSED  ## see RoadPath
var u := 0.0  ## place along the route and offset from the centre line, see road_path.gd
var n := 0.0
var v := 0.0  ## speed along the road (m/s)
var share := 0.6  ## share of the grip it uses
var push := 1.0  ## share of the throttle it allows itself
var top_speed := 60.0  ## (m/s)
var factor := 1.0  ## current pace, relative to its own
var ceiling := INF  ## pace imposed by whatever is ahead (m/s)
var shifted := 0.0  ## offset from its line, now and wanted (m, to the right when coming from Grenoble)
var wanted_shift := 0.0
var free_speed := 0.0  ## pace the road allows (m/s)
var _pace_wait := 0.0
var _choice_wait := 0.0
var _jammed := 0.0  ## assisted driving: how long it has been stopped behind someone with the throttle open (s)


func _init(world_: World, automatic: Car, toward := 1.0) -> void:
	world = world_
	road_path = world.road_path
	car = automatic
	direction = toward


## Reads the place of the car on the road again.
func locate() -> void:
	var place := road_path.locate(car.global_position + world.offset, u)
	u = place.x
	n = place.y
	v = car.linear_velocity.dot(road_path.forward(u)) * direction


## Furthest offset from the centre line that stays on the road.
func _edge(at_u: float) -> float:
	return maxf(road_path.half_width(at_u) - RoadPath.WIDE, 0.2)


## Offset from the centre line it aims for at that place, without leaving the road.
func target_gap(at_u: float) -> float:
	var edge := _edge(at_u)
	return clampf(road_path.offset_at(line, at_u) + shifted, -edge, edge)


func grip() -> float:
	var here := road_path.point_at(road_path.kept_inside(u + direction * v * 1.2 / road_path.spacing, u), 0.0) - world.offset
	return float(car.spec.grip) * car.extra_grip * world.weather.grip(here, v)


## Target pace: what the road allows, according to its temper, and what the others allow.
func _pace(delta: float) -> float:
	_pace_wait -= delta
	if _pace_wait <= 0.0:
		_pace_wait = PACE_RHYTHM
		var g := grip() * RunningGear.GRAVITY
		free_speed = road_path.pace(line, u, direction, v, g * share, braking(g, share))
	var desired := minf(free_speed * (1.0 - 0.03 * minf(absf(shifted), 3.0)), top_speed) * factor
	return clampf(minf(desired, ceiling), 0.0, 100.0)


## How hard it plans to brake (m/s²), when the road holds g and it uses this share of it.
static func braking(g: float, of_grip: float) -> float:
	return g * minf(of_grip, 0.8) * 0.8 * RunningGear.BRAKING_HOLD


# ------------------------------------------------------------------ at the wheel

## Holds the wheel and pedals for one physics step.
func drive(delta: float) -> void:
	locate()
	shifted = move_toward(shifted, wanted_shift, delta * clampf(v * 0.10, 0.25, 2.6))
	car.steer_input = steer()
	var pace := _pace(delta)
	if pace < HALT.x and absf(v) < HALT.y:  # nothing to do but wait; the brake pedal would engage reverse
		car.gas = 0.0
		car.brake = 0.0
		car.handbrake = 1.0
		return
	var gap := pace - v
	car.gas = clampf(gap * 0.55 + 0.12, 0.0, 1.0) * lerpf(minf(push * 2.0, 1.0), push, clampf(v / 22.0, 0.0, 1.0))  # it pulls away decisively
	car.brake = clampf(-gap * 0.28 - 0.1, 0.0, 1.0)
	car.handbrake = 0.0


## The steering (-1 to 1) that leads to the line.
func steer() -> float:
	var distance := clampf(3.6 + absf(v) * REACTION, 5.0, 26.0)
	var at_u := road_path.kept_inside(u + direction * distance / road_path.spacing, u)
	var aim := road_path.point_at(at_u, target_gap(at_u)) - world.offset
	var seen := car.global_basis.inverse() * (aim - car.global_position)
	var angle := atan2(seen.x, seen.z)
	var curve := 2.0 * sin(clampf(angle, -1.5, 1.5)) / maxf(Vector2(seen.x, seen.z).length(), 1.0)
	var pace := maxf(car.linear_velocity.dot(car.global_basis.z), 0.0)
	var wheels := atan(curve * car.running_gear.wheelbase) * (1.0 + pace * pace * RunningGear.UNDERSTEER)
	return clampf(wheels * (1.0 + pace * CarControls.EASING) / float(car.spec.steer_angle), -1.0, 1.0)


## Where to pass, and at what pace: its line if it is clear, otherwise one side or the other of what is in the way,
## otherwise behind. alone: nobody can be hit, the road is all its own.
func choose(alone := false) -> void:
	var others := RoadView.around(self)
	if others.is_empty() or alone:
		wanted_shift = 0.0
		ceiling = INF
		return
	var ideal := road_path.offset_at(line, road_path.kept_inside(u + direction * v * 0.8 / road_path.spacing, u))
	var highest := -INF
	var held := 0.0
	for place in _places_to_pass(others, ideal):
		var possible := free_speed
		for other in others:
			possible = minf(possible, other.speed_beside(place, n, v))
		var score := possible - 0.7 * absf(place - ideal) - 0.5 * absf(place - n)
		if score > highest:
			highest = score
			wanted_shift = place - ideal
			held = possible
	ceiling = INF if held >= free_speed else maxf(held, 0.0)
	for other in others:  # until it has changed lanes
		if other.distance > 0.0 and absf(n - other.n) < other.width + 0.1:
			ceiling = minf(ceiling, maxf(other.speed + (other.distance - other.length - 1.0) / 0.55, 0.0))


## Offsets from the centre line worth considering: its line, where it is, and both sides of each car.
func _places_to_pass(others: Array[RoadView.Neighbour], ideal: float) -> Array[float]:
	var edge := _edge(u)
	var places: Array[float] = [clampf(ideal, -edge, edge), clampf(n, -edge, edge)]
	for other in others:
		for side: float in [-1.0, 1.0]:
			var place := other.n + side * (other.width + 0.45)
			if absf(place) <= edge:
				places.append(place)
	return places


# ------------------------------------------------------------------ assisted driving

## The player has the pedal and chooses their place on the road; the rest happens by itself. False if the car is not on
## the route: they then drive without help.
func assist(delta: float, foot: float, brake_demand: float, side: float) -> bool:
	locate()
	var ahead := car.global_basis.z.dot(road_path.forward(u))
	if absf(n) > road_path.half_width(u) + 5.0 or absf(ahead) < 0.35 or absf((car.global_position + world.offset).y - road_path.point_at(u, n).y) > 4.0:
		return false
	direction = signf(ahead)
	v = car.linear_velocity.dot(road_path.forward(u)) * direction
	if line != RoadPath.CLOSED:
		line = RoadPath.OUTBOUND if direction > 0.0 else RoadPath.INBOUND
	_choice_wait -= delta
	if _choice_wait <= 0.0:
		_choice_wait = CHOICE_RHYTHM
		if side == 0.0:
			choose()
		else:
			_go_to_side(side)
	_get_out_of_jam(delta, foot)
	shifted = move_toward(shifted, wanted_shift, delta * clampf(v * 0.13, 0.3, 3.2))
	car.steer_input = move_toward(car.steer_input, steer(), delta * 8.0)
	var gap := _pace(delta) - v
	car.gas = move_toward(car.gas, minf(foot, clampf(gap * 0.5 + 0.1, 0.0, 1.0)), delta * 4.0)
	car.brake = move_toward(car.brake, maxf(brake_demand, clampf(-gap * 0.28 - 0.1, 0.0, 1.0)), delta * 6.0)
	return true


## The player chooses their side (-1 to 1; fully to one side: right at the edge): follow what is in the way ahead, and
## do not go left if someone is coming.
func _go_to_side(side: float) -> void:
	var base := road_path.offset_at(line, u)
	var goal := -direction * signf(side) * _edge(u)
	var aim := base + (goal - base) * absf(side)
	wanted_shift = aim - base
	ceiling = INF
	for other in RoadView.around(self):
		if other.distance < 0.0:
			continue
		if other.is_oncoming():
			if absf(aim - other.n) < other.width + 0.3 and other.distance < (v - other.speed) * 3.5 + 12.0:
				wanted_shift = 0.0
		elif absf(n - other.n) < other.width + 0.15:
			var follow := other.speed + (other.distance - other.length - 2.0) / 0.8
			var moving_over := absf(aim - other.n) > other.width and other.distance > other.length + 0.6
			ceiling = minf(ceiling, maxf(follow, 3.0 if moving_over else 0.0))  # at walking pace, while moving over


## Nose to nose: the other one gives way, a child could not find a way out.
func _get_out_of_jam(delta: float, foot: float) -> void:
	_jammed = _jammed + delta if foot > 0.3 and v < 0.5 and ceiling < 1.0 else 0.0
	if _jammed > JAM:
		_jammed = 0.0
		world.traffic.clear_way(car.global_position + world.offset, 14.0)


# ------------------------------------------------------------------ without physics

## Moves along the road without physics.
func slide(delta: float) -> void:
	shifted = move_toward(shifted, wanted_shift, delta * clampf(v * 0.10, 0.25, 2.6))
	var desired := _pace(delta)
	var spec := car.spec
	var acceleration: float = minf(float(spec.grip) * car.extra_grip * 5.5, push * car.extra_power * car.drivetrain.max_power() / (car.mass * maxf(v, 4.0))) - spec.air * v * v / car.mass
	v = clampf(v + clampf((desired - v) * 1.5, -HARDEST, maxf(acceleration, 0.2)) * delta, 0.0, 100.0)
	u = road_path.kept_inside(u + direction * v * delta / road_path.spacing, u)
	n = move_toward(n, target_gap(u), delta * clampf(v * 0.12, 0.2, 3.0))
	set_down()


## Puts the car at its place (u, n), on the ground if it is loaded, facing the way it goes.
func set_down() -> void:
	var p := road_path.point_at(u, n) - world.offset
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * 3.0, Car.GROUND_LAYER)
	var ground := world.get_world_3d().direct_space_state.intersect_ray(ray)
	if not ground.is_empty():
		p.y = ground.position.y
	car.global_transform = Transform3D(Basis.looking_at(road_path.forward(u) * direction, Vector3.UP, true), p)


## Sets the car down on the ground and gives it its physics back, at the speed it was going.
func let_go() -> void:
	set_down()
	car.hold_still()
	car.freeze = false
	car.launch_at(v)


## Back on its line, where it is, at this speed.
func start_again(speed: float) -> void:
	n = road_path.offset_at(line, u)
	shifted = 0.0
	v = speed
	let_go()


## Its line has changed: it stays where it is for now.
func stay_aside() -> void:
	shifted = n - road_path.offset_at(line, u)
