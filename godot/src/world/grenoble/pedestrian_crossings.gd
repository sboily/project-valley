class_name PedestrianCrossings
## The route, the other direction of travel and service lanes are separate meshes. A crossing
## belongs to the whole street. Keep its axis through all the carriageways, even across tiles.
##
## Distance from Place Victor Hugo, then pairs of kerbs in metres to the right of the route.
## A new pair starts on the far side of a refuge, planted median or tram reservation.
const KERBS := {
	117: [-6.7, -3.2, -2.35, 2.35],
	165: [-5.3, 2.35], 237: [-7.0, 2.35], 288: [-7.0, 2.35],
	309: [-7.1, 2.35], 369: [-7.2, 2.35], 426: [-6.9, 2.35],
	516: [-25.2, -20.9, -17.8, -12.9, -2.6, 2.6],
	645: [-24.7, -20.7, -17.6, -13.1, -2.45, 7.7],
	741: [-17.7, -13.2, -2.45, 2.45], 765: [-17.8, -13.3, -2.45, 2.45],
	837: [-25.1, -20.7, -18.8, -13.9, -2.45, 2.7, 4.0, 8.4],
	987: [-24.7, -20.9, -18.8, -13.9, -2.45, 6.2],
	1071: [-26.7, -22.9, -19.9, -15.1, -2.45, 5.3],
	1116: [-24.2, -20.3, -18.9, -14.1, -2.45, 6.7],
	1230: [-22.7, -19.2, -16.4, -11.9, -2.45, 2.7, 4.2, 8.6],
	1344: [-27.1, -22.6, -2.45, 2.45], 1416: [-24.1, -20.1, -2.45, 2.45],
	1479: [-19.3, -15.3, -2.45, 2.45, 5.0, 9.1],
	1557: [-15.1, -11.1, -2.45, 2.45, 6.8, 10.8],
	1674: [-25.5, -21.7, -16.4, -12.1, -2.45, 2.7, 6.4, 10.7],
	1695: [-26.0, -22.1, -18.3, -10.5, -2.45, 2.7, 6.7, 10.5],
	1812: [-24.5, -20.5, -15.3, -11.3, -2.45, 2.45, 6.1, 10.1],
	1905: [-24.2, -20.2, -15.3, -11.3, -2.45, 2.45, 6.7, 10.7],
	2031: [-25.7, -21.9, -19.85, -13.8, -2.45, 2.7, 7.1, 11.0],
	2076: [-25.8, -21.9, -20.8, -16.4, -2.45, 2.7, 7.4, 11.3],
	2139: [-25.2, -21.2, -17.4, -13.4, -2.45, 2.45, 5.0, 9.0],
	2195: [-15.8, -11.8, -2.45, 2.45, 4.4, 8.4],
	2283: [-24.0, -19.7, -15.3, -10.9, -2.45, 2.7, 4.4, 8.3],
	2442: [-24.0, -20.0, -15.1, -11.1, -2.45, 2.45, 6.1, 10.1],
	2562: [-15.7, -11.7, -2.45, 2.45, 9.9, 13.4],
	2598: [-28.0, -24.0, -22.5, -18.0, -8.6, -4.1, -2.35, 2.7, 3.8, 7.7, 14.3, 18.8],
	2676: [-27.8, -23.7, -22.4, -17.9, -8.4, -3.9, -2.35, 8.1, 13.3, 17.8],
	2775: [-23.2, -19.2, -14.7, -10.7, -2.35, 2.35, 7.3, 11.3],
	2874: [-18.6, -10.9, -3.75, 4.0, 8.6, 12.4], 2907: [-15.3, -7.8, -3.95, 4.2, 10.5, 15.25],
	3180: [-16.5, -9.0, -3.95, 3.95], 3240: [-15.0, -7.5, -3.95, 3.95],
	3414: [-19.9, -15.9, -13.5, -6.0, -3.95, 9.8],
	3603: [-13.1, -5.3, -4.3, 3.95], 3639: [-12.6, 3.95],
	3829: [-25.54, -21.65, -19.28, -7.67, -4.8, 5.57],
	3846: [-3.26, 3.34],
	4100: [-3.6, 7.7], 13251: [-3.95, 5.1], 13347: [-3.95, 5.25],
	17043: [-4.2, 6.0], 19857: [-8.6, -4.3, -2.65, 5.8],
	20163: [-7.7, -3.3, -2.35, 2.35], 20244: [-7.1, 2.35],
}

