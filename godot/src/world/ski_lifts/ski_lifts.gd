class_name SkiLifts
extends Node3D
## The ski lifts of the valley of Serre Chevalier. They run during the day, all of them in winter, a few in summer; at
## night, in autumn and in storms they stand still.
##
## The workshop lays the lines (tools/workshop/ski_lifts/); a scenery older than 10 has none.

const FILE := "res://assets/ski_lifts.json"
const PACE := 4.0  ## between two points of a cable (m)
const WIDTH := 512  ## of the picture that holds the points of all the cables
const WINTER_HOURS := Vector2(9.0, 16.75)
const SUMMER_HOURS := Vector2(9.5, 17.5)
const STORMY := 0.3  ## from then on nobody is left hanging from a cable
const AUTUMN := 1  ## in the settings

var _world: World
var _riders: ShaderMaterial  ## the skiers on the chairs


func install(world: World) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(FileAccess.file_exists(FILE))
	if not is_processing():
		return
	var lifts: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var ways: PackedFloat32Array = []
	var materials: Dictionary[StringName, ShaderMaterial] = {
		&"station": _material(preload("res://shaders/lift.gdshader")),
		&"shaft": _material(preload("res://shaders/lift.gdshader")),
		&"head": _material(preload("res://shaders/lift.gdshader")),
		&"carried": _material(preload("res://shaders/lift_carrier.gdshader")),
		&"riders": _material(preload("res://shaders/lift_rider.gdshader")),
		&"cable": _material(preload("res://shaders/lift_cable.gdshader")),
	}
	materials.shaft.set_shader_parameter("thin", Vector3(1, 0, 1))
	materials.head.set_shader_parameter("thin", Vector3(0, 0.5, 0.5))
	for lift: Dictionary in lifts:
		var node := SkiLift.new()
		var first := ways.size() / 4
		var loop: Array = lift.loop
		for k in range(0, loop.size(), 3):
			node.points.append(Vector3(loop[k], loop[k + 1], loop[k + 2]))
			ways.append_array([loop[k], loop[k + 1], loop[k + 2], 0.0])
		node.build(lift, first, PACE, materials, get_child_count())
		add_child(node)
	ways.resize(ceili(ways.size() / 4.0 / WIDTH) * WIDTH * 4)
	var picture := Image.create_from_data(WIDTH, ways.size() / 4 / WIDTH, false, Image.FORMAT_RGBAF, ways.to_byte_array())
	var ways_picture := ImageTexture.create_from_image(picture)
	for moving: ShaderMaterial in [materials.carried, materials.riders]:
		moving.set_shader_parameter("ways", ways_picture)
		moving.set_shader_parameter("pace", PACE)
	_riders = materials.riders
	for lift: SkiLift in get_children():
		lift.operate(SkiLift.STARTING, _is_open(lift), _is_put_away(lift))


func count() -> int:
	return get_child_count()


func _process(delta: float) -> void:
	for lift: SkiLift in get_children():
		lift.operate(delta, _is_open(lift), _is_put_away(lift))
	_riders.set_shader_parameter("crowd", _world.ski_runs.crowd)


func _is_open(lift: SkiLift) -> bool:
	var winter := _world.season.winter
	var hours := WINTER_HOURS if winter else SUMMER_HOURS
	var hour := _world.day_cycle.hour
	return (winter or lift.summer and int(Settings.value("season")) != AUTUMN) \
			and hour > hours.x and hour < hours.y and _world.weather.now.storm < STORMY


## Out of season, only the chairs that nobody can take off stay on the cable.
func _is_put_away(lift: SkiLift) -> bool:
	return lift.detaches() and not _world.season.winter


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
