class_name SnowBanks
extends RefCounted
## Banks left by the snowplough and snow poles, in winter only. A .snow file (workshop/road/snowbanks.py) holds the numbers
## of vertices, indices and poles, then 6 floats per vertex, the indices, and 4 floats per pole.

const NODE_NAME := "snowdrifts"
const BANK_RANGE := 1500.0
const POLE_RANGE := 900.0


## Adds the snow of a tile to its layer of details, instead of what may already be there.
static func pile_up(layer: Node3D, tile_name: String) -> void:
	clear(layer)
	var file := "res://assets/snow/%s.snow" % tile_name
	if not FileAccess.file_exists(file):
		return
	var raw := FileAccess.get_file_as_bytes(file)
	var indices_at := 12 + raw.decode_u32(0) * 24
	var poles_at := indices_at + raw.decode_u32(4) * 4
	var banks := MeshInstance3D.new()
	banks.name = NODE_NAME
	layer.add_child(banks)
	if indices_at > 12:
		banks.mesh = _mesh(raw.slice(12, indices_at).to_float32_array(), raw.slice(indices_at, poles_at).to_int32_array())
		banks.extra_cull_margin = 2.0
		banks.visibility_range_end = BANK_RANGE
	if raw.decode_u32(8) > 0:
		banks.add_child(_poles(raw.slice(poles_at).to_float32_array()))


static func clear(layer: Node3D) -> void:
	var old := layer.get_node_or_null(NODE_NAME)
	if old:
		old.free()


static func _mesh(t: PackedFloat32Array, indices: PackedInt32Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var places := PackedVector2Array()
	var openings := PackedColorArray()
	for i in range(0, t.size(), 6):
		vertices.append(Vector3(t[i], t[i + 1], t[i + 2]))
		places.append(Vector2(t[i + 3], t[i + 4]))
		openings.append(Color(t[i + 5], 0, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_COLOR] = openings
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Materials.named("snowdrift"))
	return mesh


## None of them is quite straight.
static func _poles(t: PackedFloat32Array) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = Props.pole()
	multi.instance_count = t.size() / 4
	for k in multi.instance_count:
		var place := Vector3(t[k * 4], t[k * 4 + 1], t[k * 4 + 2])
		var leaning := Basis(Vector3.UP, t[k * 4 + 3]) * Basis(Vector3.RIGHT, sin(place.x) * 0.05)
		multi.set_instance_transform(k, Transform3D(leaning, place))
	var poles := MultiMeshInstance3D.new()
	poles.multimesh = multi
	poles.visibility_range_end = POLE_RANGE
	return poles
