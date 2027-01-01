class_name TileDresser
extends RefCounted
## Dresses a tile from the files made by the workshop: materials, trees, shrubs, rocks, parked cars, grass, snowbanks.
## Everything here runs in background tasks, except complete().

const FOREST_SHARE := 2.4  ## range of the trees on the detailed mountains, as a share of the other trees' range
const SHRUB_SHARE := 0.32  ## the same for the shrubs
const FLOWER_SHARE := 0.11  ## the same for the flowers
const HALF_TILE := 380.0  ## added to the ranges, which Godot counts from the middle of each group (m)
const HALF_CELL := 50.0  ## the same for the grass
const MAX_GROUP := 24000  ## triangles in a group of rocks or parked cars; beyond this it is split in four
const BOULDERS := 6  ## the first models: large enough to be seen from afar, and to stop a car
const GRASS_CELLS := 64
const FLOATS := 16  ## per plant or object: transform, then four values of its own
## Display range of the small objects (m), on top of half the diagonal of a tile.
const RANGES := {"road_marking": 1100.0, "signs": 900.0, "guardrails": 1300.0}
const HALF_DIAGONAL := 362.0
const WITHOUT_SHADOW: Array[String] = ["mountain_terrain", "backdrop", "road_marking", "water"]

var tree_range := 1900.0
var grass_range := 130.0
var clearings: Dictionary[String, Array] = {}  ## name of a tile -> its Clearings
var _neutral: Texture2D = load("res://assets/textures/control/neutral.png")  ## control map of the tiles that have no road
var _tree := Plants.tree()
var _far_tree := Plants.far_tree()
var _tuft := Plants.tuft()
var _shrub := Plants.shrub()
var _garden_tree := Plants.garden_tree()
var _flowers := Plants.flowers()
var _rocks := Props.rocks()
var _objects := Props.objects()
var _grenoble := Grenoble.new()
var _briancon := preload("res://src/world/briancon/briancon.gd").new()
var _route_details := preload("res://src/world/route_details.gd").new()


func prepare_city(world: World) -> void:
	_grenoble.prepare(world, _tree, _shrub, _objects, clearings)
	_briancon.prepare(world, _tree, _shrub, _objects, clearings)
	_route_details.prepare(world)


## Applies the ranges chosen in the settings to everything already planted.
func apply_ranges(tree: SceneTree) -> void:
	tree.set_group("trees", "visibility_range_end", tree_range + HALF_TILE)
	tree.set_group("far_trees", "visibility_range_end", tree_range * FOREST_SHARE + HALF_TILE)
	tree.set_group("shrubs", "visibility_range_end", tree_range * SHRUB_SHARE + HALF_TILE)
	tree.set_group("flowers", "visibility_range_end", tree_range * FLOWER_SHARE + HALF_TILE)
	tree.set_group("grass", "visibility_range_end", grass_range + HALF_CELL)
	tree.set_group("grass", "visible", grass_range > 0.0)


## The tile without its detail layers. "forest": in the detailed mountains, where the trees are seen from afar.
func build(scene: PackedScene, files: TileFiles, forest: bool) -> Node3D:
	var tile: Node3D = scene.instantiate()
	tile.name = "tile_" + files.name
	TileShapes.attach(tile, files.things("shapes"))
	_dress(tile, files)
	_plant_trees(tile, files, forest)
	_grenoble.build(tile, files.name)
	_briancon.build(tile, files.name)
	_route_details.build(tile, files.name)
	TileShapes.release(tile)
	return tile


## On the main thread: materials specific to the tile (ground, flat roofs). No material may be created or freed in a
## background task, see import_tile.gd.
static func complete(tile: Node3D) -> void:
	var photo: Texture2D = tile.get_meta("photo")
	for x: Array in tile.get_meta("to_finish"):
		var mesh: ArrayMesh = x[0]
		mesh.surface_set_material(x[1], Materials.ground(photo, x[2], tile.get_meta("relief")) if x[2] else Materials.flat_roof(photo))
	tile.remove_meta("to_finish")
	tile.remove_meta("relief")


## The layer of what only shows close up.
func build_details(files: TileFiles, winter: bool) -> Node3D:
	var layer := Node3D.new()
	layer.name = "details"
	layer.set_meta("winter", winter)
	_grow_shrubs(layer, files)
	_set_rocks(layer, files)
	_park(layer, files)
	if winter:
		SnowBanks.pile_up(layer, files, clearings_of(files))
	_plant_flowers(layer, files, not winter)
	return layer


func clearings_of(files: TileFiles) -> Array:
	return clearings.get(files.name, [])


