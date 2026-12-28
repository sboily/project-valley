class_name Spray
extends Node3D
## The water that the wheels throw up behind the cars on a wet road: the players', their opponents', the traffic. Only the
## nearest ones have some.

const NUMBER := 10
const REACH := 130.0  ## (m)
const BETWEEN_CHOICES := 0.25  ## (s)
const PACE := Vector2(7.0, 30.0)  ## from the first droplets to the thickest cloud (m/s)

var _world: World
var _clouds: Array[GPUParticles3D] = []
var _cars: Array[RigidBody3D] = []  ## the car each cloud follows, or null
var _wait := 0.0


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in NUMBER:
		_clouds.append(_cloud())
		_cars.append(null)
	world.recentred.connect(func(_movement: Vector3) -> void:
		for cloud in _clouds:
			cloud.restart())


func _cloud() -> GPUParticles3D:
	var cloud := GPUParticles3D.new()
	cloud.amount = 90
	cloud.lifetime = 0.85
	cloud.local_coords = false
	cloud.emitting = false
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cloud.visibility_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 12, 80))
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.85, 0.05, 0.3)
	p.direction = Vector3(0, 0.8, 1.0)  # drawn along by the car
	p.spread = 30.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -3.2, 0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.scale_min = 0.35
	p.scale_max = 1.15
	cloud.process_material = p
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	quad.material = ShaderMaterial.new()
	quad.material.shader = preload("res://shaders/powder_snow.gdshader")
	quad.material.set_shader_parameter("tint", Vector3(0.58, 0.61, 0.65))
	quad.material.set_shader_parameter("density", 0.10)
	cloud.draw_pass_1 = quad
	add_child(cloud)
	return cloud


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = BETWEEN_CHOICES
		_choose()
	for i in NUMBER:
		var car := _cars[i]
		var strength := 0.0
		if is_instance_valid(car):
			_clouds[i].global_transform = _behind(car)
			strength = _world.weather.road_water(car.global_position) * smoothstep(PACE.x, PACE.y, _velocity(car).length())
		_clouds[i].emitting = strength > 0.03
		_clouds[i].amount_ratio = maxf(strength, 0.03)


## The nearest cars; one that keeps its place in the list keeps its cloud.
func _choose() -> void:
	var near: Array[RigidBody3D] = []
	if _world.weather.wetness() > 0.0:
		near.append_array(_world.cars())
		near.append_array(_world.traffic.traffic_cars)
		near = near.filter(func(car: RigidBody3D) -> bool: return _distance(car) < REACH)
		near.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return _distance(a) < _distance(b))
		near.resize(mini(near.size(), NUMBER))
	for i in NUMBER:
		if is_instance_valid(_cars[i]) and near.has(_cars[i]):
			near.erase(_cars[i])
		else:
			_cars[i] = null
	for car in near:
		_cars[_cars.find(null)] = car


func _distance(car: RigidBody3D) -> float:
	var nearest := INF
	for player in _world.players:
		nearest = minf(nearest, player.camera.global_position.distance_to(car.global_position))
	return nearest


static func _velocity(car: RigidBody3D) -> Vector3:
	return car.current_velocity() if car is TrafficCar else car.linear_velocity


static func _behind(car: RigidBody3D) -> Transform3D:
	var back: float = car.half_size.y - (0.0 if car is TrafficCar else car.middle)
	var place := car.global_position - car.global_basis.z * (back - 0.3) + Vector3.UP * 0.15
	return Transform3D(car.global_basis.orthonormalized(), place)
