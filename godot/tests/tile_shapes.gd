extends "res://tests/support/game_test.gd"
## Nothing asks the graphics card for the triangles of a tile while it is dressed: each question would hold up the drive by one picture.
## The copies that the game reads instead (tile_shapes.gd) say the same thing as the tiles. The lighter versions of a village leave out what
## is too thin to be seen, and nothing else.
## GAME_TEST=1 TRAFFIC=0 PASSERS_BY=0 Godot --headless --audio-driver Dummy --path godot --script res://tests/tile_shapes.gd

const ALLOWED: Array[String] = ["tile_shapes.gd", "import_tile.gd", "lighter_mesh.gd"]  ## the only scripts of the scenery that may ask it
const COMPARED := 40  ## one tile out of this many is compared with its copy
const TOLERANCE := 0.02  ## between two corners (m): the graphics card keeps rounded values

var _wrong := PackedStringArray()  ## pieces whose copy says something else


func run() -> void:
	_check_the_scripts("res://src/world/")
	_check_the_lighter_versions()
	open_world(2.0)
	var shapes: Variant = load("res://src/world/tile_shapes.gd")
	var scenery: Node = world.scenery
	var asking := PackedStringArray()
	var bare := PackedStringArray()
	var kept := PackedStringArray()
	var count := 0
	for d: Array in world.route.tiles:
		var c := Vector2i(int(d[0]), int(d[1])) - Vector2i(scenery._origin)
		var files: RefCounted = scenery.installed.get(c)
		if files == null:
			continue
		var scene: PackedScene = ResourceLoader.load(files.model(), "", ResourceLoader.CACHE_MODE_IGNORE)
		if count % COMPARED == 0:
			_compare(scene, files, shapes)
		var before: int = shapes.asked
		var tile: Node3D = scenery._dresser.build(scene, files, false)
		if shapes.asked > before:
			asking.append(files.name)
		if not FileAccess.file_exists(files.things("shapes")):
			bare.append(files.name)
		for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
			if piece.mesh and piece.mesh.has_meta(shapes.COPY):
				kept.append(piece.name)
		tile.free()
		count += 1
	print("%d tiles dressed, %d without a copy" % [count, bare.size()])
	verify("nothing asks the graphics card for triangles; %d tiles do: %s" % [asking.size(), ", ".join(asking.slice(0, 12))], asking.is_empty())
	verify("no copy stays in memory: %s" % ", ".join(kept.slice(0, 12)), kept.is_empty())
	verify("the copies are those of these tiles; import again: %s" % ", ".join(_wrong.slice(0, 12)), _wrong.is_empty())


func _check_the_scripts(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd") and not file in ALLOWED:
			var text := FileAccess.get_file_as_string(folder + file)
			verify("%s reads the triangles of a tile through TileShapes" % file, not ("surface_get_arrays(" in text or "mesh.get_faces()" in text))
	for inside in DirAccess.get_directories_at(folder):
		_check_the_scripts(folder + inside + "/")


## A village of forty houses and four hundred bars of 2 cm.
func _check_the_lighter_versions() -> void:
	var village := SurfaceTool.new()
	village.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube := BoxMesh.new()
	for i in 440:
		var size := Vector3(8, 6, 8) if i < 40 else Vector3(0.02, 1, 0.02)
		village.append_from(cube, 0, Transform3D(Basis.from_scale(size), Vector3(20.0 + i % 40 * 12.0, 3, 20.0 + i / 40 * 12.0)))
	village.index()
	var lighter: Variant = load("res://src/world/lighter_mesh.gd")
	var versions: Dictionary = lighter._versions(village.commit().surface_get_arrays(0))
	verify("from afar the bars go and the houses stay: %s triangles" % [versions.values().map(func(t: PackedInt32Array) -> int: return t.size() / 3)],
		versions.size() == 1 and versions.values()[0].size() == 40 * 36)
	var parts: Array[ArrayMesh] = lighter.split(village.commit(), 256.0)
	var kept := parts.map(func(m: ArrayMesh) -> int: return m.surface_get_array_index_len(0) / 36)
	verify("cut into squares, the village keeps all its pieces: %s" % [kept], kept.size() == 2 and kept[0] + kept[1] == 440)


func _compare(scene: PackedScene, files: RefCounted, shapes: Variant) -> void:
	var tile: Node = scene.instantiate()
	shapes.attach(tile, files.things("shapes"))
	for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		if not piece.mesh.has_meta(shapes.COPY):
			continue
		for s in piece.mesh.get_surface_count():
			var told: Array = shapes.arrays(piece.mesh, s)
			var true_one: Array = piece.mesh.surface_get_arrays(s)
			var same: bool = told[Mesh.ARRAY_INDEX] == true_one[Mesh.ARRAY_INDEX] and told[Mesh.ARRAY_VERTEX].size() == true_one[Mesh.ARRAY_VERTEX].size()
			for i in range(0, told[Mesh.ARRAY_VERTEX].size() if same else 0, 7):
				same = same and told[Mesh.ARRAY_VERTEX][i].distance_to(true_one[Mesh.ARRAY_VERTEX][i]) < TOLERANCE
			if not same:
				_wrong.append("%s (surface %d)" % [piece.name, s])
	shapes.release(tile)
	tile.free()
