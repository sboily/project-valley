class_name Figures
extends RefCounted
## The figures of the passers-by, and how they move. Files written by the workshop: see tools/workshop/people/build.py.

## In the order of tools/workshop/people/cast.py.
enum {WALK, STROLL, RUN, IDLE, LOOK, TALK, LISTEN, CALL, TEXT, WALK_IN_RAIN, IDLE_IN_RAIN}
const FOLDER := "res://assets/people/"


class Motion:
	var first: float  ## row of its first picture
	var last: float  ## of its last one, which is the same
	var rate: float  ## pictures per second
	var pace: float  ## how fast the feet go (m/s); 0 on the spot
	var grips: PackedVector3Array  ## where the hand holds the umbrella or the jerrycan, picture by picture
	var tips: PackedFloat32Array  ## how far the jerrycan is tipped forward (rad)


class Figure:
	var warm: bool  ## dressed for the winter
	var meshes: Array[ArrayMesh] = []  ## from the most detailed to the simplest
	var motions: Array[Motion] = []


var all: Array[Figure] = []


## Nothing in a scenery older than the passers-by.
func read(folder := FOLDER, file := "people") -> void:
	if not FileAccess.file_exists(folder + file + ".json"):
		return
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + file + ".json"))
	var bytes := FileAccess.get_file_as_bytes(folder + file + ".bin")
	var at := 0
	for described: Dictionary in content.figures:
		var figure := Figure.new()
		figure.warm = described.warm
		for level: Array in described.levels:
			figure.meshes.append(_mesh(bytes, at, int(level[0]), int(level[1]), described.height))
			at += int(level[0]) * 40 + int(level[1]) * 12
		for motion: Dictionary in described.motions:
			figure.motions.append(_motion(motion))
		all.append(figure)
	for n in all.size():
		var rows := int(all[n].motions.back().last) + 1
		var size := rows * int(content.bones) * 24
		var picture := Image.create_from_data(int(content.bones) * 3, rows, false, Image.FORMAT_RGBAH, bytes.slice(at, at + size))
		at += size
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/person.gdshader")
		look.set_shader_parameter("sheet", load(folder + content.figures[n].key + ".png"))
		look.set_shader_parameter("motions", ImageTexture.create_from_image(picture))
		for mesh in all[n].meshes:
			mesh.surface_set_material(0, look)


static func _mesh(bytes: PackedByteArray, at: int, count: int, triangles: int, height: float) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = bytes.slice(at, at + count * 12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = bytes.slice(at + count * 12, at + count * 24).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = bytes.slice(at + count * 24, at + count * 32).to_vector2_array()
	arrays[Mesh.ARRAY_CUSTOM0] = bytes.slice(at + count * 32, at + count * 36)
	arrays[Mesh.ARRAY_CUSTOM1] = bytes.slice(at + count * 36, at + count * 40)
	arrays[Mesh.ARRAY_INDEX] = bytes.slice(at + count * 40, at + count * 40 + triangles * 12).to_int32_array()
	var format := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	mesh.custom_aabb = AABB(Vector3(-0.8, -0.2, -0.9), Vector3(1.6, height + 0.4, 1.8))  # whatever the motion
	return mesh


static func _motion(described: Dictionary) -> Motion:
	var motion := Motion.new()
	motion.first = described.first
	motion.last = described.first + described.pictures - 1
	motion.rate = (described.pictures - 1) / described.seconds
	motion.pace = described.pace
	for place: Array in described.get("grips", []):
		motion.grips.append(Vector3(place[0], place[1], place[2]))
	motion.tips = PackedFloat32Array(described.get("tips", []))
	return motion
