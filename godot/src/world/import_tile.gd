@tool
extends EditorScenePostImport
## Applied by Godot when tiles are imported: removes the materials coming from Blender and only keeps their name, on
## each surface.
## The game puts its own instead (tile_dresser.gd). No material may be created in the loading tasks: Godot 4.8 then sometimes
## corrupts its list of materials and starts looping forever ("p_elem->_root" error).
##
## Also prepares what would be expensive while driving: lighter versions of what is seen from afar, collisions in small
## pieces, and next to the tile a copy of the triangles that the game reworks (tile_shapes.gd).

const LIGHTENED: Array[String] = ["village", "pavements", "structures"]  ## made of many separate pieces
const LARGE := 80000  ## triangles beyond which such a piece is cut into squares
const SQUARE := 256.0  ## (m)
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
			if String(n.name).ends_with("terrain"):
				n.mesh = _lighten(n.mesh)
			elif LIGHTENED.any(func(kind: String) -> bool: return String(n.name).ends_with(kind)):
				_split(n, scene)
		TileShapes.save(scene, f.replace("/tiles/", "/shapes/").replace(".gltf", ".shapes"))
		for b: StaticBody3D in scene.find_children("*", "StaticBody3D", true, false):
			_cut_up(b, scene)
	elif f.ends_with("/rocks.gltf") or f.ends_with("/objects.gltf") or "/garage/" in f:
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			n.mesh = _lighten(n.mesh)
	return scene


## Cuts a village into squares if it is a large one, and gives each part its lighter versions.
func _split(whole: MeshInstance3D, scene: Node) -> void:
	var triangles := 0
	for s in whole.mesh.get_surface_count():
		triangles += whole.mesh.surface_get_array_index_len(s) / 3
	var parts: Array[ArrayMesh] = [whole.mesh]
	if triangles > LARGE:
		parts = LighterMesh.split(whole.mesh, SQUARE)
	for k in range(1, parts.size()):
		var part := MeshInstance3D.new()
		part.name = String(whole.name).insert(String(whole.name).rfind("_"), "_part%d" % k)
		part.transform = whole.transform
		part.mesh = LighterMesh.of(parts[k])
		whole.get_parent().add_child(part)
		part.owner = scene
	whole.mesh = LighterMesh.of(parts[0])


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
