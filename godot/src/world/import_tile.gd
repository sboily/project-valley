@tool
extends EditorScenePostImport
## Applied by Godot when tiles are imported: removes the materials coming from Blender and only keeps their name, on
## each surface.
## The game puts its own instead (tile_dresser.gd). No material may be created in the loading tasks: Godot 4.8 then sometimes
## corrupts its list of materials and starts looping forever ("p_elem->_root" error).
##
## Also prepares what would be expensive while driving: lighter versions of what is seen from afar, collisions in small
## pieces.

const CHUNK := 1400  ## triangles per collision piece: beyond this, the physics engine takes more than a millisecond to store it


func _post_import(scene: Node) -> Object:
	var f := get_source_file()
	if "/tiles/" in f:
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				var m := n.mesh.surface_get_material(s)
				if m:
					n.mesh.surface_set_name(s, m.resource_name)
					n.mesh.surface_set_material(s, null)
			if String(n.name).ends_with("mountain_terrain"):
				n.mesh = _lighten(n.mesh)
		for b: StaticBody3D in scene.find_children("*", "StaticBody3D", true, false):
			_cut_up(b, scene)
	elif f.ends_with("/rocks.gltf") or f.ends_with("/objects.gltf") or "/garage/" in f:
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			n.mesh = _lighten(n.mesh)
	return scene


## The same mesh with simpler and simpler versions, which Godot picks by distance (less than one pixel of difference on
## screen).
func _lighten(mesh: ArrayMesh) -> ArrayMesh:
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		var flags := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s), [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s), flags)
	im.generate_lods(60.0, 25.0, [])
	return im.get_mesh()


## Replaces a collision body that is too heavy with several neighbouring ones, which scenery.gd adds one by one.
func _cut_up(body: StaticBody3D, scene: Node) -> void:
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
		var mesh := shape.shape as ConcavePolygonShape3D
		if mesh == null or mesh.get_faces().size() <= CHUNK * 3:
			continue
		var n := 0
		for t: PackedVector3Array in _chunks(mesh.get_faces()):
			var c := ConcavePolygonShape3D.new()
			c.set_faces(t)
			c.backface_collision = mesh.backface_collision
			if n == 0:
				shape.shape = c
			else:
				var b: StaticBody3D = body.duplicate()
				b.name = "%s_%d" % [body.name, n]
				body.get_parent().add_child(b)
				b.owner = scene
				for k: CollisionShape3D in b.get_children():
					k.owner = scene
					k.shape = c
			n += 1


## Splits the triangles in two, at the middle of the longest side, until each packet is small enough.
func _chunks(t: PackedVector3Array) -> Array[PackedVector3Array]:
	if t.size() <= CHUNK * 3:
		return [t]
	var low := t[0]
	var high := t[0]
	for i in range(0, t.size(), 3):
		low = low.min(t[i])
		high = high.max(t[i])
	var axis := 0 if high.x - low.x > high.z - low.z else 2
	var middle := (low[axis] + high[axis]) / 2.0
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for i in range(0, t.size(), 3):
		if t[i][axis] < middle:
			a.append_array([t[i], t[i + 1], t[i + 2]])
		else:
			b.append_array([t[i], t[i + 1], t[i + 2]])
	if a.is_empty() or b.is_empty():
		return [t]
	return _chunks(a) + _chunks(b)
