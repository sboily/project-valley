class_name TrafficCar
extends RigidBody3D
## A car of the traffic: what it is made of, its lights, its place on the lane, and its physics once hit. traffic.gd
## drives it.

const LEGIBLE := 60.0  ## its number plate can be read closer than this (m)
const SKI_BOXES := 0.2  ## share of the cars that carry one, among those that may
const HEADLIGHT := 42.0  ## strength of the dipped headlights, at night
const SUSPENSION := Vector2(0.10, 0.14)  ## after a crash: wheel travel downwards and upwards (m)
const SAG := 0.07  ## how far its own weight compresses a spring (m)
const CRASH_GRIP := 0.75  ## tyre grip once crashed

static var _halo_meshes := {}  ## model -> light points

var lane := 0  ## 0 = outbound, 1 = return, then those of the side roads: see traffic_lanes.gd
var s := 0.0  ## distance covered along the lane (m)
var v := 0.0  ## (m/s)
var model := 0
var spec: Dictionary  ## its entry of TrafficModels.LIST
var half_size: Vector2  ## half width and half length (m)
var temper := 1.0  ## driver in more or less of a hurry
var horn := false  ## read by road_sounds.gd
var turns_off := -1  ## 1: it will take the next side road; 0: it will not; -1: not decided yet
var lane_points: Dictionary[int, int] = {}  ## after a crash: nearest point on each lane
var _crash_time := 0.0  ## time since the crash (s), 0 = driving normally
var _stopped_for := 0.0
var _alert := 0.0  ## time during which they will keep honking and flashing their headlights (s)
var _alarm := 0.0  ## how long they have been alarmed (s)
var _flash := false
var _braking := false
var _dark := false
var _pitch := 0.0
var _steering := 0.0
var _turned := 0.0  ## angle of the wheels (rad)
var _wheels: Array[MeshInstance3D] = []
var _body: MeshInstance3D
var _halo := MeshInstance3D.new()
var _headlight := SpotLight3D.new()


func _init(which: int, random: RandomNumberGenerator) -> void:
	model = which
	spec = _find_spec()
	half_size = Vector2(spec.half_width, spec.length / 2.0)
	temper = random.randf_range(0.86, 1.04) * (0.9 if spec.mass > 5000.0 else 1.0)
	mass = spec.mass
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = Car.CARS_LAYER
	collision_mask = Car.GROUND_LAYER | Car.CARS_LAYER
	linear_damp = 0.05
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.42, 0)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.6
	_build_collision()
	_build_body(spec.paint[random.randi() % spec.paint.size()])
	_add_plates(random)
	if spec.has("carries") and random.randf() < SKI_BOXES:
		_add_ski_box(random)
	_build_lights()


func _find_spec() -> Dictionary:
	return TrafficModels.LIST[model]


func _body_mesh() -> Mesh:
	return Props.car_part("body_%d" % model)


## The road it is on ends here, or it turns off. place: along the new lane (m).
func change_lane(new_lane: int, place: float) -> void:
	lane = new_lane
	s = place
	turns_off = -1


func _build_collision() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(spec.half_width * 1.92, spec.height - 0.30, spec.length - 0.10)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.22 + box.size.y / 2.0
	add_child(shape)


func _build_body(tint: Color) -> void:
	_body = _part(_body_mesh())
	_body.set_instance_shader_parameter("tint", tint)
	_body.set_instance_shader_parameter("lights", 1.0)
	for i in 4:
		var wheel := _part(Props.car_part("wheel_%d" % spec.wheel_design))
		var side := 1.0 if i % 2 == 0 else -1.0
		wheel.position = Vector3(side * spec.track, spec.wheel, _axle_z(i < 2))
		wheel.set_instance_shader_parameter("height", spec.wheel)
		_wheels.append(wheel)
	add_child(Props.contact_shadow(Vector4(spec.half_width, half_size.y, _axle_z(true), _axle_z(false)), spec.track - 0.10))


func _add_plates(random: RandomNumberGenerator) -> void:
	var plates := MeshInstance3D.new()
	plates.mesh = NumberPlate.mesh(NumberPlate.random(random), NumberPlate.random_department(random), NumberPlate.on_car(spec.plates))
	plates.layers = Car.CARS_VISUAL_LAYER
	plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plates.visibility_range_end = LEGIBLE
	_body.add_child(plates)