## Reads a picture from a background task. Godot 4.8 never lets go of what load() returns inside a task of the
## WorkerThreadPool: the pictures of all the tiles left behind would stay in memory. In a thread of its own, it does.
static func _picture(path: String) -> Texture2D:
	var t := Thread.new()
	t.start(ResourceLoader.load.bind(path))
	return t.wait_to_finish()


## Gives each surface its material, from the name kept by import_tile.gd. The materials specific to the tile come later,
## see complete().
func _dress(tile: Node3D, files: TileFiles) -> void:
	var to_finish := []
	tile.set_meta("photo", _picture(files.photo()))
	tile.set_meta("relief", _picture(files.picture("relief")))
	for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		_set_display(piece)
		if String(piece.name).ends_with("road_marking"):
			RoadPaint.join_styles(piece)
		elif String(piece.name).ends_with("buildings"):
			piece.mesh = _grenoble.buildings(files.name, piece.mesh)
		var mesh: ArrayMesh = piece.mesh
		var mountain := String(piece.name).ends_with("mountain_terrain")
		for s in mesh.get_surface_count():
			var material := mesh.surface_get_name(s)
			if material.begins_with("ground_"):
				to_finish.append([mesh, s, _neutral if mountain else _picture(files.picture("control"))])
			elif material.begins_with("roof_flat_"):
				to_finish.append([mesh, s, null])
			elif material == "signs" and files.signs:
				mesh.surface_set_material(s, files.signs)
			else:
				mesh.surface_set_material(s, _grenoble.material(files.name, material))
	tile.set_meta("to_finish", to_finish)


## Shadow, lamps and display range of a piece of the tile, from the end of its name.
func _set_display(piece: MeshInstance3D) -> void:
	var piece_name := String(piece.name)
	if WITHOUT_SHADOW.any(func(end: String) -> bool: return piece_name.ends_with(end)):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if piece_name.ends_with("terrain"):
		piece.layers = 2  # out of reach of the tunnel lamps
	for kind: String in RANGES:
		if piece_name.ends_with(kind):
			piece.visibility_range_end = RANGES[kind] + HALF_DIAGONAL


## .trees and .bushes files: raw MultiMesh buffer, 16 floats per plant (transform, tint, species).
func _plant_trees(tile: Node3D, files: TileFiles, forest: bool) -> void:
	var file := files.things("trees")
	var trees := _floats(file) if FileAccess.file_exists(file) else PackedFloat32Array()
	var garden := files.things("gardens")
	if _garden_tree and FileAccess.file_exists(garden):
		trees = _plant_garden(tile, garden, trees, clearings_of(files))
	if not trees.is_empty():
		var reach := tree_range * (FOREST_SHARE if forest else 1.0) + HALF_TILE
		var there := Clearing.thin(trees, FLOATS, clearings_of(files), Garages.CROWN)
		var plants := _group(tile, _far_tree if forest else _tree, there, FLOATS, reach)
		plants.add_to_group("far_trees" if forest else "trees")
	_grow_by_chalet(tile, files, ChaletPlants.TREES, _tree, tree_range + HALF_TILE, "trees")
	_grow_by_chalet(tile, files, ChaletPlants.GARDEN, _garden_tree, tree_range + HALF_TILE, "trees")


## What the game itself adds to the scenery there. mesh: null with a scenery that does not have these plants.
static func _grow_by_chalet(layer: Node3D, files: TileFiles, kind: int, mesh: Mesh, reach: float, group: String) -> MultiMeshInstance3D:
	var plants := ChaletPlants.growing(files.name, kind)
	if mesh == null or plants.is_empty():
		return null
	var grown := _group(layer, mesh, plants, FLOATS, reach)
	grown.add_to_group(group)
	return grown


## .gardens file: how many trees the .trees file has, how many of them it replaces, their ranks in order, then its own
## trees. Returns the trees that are left.
func _plant_garden(tile: Node3D, file: String, trees: PackedFloat32Array, cleared: Array) -> PackedFloat32Array:
	var raw := FileAccess.get_file_as_bytes(file)
	var head := 8 + raw.decode_s32(4) * 4
	var there := Clearing.thin(raw.slice(head).to_float32_array(), FLOATS, cleared, Garages.CROWN)
	if not there.is_empty():
		_group(tile, _garden_tree, there, FLOATS, tree_range + HALF_TILE).add_to_group("trees")
	if raw.decode_s32(0) * FLOATS != trees.size():
		return trees  # made for another version of the .trees file
	var left := PackedFloat32Array()
	var start := 0
	for rank in raw.slice(8, head).to_int32_array():
		left.append_array(trees.slice(start, rank * FLOATS))
		start = (rank + 1) * FLOATS
	left.append_array(trees.slice(start))
	return left


