class_name Rainfall
extends Node3D
## What falls from the sky: drops, or flakes where it is cold enough, and the splashes of the drops on the ground. They are
## placed by their shaders around whichever camera draws them (shaders/rain.gdshader, splash.gdshader): the same ones
## serve two players and the mirrors, and none is wasted behind the horizon.

const DROPS := 24000  ## in a downpour
const SPLASHES := 1500
const FALL := 8.5  ## speed of the drops (m/s)
const WRAP := 7200.0  ## the distance fallen starts again from zero, to stay precise (m)

var floors: Array[RainFloor] = []  ## around each player

var _world: World
var _drops: MultiMeshInstance3D
var _splashes: MultiMeshInstance3D
var _fallen := 0.0
var _drift := Vector2.ZERO


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS
	for seat in 2:
		floors.append(RainFloor.new(world, seat))
	_drops = _swarm(DROPS, preload("res://shaders/rain.gdshader"))
	_splashes = _swarm(SPLASHES, preload("res://shaders/splash.gdshader"))
	world.recentred.connect(func(movement: Vector3) -> void:
		for rain_floor in floors:
			rain_floor.shift(movement))


## So many small squares, which their shader will put in their places.
func _swarm(number: int, shader: Shader) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.material = ShaderMaterial.new()
	quad.material.shader = shader
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = MultiMesh.new()
	swarm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	swarm.multimesh.mesh = quad
	swarm.multimesh.instance_count = number
	for i in number:
		swarm.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	swarm.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swarm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	swarm.visible = false
	add_child(swarm)
	return swarm


func _physics_process(delta: float) -> void:
	if not visible:
		return
	var space := get_world_3d().direct_space_state
	for j in _world.players:
		floors[j.seat].follow(j.camera.global_position, space, delta)


func _process(delta: float) -> void:
	var weather := _world.weather.now
	visible = weather.rain > 0.005
	if not visible:
		return
	_fallen = fmod(_fallen + FALL * delta, WRAP)
	_drift += weather.wind * delta
	_drops.visible = true
	_drops.multimesh.visible_instance_count = ceili(DROPS * lerpf(0.12, 1.0, weather.rain) * minf(weather.rain * 20.0, 1.0))
	_splashes.visible = true
	_splashes.multimesh.visible_instance_count = ceili(SPLASHES * weather.rain)
	var eyes := PackedVector3Array()
	var speeds := PackedVector3Array()
	for seat in 2:
		var player := _world.players[mini(seat, _world.players.size() - 1)]
		eyes.append(player.camera.global_position)
		speeds.append(Vector3.ZERO if player.camera.drone.flying or get_tree().paused else player.car.linear_velocity)
	RenderingServer.global_shader_parameter_set("rain_floor_centres", Vector4(eyes[0].x, eyes[0].z, eyes[1].x, eyes[1].z))
	var drops: ShaderMaterial = _drops.multimesh.mesh.surface_get_material(0)
	drops.set_shader_parameter("eyes", eyes)
	drops.set_shader_parameter("speeds", speeds)
	drops.set_shader_parameter("fallen", _fallen)
	drops.set_shader_parameter("velocity", Vector3(weather.wind.x, -FALL, weather.wind.y))
	drops.set_shader_parameter("drift", Vector3(_drift.x, 0.0, _drift.y))


## Something overhead keeps the rain off the player's camera.
func is_covering(player: Player) -> bool:
	return visible and floors[player.seat].height_at(player.camera.global_position) > player.camera.global_position.y + 0.3
