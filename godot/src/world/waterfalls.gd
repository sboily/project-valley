class_name Waterfalls
extends Node3D
## The waterfalls that one sees from the road: moving sheets of water, the spray where they land and their rumble.
##
## The workshop lays the sheets on the relief (geometry/waterfalls.py); a scenery older than 8 has none.

const FILE := "res://assets/waterfalls.json"
const SEEN := 6000.0  ## from this far (m)
const MIST_SEEN := 1800.0
const HEARD := 1100.0
const PUFFS := 40  ## in the mist of a sheet of full strength
const FROZEN := Vector2(0.12, 0.55)  ## share of snow around it from which a waterfall freezes, as in waterfall.gdshader

var _world: World
var _falls: Array[Dictionary] = []  ## altitude (of its middle), mists, voice


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not FileAccess.file_exists(FILE):
		return
	for waterfall: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(FILE)):
		_add(waterfall)


func _exit_tree() -> void:
	for waterfall in _falls:
		waterfall.voice.stop()


func count() -> int:
	return _falls.size()


func is_heard() -> bool:
	return _falls.any(func(waterfall: Dictionary) -> bool: return waterfall.voice.playing)


func _process(_delta: float) -> void:
	for waterfall in _falls:
		var voice: AudioStreamPlayer3D = waterfall.voice
		var frost := smoothstep(FROZEN.x, FROZEN.y, _world.season.snow_coat(waterfall.altitude))
		for mist: GPUParticles3D in waterfall.mists:
			mist.emitting = frost < 0.5
		voice.volume_linear = lerpf(1.0, 0.1, frost)
		# Godot keeps computing the sounds that nobody hears: this one only plays when a player comes near
		var near := _world.players.any(func(player: Player) -> bool:
			return player.car.global_position.distance_to(voice.global_position) < HEARD)
		if near and not voice.playing:
			voice.play(randf() * voice.stream.get_length() * 0.9)
		elif not near and voice.playing:
			voice.stop()


func _add(waterfall: Dictionary) -> void:
	var node := Node3D.new()
	node.name = String(waterfall.name).validate_node_name()
	var mists: Array[GPUParticles3D] = []
	var sheets: Array = waterfall.sheets
	var first: Array = sheets[0].points[-1]
	node.position = _point(first[first.size() / 2])
	add_child(node)
	for i in sheets.size():
		node.add_child(_sheet(sheets[i], node.position, i * 17.0))
		mists.append(_mist(sheets[i], node.position))
		node.add_child(mists[-1])
	var voice := AudioStreamPlayer3D.new()
	voice.stream = Voice.load_sound("waterfall")
	voice.bus = RoadSounds.BUS
	voice.unit_size = 90.0
	voice.max_distance = HEARD
	voice.attenuation_filter_cutoff_hz = 9000.0
	node.add_child(voice)
	_falls.append({altitude = _point(sheets[0].points[sheets[0].points.size() / 2][0]).y, mists = mists, voice = voice})


static func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _sheet(sheet: Dictionary, origin: Vector3, seed_value: float) -> MeshInstance3D:
	var rows: Array = sheet.points
	var columns: int = rows[0].size()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows.size():
		for c in columns:
			var share := c * 2.0 / (columns - 1) - 1.0
			surface.set_uv(Vector2(share * float(sheet.width[r]) / 2.0, sheet.fallen[r]))
			surface.set_uv2(Vector2(share, r / (rows.size() - 1.0)))
			surface.add_vertex(_point(rows[r][c]) - origin)
	for r in rows.size() - 1:
		for c in columns - 1:
			var k := r * columns + c
			for corner: int in [k, k + 1, k + columns, k + 1, k + columns + 1, k + columns]:
				surface.add_index(corner)
	surface.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/waterfall.gdshader")
	material.set_shader_parameter("strength", sheet.strength)
	material.set_shader_parameter("seed_value", seed_value)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN
	return node


## Water dust that rises from the foot of a sheet and drifts away.
func _mist(sheet: Dictionary, origin: Vector3) -> GPUParticles3D:
	var foot: Array = sheet.points[-1]
	var width: float = sheet.width[-1]
	var out := _point(foot[-1]) - _point(foot[0])
	out = Vector3(-out.z, 0, out.x).normalized()
	var node := GPUParticles3D.new()
	node.amount = maxi(6, roundi(PUFFS * float(sheet.strength)))
	node.lifetime = 7.0
	node.preprocess = 7.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 90, 120))
	node.visibility_range_end = MIST_SEEN
	node.position = _point(foot[foot.size() / 2]) - origin + Vector3.UP * 2.0
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	motion.emission_sphere_radius = width * 0.6
	motion.direction = out + Vector3.UP * 0.9
	motion.spread = 40.0
	motion.initial_velocity_min = 1.0
	motion.initial_velocity_max = 4.0
	motion.gravity = Vector3(0, -0.12, 0)
	motion.damping_min = 0.3
	motion.damping_max = 0.6
	motion.scale_min = 0.6
	motion.scale_max = 1.5
	node.process_material = motion
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 14.0
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/powder_snow.gdshader")
	material.set_shader_parameter("density", 0.07)
	puff.material = material
	node.draw_pass_1 = puff
	return node
