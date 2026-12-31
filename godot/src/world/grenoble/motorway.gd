class_name Motorway
## The two carriageways of the A480 are separate meshes. For the first kilometre their shoulders
## overlap. Keep the outside markings, replace the two conflicting inner lines by one at the median.

const BEGIN := 5004
const END := 7770
const REPAINT_TO := 6168
const BORDER := 5.05  ## metres to the left of the axis at full width
const GAP := 5.81
var _line: SurfaceTool


func section(blocks: StreetBlocks, m: int, length: float) -> void:
	var start := minf(1, (m - BEGIN + 3.0) / 18.0)
	var end := minf(1, (END - m - 3.0) / 18.0)
	var high := 0.81 * minf(start, end)
	var tint := Color("a39f95").darkened(0.06 * absf(sin(m * 0.17)))
	blocks.box(0, high * 0.18 - 0.14, -GAP, length + 0.08, high * 0.36 + 0.28, 0.61, tint.darkened(0.23), "stone")
	blocks.box(0, high * 0.53, -GAP, length + 0.08, high * 0.59, 0.42, tint, "stone")
	blocks.box(0, high * 0.90, -GAP, length + 0.08, high * 0.20, 0.32, tint.lightened(0.14), "stone")
	blocks.solid(Vector3(0, high / 2, -GAP), Vector3(length + 0.08, high, 0.49))
	if high > 0.7 and m % 36 == 0:
		blocks.box(0, 0.76, -GAP + 0.19, 0.23, 0.26, 0.08, StreetBlocks.IRON)
		blocks.box(-0.02, 0.77, -GAP + 0.24, 0.15, 0.10, 0.04, Color("f5cb6b"))


func paint(axis: PackedVector3Array, i: int, corner: Vector3, z: float) -> void:
	if not _line:
		_line = SurfaceTool.new()
		_line.begin(Mesh.PRIMITIVE_TRIANGLES)
		_line.set_material(Materials.named("paint"))
		_line.set_normal(Vector3.UP)
		_line.set_color(Color(0.16, 0.0, 0.0))
	for k in [0, 1, 3, 0, 3, 2]:
		var j: int = i + k % 2
		var right := (axis[j + 1] - axis[j - 1]).cross(Vector3.UP).normalized()
		var offset := 0.13 if k > 1 else -0.13
		_line.set_uv(Vector2(offset, 0.0))
		_line.add_vertex(axis[j] - corner + right * (z + offset))


func finish(tile: Node3D, corner: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> void:
	if not nearby.is_empty() and nearby[0] * step <= REPAINT_TO and (nearby[-1] + 5) * step >= BEGIN:
		for part: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
			_remove_overlap(part, corner, axis, step, nearby)
	if _line:
		var marking := MeshInstance3D.new()
		marking.name = "EdgeLines"
		marking.mesh = _line.commit()
		marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marking.visibility_range_end = 1100.0
		tile.add_child(marking)


## Work on the instance only. Other meshes in the scenery pack, including side streets, stay intact.
func _remove_overlap(part: MeshInstance3D, corner: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_name(0) != "paint":
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if colors[a].b < 0.01:
			var p := corner + (vertices[a] + vertices[b] + vertices[c]) / 3.0
			if _overlaps(p, axis, step, nearby):
				continue
		kept.append(a)
		kept.append(b)
		kept.append(c)
	if kept.size() == indices.size():
		return
	arrays[Mesh.ARRAY_INDEX] = kept
	RoadCrossings.replace_surface(part, arrays)


func _overlaps(p: Vector3, axis: PackedVector3Array, step: float, nearby: PackedInt32Array) -> bool:
	for i in nearby:
		if p.distance_squared_to(axis[i]) > 1200.0:
			continue
		var direction := axis[i + 5] - axis[i]
		var f := (p - axis[i]).dot(direction) / direction.length_squared()
		if f < 0.0 or f > 1.0:
			continue
		var m := (i + 5.0 * f) * step
		var z := (p - axis[i]).dot(direction.cross(Vector3.UP).normalized())
		if m >= BEGIN - 4.0 and m <= REPAINT_TO and z < -2.48 and z > -5.73:
			return true
	return false
