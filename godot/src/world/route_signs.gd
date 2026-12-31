extends RefCounted
## Corrections to the existing sign atlas and posts. Positive stations face traffic
## towards Briançon, negative stations face traffic towards Grenoble.
const ATLAS := 4096.0
## Entry and exit in the workshop atlas (places.json). Each pair has identical dimensions.
const TOWNS := {
	19806: [Vector2(1206, 492), Vector2(916, 492), 284],  # Péage-de-Vizille
	25902: [Vector2(1496, 492), Vector2(1711, 492), 209],  # Séchilienne
	30105: [Vector2(1926, 492), Vector2(2101, 492), 169],  # Gavet
	88041: [Vector2(309, 798), Vector2(584, 798), 269],  # Col du Lautaret
}
const OLD_SALLE := [Vector2(3652, 1396), Vector2(4, 1702)]
const SALLE := [Vector2(1102, 1702), Vector2(1420, 1702)]
## Station and lateral distance of obsolete signs. Remove both feet of wide panels.
const WITHDRAW := {
	# Spurious priority signs where a parallel road was joined to the through lane.
	15866: 6.03, -18166: 6.58, -19821: 6.04, -22974: 5.78, -27521: 5.28, -37035: 5.75,
	-48499: 6.16, -49913: 6.47,
	# The opposing entry is on the other side of a splitter. Keep its signs.
	-30222: 3.9, -50067: 3.7, -110127: 3.9, -114342: 3.8,
	# Reminders on the wrong side of a speed change, and signs inside roundabouts.
	17220: 4.95, 19800: 3.66, 23220: 4.95, 26220: 4.95, 30099: 4.6, -31980: 4.95, 59220: 4.95,
	88035: 4.88, 88038: 4.95, 102384: 3.35, -102450: 4.84, 114284: 4.59,
	# Extra village boundaries inside Le Monêtier and La Salle.
	-101694: 5.12, 107403: 5.35, -107403: 5.36,
}
const PARKING := 0  ## Advance the parking sign so its post no longer hides the name of the pass.
## Posted at an unobstructed roadside, before a roundabout or beyond the tunnel mouth.
## [limit, distance from axis] in km/h and metres. Do not put an acceleration on the ring.
const NEW_SIGNS := {
	4788: [90, 3.4], 15636: [80, 10.1], 16986: [50, 4.65], 26124: [70, 5.0],
	48546: [50, 4.85], 49962: [50, 4.8], 64770: [80, 4.35], -72246: [90, 4.95],
	72960: [90, 4.95], -78948: [90, 4.95], 88014: [PARKING, 4.95],
	111762: [50, 4.95], 111930: [70, 4.7],
}
const SPEED_X := {50: 2370, 70: 2552, 80: 2734, 90: 2916}
var _replacements := {}
var _removed := {}
var _added := {}
var _plates := {}
var _post := BoxMesh.new()


func prepare(world: World) -> void:
	_post.size = Vector3(0.06, 3.08, 0.06)
	_post.material = Materials.named("steel")
	for speed: int in SPEED_X:
		_plates[speed] = _plate(Vector2(SPEED_X[speed], 4), 0.85)
	_plates[PARKING] = _plate(Vector2(368, 186), 0.70)
	for station: int in TOWNS.keys() + [106056, 108597] + WITHDRAW.keys() + NEW_SIGNS.keys():
		var at := absf(station) / float(world.route.step)
		var i := floori(at)
		if i < 1 or i + 1 > world.stretches[0].last:
			continue
		var frame := StreetBlocks.road_frame(world.points, i)
		frame.origin = world.points[i].lerp(world.points[i + 1], at - i)
		if station < 0:
			frame.basis = frame.basis.rotated(Vector3.UP, PI)
		var offset: float = WITHDRAW.get(station, 0)
		if NEW_SIGNS.has(station):
			offset = NEW_SIGNS[station][1]
		frame = frame.translated_local(Vector3(0, 0, offset))
		var margin := 8 if offset == 0 else (0 if NEW_SIGNS.has(station) else 2)
		for cell: Vector2i in TileDresser.cells_near(frame.origin, margin):
			var name: String = world.scenery.names.get(cell, "")
			if name.is_empty():
				continue
			var local := frame
			local.origin -= Vector3(cell.x * Scenery.TILE, 0, -cell.y * Scenery.TILE)
			if NEW_SIGNS.has(station):
				_added.get_or_add(name, []).append([local, NEW_SIGNS[station][0]])
			elif WITHDRAW.has(station):
				_removed.get_or_add(name, []).append(local.origin)
			else:
				_replacements.get_or_add(name, {})[station] = local.inverse()


