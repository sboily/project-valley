class_name RoadCrossings
## An upper road and a lower one share a footprint, but not a height. The installed scenery includes
## some of the upper road in the bank below. Apply the same correction to its surface and physics.

const OVER := 5568  ## on the A480 bridge
const PONT_DE_CLAIX := 7230
const UNDER := 8268  ## under the dual carriageway
const FLYOVER := 4662
const MERGE := 4824
const ROMANCHE := 15510  ## base of the ramp coming from beneath the N85
const CHAMBON := 64746
var _local: Transform3D
var _station: int
var _seam := PackedVector3Array()


func repair(tile: Node3D, corner: Vector3, axis: PackedVector3Array, step: float) -> void:
	for m in [3894, 5340, 6492, 7494]:
		var road := StreetBlocks.road_frame(axis, roundi(m / step), corner)
		if Rect2(-100, -Scenery.TILE - 100, Scenery.TILE + 200, Scenery.TILE + 200).has_point(Vector2(road.origin.x, road.origin.z)):
			_local = road.inverse()
			_station = m
			_move_rail(tile)
	for m: int in [Rondeau.Cutting.STATION, FLYOVER, MERGE, OVER, PONT_DE_CLAIX, UNDER, ROMANCHE]:
		var i := roundi(m / step)
		if i >= axis.size() - 1:
			continue
		var point := axis[i] - corner
		var margin := 150 if m == ROMANCHE else 50
		if m == Rondeau.Cutting.STATION:
			margin = Rondeau.Cutting.REACH
		if point.x < -margin or point.x > Scenery.TILE + margin or point.z > margin or point.z < -Scenery.TILE - margin:
			continue
		var road := StreetBlocks.road_frame(axis, i, corner)
		_local = Rondeau.Cutting.frame(road).inverse() if m == Rondeau.Cutting.STATION else road.inverse()
		_station = m
		if m == FLYOVER or m == MERGE:
			# The other ramp stops short of the driving surface. Join its inner edge to the
			# shoulder, following the height and curvature of the main mesh at every sample.
			_seam.clear()
			for j in range(i - 2, i + 4):
				var right := (axis[j + 1] - axis[j - 1]).cross(Vector3.UP).normalized()
				var offset := 2.32 if m == FLYOVER else -2.32
				_seam.append(_local * (axis[j] - corner + right * offset))
		_streets(tile)
		if m in [Rondeau.Cutting.STATION, PONT_DE_CLAIX, ROMANCHE]:
			for ground: MeshInstance3D in tile.find_children("*_terrain", "MeshInstance3D", true, false):
				var original := ground.mesh
				_surface(ground)
				# TileDresser.complete assigns the aerial photo on the main thread.
				for entry: Array in tile.get_meta("to_finish"):
					if entry[0] == original:
						entry[0] = ground.mesh
				for shape: CollisionShape3D in ground.find_children("*", "CollisionShape3D", true, false):
					_collision(shape)
		if m in [Rondeau.Cutting.STATION, UNDER, PONT_DE_CLAIX, ROMANCHE]:
			for paint: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
				_surface(paint)


## The crossing bands must be clipped to the corrected kerbs and approach.
func junction(tile: Node3D, road: Transform3D) -> void:
	_local = road.inverse()
	_station = Rondeau.Junction.STATION
	_streets(tile)
	for surface: MeshInstance3D in tile.find_children("*_road", "MeshInstance3D", true, false):
		_surface(surface)
		for shape: CollisionShape3D in surface.find_children("*", "CollisionShape3D", true, false):
			_collision(shape)
	_move_rail(tile)


func chambon(tile: Node3D, road: Transform3D) -> void:
	_local = road.inverse()
	_station = CHAMBON
	_streets(tile)


func _streets(tile: Node3D) -> void:
	for street: MeshInstance3D in tile.find_children("*streets", "MeshInstance3D", true, false):
		_surface(street)
		for shape: CollisionShape3D in street.find_children("*", "CollisionShape3D", true, false):
			_collision(shape)


## The imported barrier is split into visible rails and a separate collision
## wall. Move both, including the posts at the edge of the added lane.
func _move_rail(tile: Node3D) -> void:
	for part: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		var sign := String(part.name).ends_with("_signs")
		var kerb := _station == Rondeau.Junction.STATION and String(part.name).ends_with("_pavements")
		if not (kerb or String(part.name).ends_with("_guardrails") or sign and _station in [5340, 7494]):
			continue
		var mesh: ArrayMesh = part.mesh
		var fresh := ArrayMesh.new()
		var changed := false
		for i in mesh.get_surface_count():
			var data := TileShapes.arrays(mesh, i)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var moved := _adjust(vertices) if kerb else _displace(vertices, sign)
			if moved:
				changed = true
				data[Mesh.ARRAY_VERTEX] = vertices
			TileShapes.add_surface(fresh, data, mesh.surface_get_name(i), mesh.surface_get_material(i))
		if changed:
			part.mesh = fresh
			if kerb:
				for shape: CollisionShape3D in part.find_children("*", "CollisionShape3D", true, false):
					_collision(shape)
	for wall: StaticBody3D in tile.find_children("*_wall", "StaticBody3D", true, false):
		for shape: CollisionShape3D in wall.find_children("*", "CollisionShape3D", true, false):
			_collision(shape, true)