func _add_ski_box(random: RandomNumberGenerator) -> void:
	var box := _part(Props.car_part("ski_box"))
	box.reparent(_body, false)
	box.position = Vector3(0, spec.height + 0.02, -0.09 * spec.length)
	box.set_instance_shader_parameter("tint", [Color(0.05, 0.05, 0.055), Color(0.30, 0.31, 0.33), Color(0.8, 0.8, 0.79)][random.randi() % 3])


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.visibility_range_end = 1000.0
	part.layers = Car.CARS_VISUAL_LAYER
	part.set_instance_shader_parameter("rolling", 1.0)
	add_child(part)
	return part


func _axle_z(front: bool) -> float:
	return half_size.y - float(spec.axles.x if front else spec.axles.y)


# ------------------------------------------------------------------ lights

## At night: a beam ahead, and lights that can be seen from afar.
func _build_lights() -> void:
	if not _halo_meshes.has(model):
		_halo_meshes[model] = _halo_mesh()
	_halo.mesh = _halo_meshes[model]
	_halo.material_override = LampGlow.halo()
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.extra_cull_margin = 3.0
	add_child(_halo)
	_headlight.transform = Transform3D(Basis.looking_at(Vector3(0, -0.02, 1.0)), Vector3(0, spec.lamps.x, half_size.y + 0.05))
	_headlight.light_projector = LampGlow.beam(false)
	_headlight.light_energy = HEADLIGHT
	_headlight.light_color = Headlights.TINT
	_headlight.light_specular = 0.5
	_headlight.spot_range = 60.0
	_headlight.spot_angle = LampGlow.OPENING
	_headlight.spot_angle_attenuation = 0.05
	_headlight.spot_attenuation = 1.15
	_headlight.light_cull_mask = Headlights.OUTSIDE_MASK
	_headlight.distance_fade_enabled = true
	_headlight.distance_fade_begin = 260.0
	_headlight.distance_fade_length = 80.0
	add_child(_headlight)
	set_night(false, false)


func _halo_mesh() -> Mesh:
	var lights: Array[Array] = []
	for side: float in [1.0, -1.0]:
		var x: float = spec.track * 0.78 * side
		lights.append([Vector3(x, spec.lamps.x, half_size.y - 0.10), Vector3(0, 0, 1), Color(1.0, 0.95, 0.84, 0.0) * 1.9, 0.60, 4.0])
		lights.append([Vector3(half_size.x * 0.88 * side, spec.lamps.y, -half_size.y + 0.04), Vector3(0, 0, -1), Color(0.75, 0.02, 0.012, 1.0), 0.34, 2.0])
	return LampGlow.halos(lights)


## dark: enough for headlights; night: enough for them to light up the road.
func set_night(dark: bool, night: bool) -> void:
	_dark = dark
	_headlight.visible = night
	_halo.set_instance_shader_parameter("lit", 1.0 if dark else 0.0)
	_show_braking(_braking)


func _show_braking(yes: bool) -> void:
	_braking = yes
	_body.set_instance_shader_parameter("stop", 1.0 if yes else 0.0)
	_halo.set_instance_shader_parameter("stop", (1.0 if _dark else RearLights.BY_DAY) if yes else 0.0)
	_halo.visible = _dark or yes or _alarm > 0.0


## The driver sees a crash coming: they will flash their headlights, then honk, for as long as it threatens.
func frighten() -> void:
	_alert = 0.55


func sound_alarm(delta: float) -> void:
	_alert = maxf(0.0, _alert - delta)
	if _alert == 0.0 and _alarm == 0.0:
		return
	_alarm = _alarm + delta if _alert > 0.0 else 0.0
	horn = _alarm > 0.28 * temper
	var flash := _alarm > 0.0 and fposmod(_alarm, 0.34) < 0.18
	if flash != _flash:
		_flash = flash
		_halo.set_instance_shader_parameter("flash", 9.0 if flash else 0.0)
		_body.set_instance_shader_parameter("lights", 4.0 if flash else 1.0)
		_headlight.light_energy = HEADLIGHT * (3.5 if flash else 1.0)
	_halo.visible = _dark or _braking or _alarm > 0.0


# ------------------------------------------------------------------ on the road

## Places the car on its lane: both axles follow the road, and the body dips a little under braking. offset: see
## World.offset.
func set_down(lanes: TrafficLanes, offset: Vector3, dip := 0.0) -> void:
	var front := _on_lane(lanes, s + _axle_z(true)) - offset
	var rear := _on_lane(lanes, s + _axle_z(false)) - offset
	var z := (front - rear).normalized()
	var x := Vector3.UP.cross(z).normalized()
	global_transform = Transform3D(Basis(x, z.cross(x), z), rear - z * _axle_z(false))
	_pitch = lerpf(_pitch, dip, 0.06)
	_body.transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3.ZERO)
	var ahead := lanes.position_at(lane, s + half_size.y + 1.5) - offset - front
	_steering = clampf(x.dot(ahead) / maxf(z.dot(ahead), 0.5), -0.5, 0.5)