## .flowers file: same instances as the .bushes ones. shown: not under the snow.
func _plant_flowers(layer: Node3D, files: TileFiles, shown: bool) -> void:
	var file := files.things("flowers")
	if _flowers and FileAccess.file_exists(file):
		var there := Clearing.thin(_floats(file), FLOATS, clearings_of(files), 0.5)
		var clumps := _group(layer, _flowers, there, FLOATS, tree_range * FLOWER_SHARE + HALF_TILE)
		clumps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clumps.visible = shown
		clumps.name = "flowers"
		clumps.add_to_group("flowers")
	var more := _grow_by_chalet(layer, files, ChaletPlants.FLOWERS, _flowers, tree_range * FLOWER_SHARE + HALF_TILE, "flowers")
	if more:
		more.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		more.visible = shown


func _grow_shrubs(layer: Node3D, files: TileFiles) -> void:
	var file := files.things("bushes")
	if FileAccess.file_exists(file):
		var there := Clearing.thin(_floats(file), FLOATS, clearings_of(files), Garages.CROWN / 2.0)
		_group(layer, _shrub, there, FLOATS, tree_range * SHRUB_SHARE + HALF_TILE).add_to_group("shrubs")
	_grow_by_chalet(layer, files, ChaletPlants.BUSHES, _shrub, tree_range * SHRUB_SHARE + HALF_TILE, "shrubs")


static func _floats(file: String) -> PackedFloat32Array:
	return FileAccess.get_file_as_bytes(file).to_float32_array()


## Reads a file made of the count of each model, then 16 floats per object: a buffer per model, empty or not.
static func _by_model(file: String, models: int) -> Array[PackedFloat32Array]:
	var raw := FileAccess.get_file_as_bytes(file)
	var cursor := models * 4
	var found: Array[PackedFloat32Array] = []
	for k in models:
		var size := raw.decode_u32(k * 4) * FLOATS * 4
		found.append(raw.slice(cursor, cursor + size).to_float32_array())
		cursor += size
	return found


## .rocks file: 12 models (transform, tint, solid or not). Large boulders near a road stop the car.
func _set_rocks(layer: Node3D, files: TileFiles) -> void:
	var by_chalet := ChaletPlants.rocks(files.name)
	for k in by_chalet.size():
		if not by_chalet[k].is_empty():
			_group(layer, _rocks[k], by_chalet[k], FLOATS, 400.0)
	var file := files.things("rocks")
	if not FileAccess.file_exists(file):
		return
	var body := StaticBody3D.new()
	var buffers := _by_model(file, Props.ROCKS)
	for k in Props.ROCKS:
		buffers[k] = Clearing.thin(buffers[k], FLOATS, clearings_of(files), 0.5)
		if buffers[k].is_empty():
			continue
		var boulder := k < BOULDERS
		_split_groups(layer, _rocks[k], buffers[k], 1290.0 if boulder else 680.0, boulder)
		if boulder:
			_add_boulder_shapes(body, _rocks[k].get_aabb(), buffers[k])
	if body.get_child_count() > 0:
		layer.add_child(body)
	else:
		body.free()


static func _add_boulder_shapes(body: StaticBody3D, box: AABB, t: PackedFloat32Array) -> void:
	for i in range(0, t.size(), FLOATS):
		if t[i + 15] < 0.5:
			continue
		var x := Vector3(t[i], t[i + 4], t[i + 8])
		var z := Vector3(t[i + 2], t[i + 6], t[i + 10])
		var block := BoxShape3D.new()
		block.size = Vector3(box.size.x * x.length(), box.size.y * t[i + 5], box.size.z * z.length()) * 0.8
		var shape := CollisionShape3D.new()
		shape.shape = block
		shape.transform = Transform3D(Basis(x.normalized(), Vector3.UP, z.normalized()), _place(t, i) + Vector3.UP * block.size.y * 0.5)
		body.add_child(shape)


## .objects file: 16 models (parked cars, tables). All of them stop the car.
func _park(layer: Node3D, files: TileFiles) -> void:
	var file := files.things("objects")
	if not FileAccess.file_exists(file):
		return
	var body := StaticBody3D.new()
	var buffers := _by_model(file, Props.OBJECTS)
	for k in Props.OBJECTS:
		var t := buffers[k]
		if t.is_empty():
			continue
		_split_groups(layer, _objects[k], t, 1100.0, true)
		var box := _objects[k].get_aabb()
		var block := BoxShape3D.new()
		block.size = box.size * Vector3(0.86, 0.9, 0.96)
		var middle := Transform3D(Basis.IDENTITY, box.get_center() + Vector3.UP * 0.1)
		for i in range(0, t.size(), FLOATS):
			var shape := CollisionShape3D.new()
			shape.shape = block
			shape.transform = Transform3D(_basis(t, i), _place(t, i)) * middle
			body.add_child(shape)
	layer.add_child(body)