func build(tile: Node3D, name: String) -> void:
	if _replacements.has(name) or _removed.has(name):
		for part: MeshInstance3D in tile.find_children("*_signs", "MeshInstance3D", true, false):
			_edit(part, _replacements.get(name, {}), _removed.get(name, []))
	for item: Array in _added.get(name, []):
		var frame: Transform3D = item[0]
		for post: bool in [true, false]:
			var node := MeshInstance3D.new()
			node.name = "SignPost" if post else ("ParkingSign" if item[1] == PARKING else "SpeedLimit")
			node.mesh = _post if post else _plates[item[1]]
			node.transform = frame.translated_local(Vector3(0, 0.94, 0) if post else Vector3(-0.05, 2.425, 0))
			node.visibility_range_end = 550
			tile.add_child(node)


func _edit(part: MeshInstance3D, replacements: Dictionary, removed: Array) -> void:
	var mesh: ArrayMesh = part.mesh
	var fresh := ArrayMesh.new()
	var changed := false
	for j in mesh.get_surface_count():
		var arrays := TileShapes.arrays(mesh, j)
		var kind := mesh.surface_get_name(j)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if kind == "signs" and not replacements.is_empty():
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			for i in vertices.size():
				var updated := _face(vertices[i], uv[i], replacements)
				if updated != uv[i]:
					uv[i] = updated
					changed = true
			arrays[Mesh.ARRAY_TEX_UV] = uv
		if kind in ["signs", "steel"] and not removed.is_empty():
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for i in range(0, indices.size(), 3):
				var mid := (vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
				if _obsolete(mid, removed):
					changed = true
					continue
				kept.append(indices[i])
				kept.append(indices[i + 1])
				kept.append(indices[i + 2])
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		TileShapes.add_surface(fresh, arrays, kind, mesh.surface_get_material(j))
	if changed:
		part.mesh = fresh


func _obsolete(p: Vector3, removed: Array) -> bool:
	for centre: Vector3 in removed:
		var d := p - centre
		if d.x * d.x + d.z * d.z < 1.32 and absf(d.y) < 3.2:
			return true
	return false


func _face(p: Vector3, uv: Vector2, replacements: Dictionary) -> Vector2:
	for m: int in replacements:
		var local: Vector3 = replacements[m] * p
		if absf(local.x) > 1.5 or absf(local.z) > 7.0 or absf(local.y) > 3.0:
			continue
		var enter := local.z < 0 if m == 108597 else local.z > 0
		var index := 0 if enter else 1
		var pair: Array = TOWNS.get(m, SALLE)
		var old: Vector2 = pair[1 - index] if TOWNS.has(m) else OLD_SALLE[index]
		var width: int = pair[2] if TOWNS.has(m) else 312
		if Rect2(old, Vector2(width, 62)).grow(0.5).has_point(uv * ATLAS):
			return uv + (pair[index] - old) / ATLAS
	return uv


func _plate(origin: Vector2, width: float) -> ArrayMesh:
	var plate := SurfaceTool.new()
	plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	plate.set_material(Materials.named("signs"))
	plate.set_normal(Vector3.LEFT)
	for corner: Vector2 in [Vector2.DOWN, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, Vector2.ZERO, Vector2.RIGHT]:
		plate.set_uv((origin + corner * 176) / ATLAS)
		plate.add_vertex(Vector3(0, 0.5 - corner.y, corner.x - 0.5) * width)
	return plate.commit()