func _displace(vertices: PackedVector3Array, sign: bool) -> bool:
	var changed := false
	var right := _local.basis.transposed().z
	for i in vertices.size():
		var p := _local * vertices[i]
		if _station == Rondeau.Junction.STATION:
			var end := Rondeau.Junction.rail(p)
			if end != p:
				vertices[i] += _local.basis.transposed() * (end - p)
				changed = true
			continue
		if _station == 3894:
			# Pull the end of the rail and its collision back inside the splitter.
			if p.x > -1 and p.x < 7 and p.z > -4.8 and p.z < -2.7:
				var tip := smoothstep(-0.3, 6, p.x)
				vertices[i] += right * (1.13 * tip) - Vector3.UP * (0.32 * tip)
				changed = true
			continue
		if p.z < 4.7 or p.z > 11.6 or absf(p.y) > 5.0:
			continue
		var m := _station + p.x
		var shift: float
		if _station == 7494:
			# Move the shoulder sign and delineator clear of the weaving lane.
			if sign and m > 7538 and m < 7584:
				shift = 3.25 if m < 7560 else 1.25
		elif sign:
			shift = 3.28 if m > 5296 and m < 5334 else 0.0
		elif _station == 5340:
			shift = 3.32 * smoothstep(5260, 5318, m) * (1.0 - smoothstep(5328, 5376, m))
		else:
			shift = smoothstep(6402, 6441, m) * (3.03 - 1.06 * smoothstep(6438, 6459, m)) * (1.0 - smoothstep(6522, 6564, m))
		if shift > 0.0:
			vertices[i] += right * shift
			changed = true
	return changed


## The short connector from the T junction to the service road was missing from
## the ground mesh. The side road sits 44 cm below the boulevard. Use the same
## sloping apron for the rendered asphalt and for the suspension.
static func service_road(tile: Node3D, road: Transform3D) -> void:
	var cross := PackedVector3Array([
		Vector3(-8.1, 0.008, 2.45), Vector3(1.05, 0.008, 2.45),
		Vector3(-6.25, -0.035, 4), Vector3(-0.74, -0.035, 4),
		Vector3(-5.42, -0.16, 7.5), Vector3(-1.03, -0.16, 7.5),
		Vector3(-5.42, -0.25, 13), Vector3(-1.03, -0.25, 13),
		Vector3(-5.42, -0.29, 17), Vector3(0.10, -0.29, 17),
		Vector3(-6.05, -0.36, 21), Vector3(-1.20, -0.36, 21),
		Vector3(-9.18, -0.37, 24.9), Vector3(-2.51, -0.44, 24.9),
	])
	pave(tile, road, cross, "ServiceRoad")


## Inside of the left turn. Tie the ramp into the far edge of the crossing
## carriageway, using the levels of both meshes at the seam.
static func sisteron(tile: Node3D, road: Transform3D) -> void:
	pave(tile, road, PackedVector3Array([
		Vector3(18.64, -0.383, -7.88), Vector3(12.37, -0.201, -7.88),
		Vector3(17.98, -0.408, -9.12), Vector3(13.45, -0.29, -9.12),
		Vector3(16.48, -0.471, -11.49), Vector3(14.20, -0.42, -11.49),
		Vector3(14.78, -0.537, -13.96), Vector3(14.02, -0.536, -13.96),
		Vector3(13.76, -0.588, -15.62), Vector3(13.47, -0.59, -15.62),
	]), "SisteronRamp")


static func pave(tile: Node3D, road: Transform3D, cross: PackedVector3Array, title: String) -> void:
	var asphalt := SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	asphalt.set_material(Materials.named("roadway"))
	asphalt.set_color(Color.BLACK)
	for j in range(0, cross.size() - 2, 2):
		for index in [j, j + 1, j + 2, j + 2, j + 1, j + 3]:
			var p := cross[index]
			asphalt.set_uv(Vector2(p.x, p.z))
			asphalt.add_vertex(road * p)
	asphalt.generate_normals()
	var patch := MeshInstance3D.new()
	patch.name = title
	patch.mesh = asphalt.commit()
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.add_child(patch)
	patch.create_trimesh_collision()


