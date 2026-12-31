class_name RoadCrossings
## An upper road and a lower one share a footprint, but not a height. The installed scenery includes
## some of the upper road in the bank below. Apply the same correction to its surface and physics.

const OVER := 5568  ## on the A480 bridge
const UNDER := 8268  ## under the dual carriageway
var _local: Transform3D
var _over: bool


func repair(tile: Node3D, corner: Vector3, axis: PackedVector3Array, step: float) -> void:
	for m: int in [OVER, UNDER]:
		var i := roundi(m / step)
		if i >= axis.size() - 1:
			continue
		var point := axis[i] - corner
		if point.x < -50 or point.x > Scenery.TILE + 50 or point.z > 50 or point.z < -Scenery.TILE - 50:
			continue
		var forward := (axis[i + 1] - axis[i - 1]).slide(Vector3.UP).normalized()
		_local = Transform3D(Basis(forward, Vector3.UP, forward.cross(Vector3.UP)), point).inverse()
		_over = m == OVER
		for street: MeshInstance3D in tile.find_children("*streets", "MeshInstance3D", true, false):
			_surface(street)
			for shape: CollisionShape3D in street.find_children("*", "CollisionShape3D", true, false):
				_collision(shape)
		if not _over:
			for paint: MeshInstance3D in tile.find_children("*road_marking", "MeshInstance3D", true, false):
				_surface(paint)


## Keep the far edge and height of the oncoming carriageway. Its near edge stops under the divider.
func _narrow(vertices: PackedVector3Array) -> bool:
	var changed := false
	for i in vertices.size():
		var p := _local * vertices[i]
		if p.x >= -31 and p.x <= 16 and p.z > -5.42 and p.z < -3 and absf(p.y) < 1.4:
			vertices[i] += _local.basis.transposed().z * (-5.77 - p.z)
			changed = true
	return changed


## Only the lower level of this junction. Repaint the two edges through the underpass in one run.
func _on_bank(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var p := _local * ((a + b + c) / 3.0)
	return absf(p.x) < 30 and absf(p.z) < 13 and p.y < 4.9


func _surface(part: MeshInstance3D) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if _over:
		if not _narrow(vertices):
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
	fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	fresh.surface_set_material(0, part.mesh.surface_get_material(0))
	fresh.surface_set_name(0, part.mesh.surface_get_name(0))
	part.mesh = fresh


func _collision(shape: CollisionShape3D) -> void:
	var original := shape.shape as ConcavePolygonShape3D
	if not original:
		return
	var faces := original.get_faces()
	if _over:
		if not _narrow(faces):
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