const HALF_LENGTH := 1.5
const HALF_WIDTH := 0.30  ## includes the 5 cm antialiasing margin of road_paint
var _paint: SurfaceTool
var _frames: Dictionary[int, Transform3D]
var _levels := {}
var _kerbs: Dictionary


static func plan(axis: PackedVector3Array, step: float, corner: Vector3, kerbs := KERBS) -> Dictionary[int, Transform3D]:
	var crossings: Dictionary[int, Transform3D] = {}
	for m: int in kerbs:
		var at := m / step
		var i := floori(at)
		if i >= axis.size() - 2:
			continue
		var p := axis[i].lerp(axis[i + 1], at - i) - corner
		if p.x < -35 or p.x > Scenery.TILE + 35 or p.z > 35 or p.z < -Scenery.TILE - 35:
			continue
		var ahead := axis[i + 1] - axis[i - 1]
		var along := ahead.lerp(axis[i + 2] - axis[i], at - i).slide(Vector3.UP).normalized()
		if m == Rondeau.Junction.ACROSS or m == Rondeau.Junction.EXIT:
			var road := StreetBlocks.road_frame(axis, roundi(Rondeau.Junction.STATION / step), corner)
			crossings[m] = Rondeau.Junction.crossing(road, m)
		else:
			crossings[m] = Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), p)
	return crossings


static func near(metres: float, margin: float) -> bool:
	for crossing: int in KERBS:
		if absf(metres - crossing) < margin:
			return true
	return false


func draw(tile: Node3D, frames: Dictionary[int, Transform3D], blocks: StreetBlocks, kerbs := KERBS) -> void:
	_kerbs = kerbs
	_frames = frames
	for m: int in _frames:
		var levels := PackedFloat32Array()
		levels.resize(_kerbs[m].size())
		_levels[m] = levels
	for part: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
		_erase_bands(part)
	for suffix in ["_road", "_streets"]:
		for part: MeshInstance3D in tile.find_children("*" + suffix, "MeshInstance3D", true, false):
			var faces := TileShapes.faces(part.mesh)
			for m: int in _frames:
				_cross(_frames[m], _kerbs[m], faces, _levels[m])
	for m: int in _frames:
		var p := _frames[m].origin
		if blocks and p.x >= 0 and p.x < Scenery.TILE and p.z <= 0 and p.z > -Scenery.TILE:
			blocks.frame = _frames[m]
			_refuges(blocks, m, _kerbs[m], _levels[m])
	if _paint:
		var lines := MeshInstance3D.new()
		lines.name = "PedestrianCrossings"
		lines.mesh = _paint.commit()
		lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.visibility_range_end = 1100.0
		tile.add_child(lines)