## Where an axle rolls, this far along the lane.
func _on_lane(lanes: TrafficLanes, place: float) -> Vector3:
	return lanes.position_at(lane, place)


## Free road before the next place where it halts by itself (m); INF without any.
func headway() -> float:
	return INF


func animate(delta: float, acceleration: float) -> void:
	_turn_wheels(delta, v)
	var braking := acceleration < -0.9 or v < 0.3
	if braking != _braking:
		_show_braking(braking)


func _turn_wheels(delta: float, pace: float) -> void:
	var radius: float = spec.wheel
	_turned = fposmod(_turned + pace / radius * delta, TAU)
	for i in 4:
		var rolling := Basis(Vector3.RIGHT, _turned) * (Basis.IDENTITY if i % 2 == 0 else Basis(Vector3.UP, PI))
		_wheels[i].basis = (Basis(Vector3.UP, _steering) if i < 2 else Basis.IDENTITY) * rolling * Basis.from_scale(Vector3.ONE * radius)


## Its real speed, whether it follows its lane or was sent flying (m/s).
func current_velocity() -> Vector3:
	return linear_velocity if has_crashed() else global_basis.z * v


# ------------------------------------------------------------------ after a crash

func has_crashed() -> bool:
	return _crash_time > 0.0


func crashed_for() -> float:
	return _crash_time


## Hit: it leaves its lane and becomes a physics object, hazard lights on.
func crash() -> void:
	_crash_time = 0.001
	_alert = 0.0
	sound_alarm(0.0)
	freeze = false
	linear_velocity = global_basis.z * v
	angular_velocity = Vector3.ZERO
	_show_braking(true)
	_body.set_instance_shader_parameter("hazard", 1.0)


## Crashed car: it keeps its four wheels on the ground, on their springs; the driver brakes and the rubber holds the
## body, which slides if pushed. Once stopped, it sleeps until the next hit. grip: of the road, 1 when dry.
func settle(delta: float, grip: float) -> void:
	_crash_time += delta
	if sleeping:
		return
	var still := linear_velocity.length_squared() < 0.006 and angular_velocity.length_squared() < 0.004
	_stopped_for = _stopped_for + delta if still else 0.0
	if _stopped_for > 0.8:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		sleeping = true
		return
	var pace := linear_velocity.dot(global_basis.z)
	for i in 4:
		var travel := _hold_wheel(i, delta, grip)
		_wheels[i].position.y = lerpf(_wheels[i].position.y, float(spec.wheel) + clampf(travel, -SUSPENSION.x, SUSPENSION.y), 0.35)
	_body.basis = _body.basis.slerp(Basis.IDENTITY, 0.1)
	_turn_wheels(delta, pace)


## Spring and tyre of one wheel; returns the compression of the spring from its rest position (m).
func _hold_wheel(i: int, delta: float, grip: float) -> float:
	var front := _axle_z(true)
	var rear := _axle_z(false)
	var share := (-rear if i < 2 else front) / (front - rear) * 0.5  # of the weight, on this wheel
	var up := global_basis.y
	var anchor := global_transform * Vector3((1.0 if i % 2 == 0 else -1.0) * (float(spec.track) - 0.09), 0.5, front if i < 2 else rear)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(anchor, anchor - up * (0.5 + SUSPENSION.x), Car.GROUND_LAYER))
	if hit.is_empty() or hit.normal.dot(up) <= 0.35:
		return -SUSPENSION.x
	var travel := 0.5 - anchor.distance_to(hit.position)
	var normal: Vector3 = hit.normal
	var speed := linear_velocity + angular_velocity.cross(hit.position - global_transform * center_of_mass)
	var weight := mass * RunningGear.GRAVITY * share
	var push := weight + weight / SAG * travel - speed.dot(normal) * 0.8 * sqrt(weight / SAG * mass * share)
	if travel > 0.09:
		push += mass * 90.0 * (travel - 0.09)
	push = clampf(push, 0.0, weight * 5.0)
	var held := -(speed - normal * speed.dot(normal)) * mass * share * 0.5 / delta
	var along: Vector3 = (global_basis.z - normal * global_basis.z.dot(normal)).normalized()
	held += along * (clampf(held.dot(along), -0.55 * push, 0.55 * push) - held.dot(along))  # firm braking, without locking the wheels
	apply_force(normal * push + held.limit_length(push * CRASH_GRIP * grip), hit.position - global_position)
	return travel
