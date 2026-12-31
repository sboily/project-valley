@tool
class_name LighterMesh
## Lighter and lighter versions of the houses of a village, among which Godot chooses by distance. Used when a tile is imported.
##
## Godot's own simplification hardly helps there: a village is made of tens of thousands of separate pieces, and it never
## leaves one out. Here each version leaves out the pieces that would be thinner than a quarter of a dot on the screen (the
## bars of the balconies, the frames of the windows), then merges the corners that would be less than a dot apart. A version only is
## another list of triangles between the same corners: the graphics card keeps a single copy of these.

## Width of what a dot of the screen covers when each version takes over (m): from about 600 m away on a large screen for
## the first one, 6 km for the last one.
const STEPS: Array[float] = [0.3, 0.75, 1.5, 3.0]
const THIN := 0.25  ## share of a dot under which a piece is left out
const MERGED := 0.7  ## the same for the corners merged into one
const WORTH_IT := 300  ## a surface with fewer triangles than this stays as it is


static func of(mesh: ArrayMesh) -> ArrayMesh:
	var lighter := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var flags := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		var versions := {}
		if arrays[Mesh.ARRAY_INDEX].size() / 3 > WORTH_IT:
			versions = _versions(arrays)
		lighter.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], versions, flags)
		lighter.surface_set_name(s, mesh.surface_get_name(s))
		lighter.surface_set_material(s, mesh.surface_get_material(s))
	return lighter


## The same mesh in several ones, each with the pieces that begin in one square of this side (m): what is behind the camera is
## then not drawn, and what is at the other end of the village gets a lighter version.
static func split(mesh: ArrayMesh, side: float) -> Array[ArrayMesh]:
	var parts := {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var piece := _pieces(corners, triangles)
		var squares := {}
		for t in piece.size():
			var p := corners[piece[t]]
			var square := Vector2i(floori(p.x / side), floori(p.z / side))
			if not squares.has(square):
				squares[square] = []
			squares[square].append(t)
		for square: Vector2i in squares:
			var part: ArrayMesh = parts.get_or_add(square, ArrayMesh.new())
			var flags := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _only(arrays, squares[square]), [], {}, flags)
			part.surface_set_name(part.get_surface_count() - 1, mesh.surface_get_name(s))
	var found: Array[ArrayMesh] = []
	found.assign(parts.values())
	return found


## These triangles, with the corners that they use.
static func _only(arrays: Array, chosen: Array) -> Array:
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var places := {}
	var used := PackedInt32Array()
	var renumbered := PackedInt32Array()
	for t: int in chosen:
		for k in range(t * 3, t * 3 + 3):
			var i := triangles[k]
			if not places.has(i):
				places[i] = used.size()
				used.append(i)
			renumbered.append(places[i])
	var kept := []
	kept.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_INDEX:
		if arrays[a] == null:
			continue
		var each: int = arrays[a].size() / arrays[Mesh.ARRAY_VERTEX].size()  # numbers per corner
		kept[a] = arrays[a].slice(0, 0)
		for i in used:
			for k in each:
				kept[a].append(arrays[a][i * each + k])
	kept[Mesh.ARRAY_INDEX] = renumbered
	return kept


## Width of a dot (m) -> triangles.
static func _versions(arrays: Array) -> Dictionary:
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var whole: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var widths := _widths(corners, whole)
	var found := {}
	var last := whole.size()
	for dot in STEPS:
		var kept := PackedInt32Array()
		for t in widths.size():
			if widths[t] >= dot * THIN:
				kept.append_array(whole.slice(t * 3, t * 3 + 3))
		var version := _merge(corners, normals, kept, dot * MERGED)
		if version.is_empty():  # a surface needs at least one triangle: an empty one
			version = PackedInt32Array([whole[0], whole[0], whole[0]])
		if version.size() < last * 0.9:
			found[dot] = version
			last = version.size()
	return found


## Mean width of the piece of each triangle, seen from any side (m). A piece is what holds together by its corners.
static func _widths(corners: PackedVector3Array, triangles: PackedInt32Array) -> PackedFloat32Array:
	var piece := _pieces(corners, triangles)
	var area := PackedFloat32Array()
	area.resize(corners.size())
	var low := PackedVector3Array()
	low.resize(corners.size())
	low.fill(Vector3.INF)
	var high := PackedVector3Array()
	high.resize(corners.size())
	high.fill(-Vector3.INF)
	for t in piece.size():
		var a := corners[triangles[t * 3]]
		var b := corners[triangles[t * 3 + 1]]
		var c := corners[triangles[t * 3 + 2]]
		var p := piece[t]
		area[p] += (b - a).cross(c - a).length() * 0.5
		low[p] = low[p].min(a).min(b).min(c)
		high[p] = high[p].max(a).max(b).max(c)
	var widths := PackedFloat32Array()
	widths.resize(piece.size())
	for t in piece.size():
		var p := piece[t]
		widths[t] = area[p] / maxf(low[p].distance_to(high[p]), 0.001) / 3.0
	return widths


## The piece of each triangle, known by one of its corners. Corners less than 2 mm apart are the same one.
static func _pieces(corners: PackedVector3Array, triangles: PackedInt32Array) -> PackedInt32Array:
	var first := {}
	var chief := PackedInt32Array()
	chief.resize(corners.size())
	for i in corners.size():
		chief[i] = first.get_or_add(Vector3i((corners[i] * 500.0).round()), i)
	for t in range(0, triangles.size(), 3):
		var a := _chief(chief, triangles[t])
		for k in range(t + 1, t + 3):
			var b := _chief(chief, triangles[k])
			chief[b] = a
	var piece := PackedInt32Array()
	piece.resize(triangles.size() / 3)
	for t in piece.size():
		piece[t] = _chief(chief, triangles[t * 3])
	return piece


static func _chief(chief: PackedInt32Array, i: int) -> int:
	while chief[i] != i:
		chief[i] = chief[chief[i]]
		i = chief[i]
	return i


## All the corners of a cube of this side that face the same way become the first of them; triangles left without a surface go.
static func _merge(corners: PackedVector3Array, normals: PackedVector3Array, triangles: PackedInt32Array, side: float) -> PackedInt32Array:
	var chosen := {}
	var instead := {}
	for i in triangles:
		if not instead.has(i):
			var cell := Vector3i((corners[i] / side).floor())
			var n := normals[i]
			var axis := n.abs().max_axis_index()
			instead[i] = chosen.get_or_add(Vector4i(cell.x, cell.y, cell.z, axis * 2 + int(n[axis] > 0.0)), i)
	var merged := PackedInt32Array()
	var there := {}
	for t in range(0, triangles.size(), 3):
		var a: int = instead[triangles[t]]
		var b: int = instead[triangles[t + 1]]
		var c: int = instead[triangles[t + 2]]
		if (corners[b] - corners[a]).cross(corners[c] - corners[a]).length_squared() < 0.000001:
			continue
		var first := mini(a, mini(b, c))
		var same := Vector3i(a, b, c) if first == a else (Vector3i(b, c, a) if first == b else Vector3i(c, a, b))
		if not there.has(same):
			there[same] = true
			merged.append_array(PackedInt32Array([a, b, c]))
	return merged