static func _basis(t: PackedFloat32Array, i: int) -> Basis:
	return Basis(Vector3(t[i], t[i + 4], t[i + 8]), Vector3(t[i + 1], t[i + 5], t[i + 9]), Vector3(t[i + 2], t[i + 6], t[i + 10]))


static func _place(t: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(t[i + 3], t[i + 7], t[i + 11])


## .grass file: count of each 64 m square, then 12 floats per tuft.
func build_grass(files: TileFiles) -> Node3D:
	var layer := Node3D.new()
	layer.name = "grass"
	for square in ChaletPlants.grass(files.name):
		_lay_grass(layer, square)
	var file := files.things("grass")
	if not FileAccess.file_exists(file):
		return layer
	var raw := FileAccess.get_file_as_bytes(file)
	var cursor := GRASS_CELLS * 4
	for k in GRASS_CELLS:
		var size := raw.decode_u32(k * 4) * 12 * 4
		if size > 0:
			_lay_grass(layer, Clearing.thin(raw.slice(cursor, cursor + size).to_float32_array(), 12, clearings_of(files)))
			cursor += size
	return layer


func _lay_grass(layer: Node3D, square: PackedFloat32Array) -> void:
	var tufts := _group(layer, _tuft, square, 12, grass_range + HALF_CELL)
	tufts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tufts.visible = grass_range > 0.0
	tufts.add_to_group("grass")


## The grass takes the colours of the aerial photo of its tile.
func tint_grass(layer: Node3D, tile: Node3D) -> void:
	if not tile.has_meta("grass"):
		tile.set_meta("grass", Plants.grass(tile.get_meta("photo")))
	for tufts: GeometryInstance3D in layer.get_children():
		tufts.material_override = tile.get_meta("grass")
		tufts.visibility_range_end = grass_range + HALF_CELL


## Detailed objects: a group that is too heavy is split in four, down to 128 m squares. Godot picks a simpler or finer
## version of each group from its distance (import_tile.gd), and does not draw those out of sight.
func _split_groups(layer: Node3D, mesh: ArrayMesh, buffer: PackedFloat32Array, reach: float, shadow: bool) -> void:
	var triangles := mesh.surface_get_array_index_len(0) / 3
	var groups: Array[Array] = [[buffer, 256.0]]
	while not groups.is_empty():
		var g: Array = groups.pop_back()
		var t: PackedFloat32Array = g[0]
		var side: float = g[1]
		if t.size() / FLOATS * triangles > MAX_GROUP and side >= 128.0:
			for part in _quarters(t, side):
				groups.append([part, side / 2.0])
			continue
		var objects := _group(layer, mesh, t, FLOATS, reach)
		var largest := 0.0
		for i in range(0, t.size(), FLOATS):
			largest = maxf(largest, Vector3(t[i], t[i + 4], t[i + 8]).length())
		objects.lod_bias = largest  # Godot does not know the size of each object in the group
		if not shadow:
			objects.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The objects of each square of this side.
static func _quarters(t: PackedFloat32Array, side: float) -> Array[PackedFloat32Array]:
	var cells := {}
	for i in range(0, t.size(), FLOATS):
		var c := Vector2i(floori(t[i + 3] / side), floori(t[i + 11] / side))
		if not cells.has(c):
			cells[c] = PackedFloat32Array()
		cells[c].append_array(t.slice(i, i + FLOATS))
	var found: Array[PackedFloat32Array] = []
	found.assign(cells.values())
	return found


static func _group(parent: Node3D, mesh: Mesh, buffer: PackedFloat32Array, size: int, reach: float) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = size == FLOATS
	multi.mesh = mesh
	multi.instance_count = buffer.size() / size
	multi.buffer = buffer
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.visibility_range_end = reach
	parent.add_child(instance)
	return instance


static func cells_near(p: Vector3, margin: float) -> Array:
	var first := Scenery.cell_at(p + Vector3(-margin, 0, margin))
	var last := Scenery.cell_at(p + Vector3(margin, 0, -margin))
	var cells := [first]
	if first.x != last.x:
		cells.append(Vector2i(last.x, first.y))
	if first.y != last.y:
		cells.append(Vector2i(first.x, last.y))
	if first.x != last.x and first.y != last.y:
		cells.append(last)
	return cells