func _adjust(vertices: PackedVector3Array, terrain := false) -> bool:
	var changed := false
	for i in vertices.size():
		var p := _local * vertices[i]
		if _station == Rondeau.Junction.STATION:
			var end := Rondeau.Junction.fit(p)
			if end != p:
				vertices[i] += _local.basis.transposed() * (end - p)
				changed = true
			continue
		if _station == Rondeau.Cutting.STATION:
			var y := Rondeau.Cutting.height(p, terrain)
			if y != p.y:
				vertices[i].y += y - p.y
				changed = true
			continue
		if _station == CHAMBON:
			# The old cliff road meets the portal from above. Its last triangles
			# should tuck just below the two consecutive grades of the tunnel deck.
			if p.x >= -2 and p.x <= 3.1 and p.z >= -3.4 and p.z <= 3.65 and absf(p.y) < 2.5:
				vertices[i].y += p.x * (0.016 if p.x > 0 else 0.006) - 0.015 - p.y
				changed = true
			continue
		if _station == ROMANCHE:
			# Below the N85 the imported approach grazes the underside of
			# the deck. Lower both verges with the road, clear of the abutment.
			if p.x <= -138 or p.x >= -32 or p.z < -13 or p.z > 20:
				continue
			if p.x < -81:
				var centre := 7.2 + (p.x + 104) * (0.49 if p.x < -104 else 0.34)
				if p.y > 0.3 or absf(p.z - centre) > 6.0:
					continue
			elif p.z < 0.9 - 0.12 * p.x:
				continue
			var depth := 1.65 * smoothstep(-138, -90, p.x) * (1.0 - smoothstep(-85, -32, p.x))
			var grade := -0.51 + 0.17 * (1.0 - smoothstep(-138, -103, p.x)) + 0.09 * smoothstep(-79, -46, p.x)
			var target := lerpf(p.y, grade, minf(1, depth * 2.5)) - depth
			if terrain:
				target = minf(p.y, target - 0.15)
			vertices[i].y += target - p.y
			changed = true
			continue
		if _station == PONT_DE_CLAIX:
			# The embankment lifted the outer edge of the northbound lanes
			# under the bridge. Leave the bridge and its markings above intact.
			if p.x > -7 and p.x < 15 and p.z > -24.4 and p.z < -12.0 and p.y < 2.45:
				var level := 0.073 - 0.0015 * p.x
				if terrain:
					level = minf(p.y, level - 0.16)
				vertices[i].y += level - p.y
				changed = true
			continue
		if _station == OVER:
			# Keep the far edge and the height of the oncoming carriageway.
			if p.x >= -31 and p.x <= 16 and p.z > -5.42 and p.z < -3 and absf(p.y) < 1.4:
				vertices[i] += _local.basis.transposed().z * (-5.77 - p.z)
				changed = true
			continue
		var z := p.z if _station == FLYOVER else -p.z
		if z < 2.28 or z > 4.75 or absf(p.y) > 0.48 or p.x < -9.0 or p.x > 16.0:
			continue
		for k in range(1, _seam.size()):
			if p.x <= _seam[k].x:
				var a := _seam[k - 1]
				var b := _seam[k]
				var target := a.lerp(b, inverse_lerp(a.x, b.x, p.x))
				vertices[i] += _local.basis.transposed() * (target - p)
				changed = true
				break
	return changed


## Only the lower level of this junction. Repaint the two edges through the underpass in one run.
func _on_bank(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var p := _local * ((a + b + c) / 3.0)
	return absf(p.x) < 30 and absf(p.z) < 13 and p.y < 4.9


func _surface(part: MeshInstance3D) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1:
		return
	var arrays := TileShapes.arrays(mesh, 0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if _station != UNDER:
		if not _adjust(vertices, String(part.name).ends_with("_terrain")):
			return
		arrays[Mesh.ARRAY_VERTEX] = vertices
	else:
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			if not _on_bank(vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]]):
				kept.append_array(indices.slice(i, i + 3))
		if kept.size() == indices.size():
			return
		arrays[Mesh.ARRAY_INDEX] = kept
	replace_surface(part, arrays)


static func replace_surface(part: MeshInstance3D, arrays: Array) -> void:
	if arrays[Mesh.ARRAY_INDEX].is_empty():
		part.hide()
		return
	var fresh := ArrayMesh.new()
	TileShapes.add_surface(fresh, arrays, part.mesh.surface_get_name(0), part.mesh.surface_get_material(0))
	part.mesh = fresh


func _collision(shape: CollisionShape3D, wall := false) -> void:
	var original := shape.shape as ConcavePolygonShape3D
	if not original:
		return
	var faces := original.get_faces()
	if wall:
		if not _displace(faces, false):
			return
	elif _station != UNDER:
		if not _adjust(faces, String(shape.get_parent().get_parent().name).ends_with("_terrain")):
			return
	else:
		var kept := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			if not _on_bank(faces[i], faces[i + 1], faces[i + 2]):
				kept.append_array(faces.slice(i, i + 3))
		if kept.size() == faces.size():
			return
		faces = kept
	if faces.is_empty():
		shape.disabled = true
		return
	var corrected := ConcavePolygonShape3D.new()
	corrected.set_faces(faces)
	corrected.backface_collision = original.backface_collision
	shape.shape = corrected
