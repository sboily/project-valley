class_name Storm
extends Node3D
## Lightning, and the thunder that follows it after the time that sound needs to come: about three seconds per kilometre.
## The whole sky lights up, hence the scenery; the bolt shows if the rain and the clouds let it be seen.

signal thunder(distance: float)  ## it is heard now; how far the lightning was (m)

const BETWEEN := Vector2(3.5, 15.0)  ## time between two flashes, at least and at most (s)
const AWAY := Vector2(450.0, 7500.0)  ## how far they strike (m)
const SOUND := 340.0  ## (m/s)
const CLOUD := 250.0  ## the bolt comes from so high in the grey layer (m)
const DEEP := 500.0  ## and goes so much lower than the players, for the valleys below: the ground hides the rest (m)
const FADING := 0.085  ## of a stroke (s)
const LASTING := 0.9  ## of the whole flash (s)
const AGAIN := Vector2(0.13, 0.24)  ## time before the lightning goes through the same channel again (s)
const STROKES := 3  ## at most, to spare the eyes: never more than three in a second
const KINKS := 6  ## times that each piece of the bolt is folded in two
const BRANCHES := 6
const HIGH_IN_VIEW := 0.62  ## most flashes strike ahead of the players: share of them

var light := 0.0  ## of the flash at this moment (0 to 1)

var _world: World
var _random := RandomNumberGenerator.new()
var _bolt := MeshInstance3D.new()
var _wait := 4.0
var _age := INF  ## of the flash (s)
var _strength := 0.0
var _strokes: Array[Vector2] = []  ## time and strength of each
var _coming: Array[Vector2] = []  ## thunder on its way: time left (s), distance (m)


func install(world: World) -> void:
	_world = world
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/lightning.gdshader")
	_bolt.material_override = material
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_bolt.hide()
	add_child(_bolt)
	world.recentred.connect(func(movement: Vector3) -> void: _bolt.position -= movement)


func _process(delta: float) -> void:
	_shine(delta)  # even in a pause: the light of a flash must not stay
	if get_tree().paused:
		return
	var storm := _world.weather.now.storm
	if storm > 0.2:
		_wait -= delta * storm
		if _wait <= 0.0:
			_wait = _random.randf_range(BETWEEN.x, BETWEEN.y)
			_strike_somewhere()
	for k in range(_coming.size() - 1, -1, -1):
		_coming[k].x -= delta
		if _coming[k].x <= 0.0:
			thunder.emit(_coming[k].y)
			_coming.remove_at(k)


func _strike_somewhere() -> void:
	var share := _random.randf()
	var ahead := _world.players[0].car.global_basis.z
	var heading := atan2(ahead.x, ahead.z) + (_random.randf_range(-0.6, 0.6) if _random.randf() < HIGH_IN_VIEW else _random.randf_range(-PI, PI))
	strike(heading, lerpf(AWAY.x, AWAY.y, share * share * 0.6 + share * 0.4))


## Lightning in this direction (rad, 0 to the south, PI / 2 to the east), so far away (m).
func strike(heading: float, distance: float) -> void:
	var here := _world.players[0].camera.global_position
	_age = 0.0
	_strength = lerpf(1.0, 0.35, distance / AWAY.y)
	_strokes = [Vector2(0.0, 1.0)]
	for k in _random.randi_range(0, STROKES - 1):
		_strokes.append(Vector2(_strokes[-1].x + _random.randf_range(AGAIN.x, AGAIN.y), _random.randf_range(0.35, 0.8)))
	_coming.append(Vector2(distance / SOUND, distance))
	var top := maxf(_world.weather.now.ceiling, here.y + 300.0) + CLOUD
	_bolt.position = Vector3(here.x + sin(heading) * distance, here.y - DEEP, here.z + cos(heading) * distance)
	_bolt.mesh = _draw_bolt(top - _bolt.position.y)
	_bolt.show()


## The light of the flash, stroke after stroke.
func _shine(delta: float) -> void:
	if _age > LASTING:
		return
	_age += delta
	light = 0.0
	for stroke in _strokes:
		if _age >= stroke.x:
			light = maxf(light, stroke.y * exp(-(_age - stroke.x) / FADING))
	if _age > LASTING:
		light = 0.0
		_bolt.hide()
	(_bolt.material_override as ShaderMaterial).set_shader_parameter("light", light)
	_world.day_cycle.flash(_bolt.global_position, light * _strength)


# ------------------------------------------------------------- the drawing

## Ribbons that turn towards the eye: each vertex knows the direction of its piece (NORMAL) and its side (UV.x).
func _draw_bolt(height: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := Vector3(_random.randf_range(-0.2, 0.2) * height, 0.0, _random.randf_range(-0.2, 0.2) * height)
	var trunk := _crooked(Vector3(0.0, height, 0.0), foot, KINKS)
	_ribbon(tool, trunk, 1.0, 1.0)
	for k in BRANCHES:
		var start := trunk[_random.randi_range(4, trunk.size() * 3 / 4)]
		var reach := height * _random.randf_range(0.10, 0.30)
		var away := Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-1.1, -0.35), _random.randf_range(-1.0, 1.0)).normalized()
		_ribbon(tool, _crooked(start, start + away * reach, KINKS - 2), 0.45, 0.05)
	return tool.commit()


## Folds a line in two, then each half, and so on: the shorter the piece, the smaller the fold.
func _crooked(from: Vector3, to: Vector3, times: int) -> PackedVector3Array:
	var line := PackedVector3Array([from, to])
	for k in times:
		var folded := PackedVector3Array()
		for i in line.size() - 1:
			var wide := line[i].distance_to(line[i + 1]) * 0.17
			folded.append(line[i])
			folded.append((line[i] + line[i + 1]) * 0.5 + Vector3(_random.randfn(), _random.randfn() * 0.5, _random.randfn()) * wide)
		folded.append(line[-1])
		line = folded
	return line


static func _ribbon(tool: SurfaceTool, line: PackedVector3Array, from_bright: float, to_bright: float) -> void:
	for i in line.size() - 1:
		tool.set_normal((line[i + 1] - line[i]).normalized())
		for corner: Vector2i in [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(0, 1)]:
			tool.set_uv(Vector2(corner.y, lerpf(from_bright, to_bright, float(i + corner.x) / (line.size() - 1))))
			tool.add_vertex(line[i + corner.x])