## A stop line has the same paint as a band, but runs across traffic. The workshop splits each
## band into two 1.4 or 1.5 m rectangles with the same U at the ends of each long edge.
func _erase_bands(part: MeshInstance3D) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_name(0) != "paint":
		return
	var arrays := TileShapes.arrays(mesh, 0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if absf(colors[a].r - 0.5) < 0.005 and colors[a].b < 0.005:
			var u := a if uv[a].x * uv[b].x > 0 else c
			var v := b if uv[u].x * uv[b].x > 0 else a
			if _replaced((vertices[a] + vertices[b] + vertices[c]) / 3.0, vertices[v] - vertices[u]):
				continue
		elif colors[a].r >= 0.11 and colors[a].r <= 0.17:
			# Keep both triangles of a longitudinal stroke together. The diagonal
			# is common to the pair, including at the seam of two carriageways.
			var u := a
			var w := b
			if uv[a].y == uv[b].y or uv[a].x * uv[b].x > 0:
				if uv[a].y != uv[c].y and uv[a].x * uv[c].x < 0:
					w = c
				else:
					u = c
			if _cuts_crossing((vertices[u] + vertices[w]) * 0.5, vertices[w] - vertices[u]):
				continue
		kept.append(a)
		kept.append(b)
		kept.append(c)
	if kept.size() < indices.size():
		arrays[Mesh.ARRAY_INDEX] = kept
		RoadCrossings.replace_surface(part, arrays)


func _cuts_crossing(p: Vector3, along: Vector3) -> bool:
	for m: int in _frames:
		var frame := _frames[m]
		var d := p - frame.origin
		if d.length_squared() > 1156.0 or absf(d.y) > 0.9:
			continue
		var edges: Array = _kerbs[m]
		var z := d.dot(frame.basis.z)
		if z < edges[0] or z > edges[-1]:
			continue
		var projected := absf(along.dot(frame.basis.x))
		if projected > 0.78 * along.length() and absf(d.dot(frame.basis.x)) < HALF_LENGTH + projected * 0.5:
			return true
	return false


func _replaced(p: Vector3, edge: Vector3) -> bool:
	if absf(edge.length() - 1.45) > 0.11:
		return false
	for m: int in _frames:
		var frame := _frames[m]
		var local := frame.inverse() * p
		var limits: Array = _kerbs[m]
		if absf(local.x) < 11.0 and local.z > limits[0] - 0.5 and local.z < limits[-1] + 0.5 and absf(edge.dot(frame.basis.x)) > 1.1:
			return true
	return false


## Intersect with the asphalt itself. This follows the camber on the far lane and clips the paint
## at raised islands and tile boundaries. The same geometry is used in rain, in snow and at night.
func _cross(frame: Transform3D, kerbs: Array, faces: PackedVector3Array, levels: PackedFloat32Array) -> void:
	var local := frame.inverse() * faces
	for i in range(0, local.size(), 3):
		var a := local[i]
		var b := local[i + 1]
		var c := local[i + 2]
		if minf(a.x, minf(b.x, c.x)) >= HALF_LENGTH or maxf(a.x, maxf(b.x, c.x)) <= -HALF_LENGTH:
			continue
		if absf(a.y) > 1.5:
			continue
		var low := minf(a.z, minf(b.z, c.z))
		var high := maxf(a.z, maxf(b.z, c.z))
		for j in range(0, kerbs.size(), 2):
			var start: float = kerbs[j]
			var end: float = kerbs[j + 1]
			if high < start or low > end:
				continue
			for k in [j, j + 1]:
				var z: float = kerbs[k] + (0.4 if k == j else -0.4)
				if z >= low and z <= high:
					var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(0, 1, z), Vector3(0, -1, z), a, b, c)
					if hit != null:
						levels[k] = hit.y
			var n := roundi(end - start)
			var spacing := (end - start) / n
			for k in n:
				var z := start + spacing * (k + 0.5)
				if high > z - HALF_WIDTH and low < z + HALF_WIDTH:
					_band(frame, PackedVector3Array([a, b, c]), z)


func _band(frame: Transform3D, polygon: PackedVector3Array, z: float) -> void:
	for plane: Plane in [Plane(Vector3.RIGHT, HALF_LENGTH), Plane(Vector3.LEFT, HALF_LENGTH),
			Plane(Vector3.BACK, z + HALF_WIDTH), Plane(Vector3.FORWARD, HALF_WIDTH - z)]:
		polygon = Geometry3D.clip_polygon(polygon, plane)
		if polygon.size() < 3:
			return
	if not _paint:
		_paint = SurfaceTool.new()
		_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
		_paint.set_material(Materials.named("paint"))
		_paint.set_normal(Vector3.UP)
		_paint.set_color(Color(0.5, 0.0, 0.0))
	for i in range(1, polygon.size() - 1):
		for p: Vector3 in [polygon[0], polygon[i], polygon[i + 1]]:
			_paint.set_uv(Vector2(p.z - z, p.x))
			_paint.add_vertex(frame * p)


## A path of paving stones joins successive runs across the planted reservations. Its slope
## comes from the two road edges, which can differ in height by several tens of centimetres.
func _refuges(blocks: StreetBlocks, m: int, kerbs: Array, levels: PackedFloat32Array) -> void:
	for j in range(1, kerbs.size() - 1, 2):
		var length: float = kerbs[j + 1] - kerbs[j]
		if length < 1.15:
			continue
		var a := Vector2(kerbs[j], levels[j])
		var b := Vector2(kerbs[j + 1], levels[j + 1])
		# Two long medians rise above the neighbouring carriageways in the middle.
		if m == 1344 or m == 1416:
			var crest := (a + b) * 0.5 + Vector2(0, 0.11 if m == 1344 else 0.24)
			_path(blocks, a, crest)
			_path(blocks, crest, b)
		else:
			_path(blocks, a, b)


func _path(blocks: StreetBlocks, a: Vector2, b: Vector2) -> void:
	var slope := -(b - a).angle()
	var mid := (a + b) * 0.5
	var length := a.distance_to(b)
	blocks.box(0, mid.y, mid.x, 2.64, 0.37, length, Color("a99f91"), "slab", slope)
	for x: float in [-1.36, 1.36]:
		blocks.box(x, mid.y, mid.x, 0.10, 0.38, length, Color("d2cdbc"), "slab", slope)
