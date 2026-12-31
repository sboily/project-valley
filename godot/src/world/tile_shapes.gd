@tool
class_name TileShapes
## A copy of the triangles of a tile, for the code that moves or replaces some of them while the tile is dressed.
##
## Asking the graphics card for them (surface_get_arrays(), get_faces()) stops everything until it has finished the picture
## under way: one picture lost, in the middle of a drive. They are therefore read here, from a file that import_tile.gd
## writes next to the tile. Without that file (older scenery), the graphics card is asked after all.

const KINDS: Array[String] = ["road_marking", "signs", "guardrails", "streets", "road"]  ## end of the names of the pieces kept
const CITY := 1800  ## the buildings too in the tiles before this column, from Grenoble to Vizille, whose fronts the game completes
## Tiles whose terrain or pavements the game reshapes.
const GROUNDS: Array[String] = [
	"1780_12601", "1782_12606", "1782_12607", "1783_12606", "1783_12607", "1788_12590", "1788_12591", "1789_12590", "1789_12591"]
const COPY := "shapes"  ## name under which a mesh carries its copy while the tile is dressed

static var asked := 0  ## times the graphics card had to be asked, for the tests


## tile: as Godot has just imported it.
static func save(tile: Node, file: String) -> void:
	var kept := {}
	for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		if _is_kept(piece.name):
			kept[String(piece.name)] = range(piece.mesh.get_surface_count()).map(func(s: int) -> Array: return piece.mesh.surface_get_arrays(s))
	if kept.is_empty():
		DirAccess.remove_absolute(file)
		return
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var raw := var_to_bytes(kept)
	var out := FileAccess.open(file, FileAccess.WRITE)
	out.store_32(raw.size())
	out.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))


## name: "1928_12556_road_marking".
static func _is_kept(name: String) -> bool:
	var parts := name.split("_", true, 2)
	if parts.size() < 3:
		return false
	match parts[2]:
		"buildings":
			return int(parts[0]) < CITY
		"terrain", "pavements":
			return "_".join(parts.slice(0, 2)) in GROUNDS
	return parts[2] in KINDS


## Gives each mesh its copy, until release().
static func attach(tile: Node, file: String) -> void:
	if not FileAccess.file_exists(file):
		return
	var raw := FileAccess.get_file_as_bytes(file)
	var kept: Dictionary = bytes_to_var(raw.slice(4).decompress(raw.decode_u32(0), FileAccess.COMPRESSION_ZSTD))
	for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		if kept.has(String(piece.name)):
			piece.mesh.set_meta(COPY, kept[String(piece.name)])


static func release(tile: Node) -> void:
	for piece: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh and piece.mesh.has_meta(COPY):
			piece.mesh.remove_meta(COPY)


## What mesh.surface_get_arrays(surface) would return.
static func arrays(mesh: ArrayMesh, surface: int) -> Array:
	if mesh.has_meta(COPY):
		return mesh.get_meta(COPY)[surface].duplicate()
	asked += 1
	return mesh.surface_get_arrays(surface)


## What mesh.get_faces() would return.
static func faces(mesh: ArrayMesh) -> PackedVector3Array:
	var found := PackedVector3Array()
	for s in mesh.get_surface_count():
		var shape := arrays(mesh, s)
		var corners: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
		for i: int in shape[Mesh.ARRAY_INDEX]:
			found.append(corners[i])
	return found


## Adds a surface to a mesh that replaces another one, and to its copy.
static func add_surface(mesh: ArrayMesh, shape: Array, name: String, material: Material) -> void:
	var s := mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape)
	mesh.surface_set_name(s, name)
	mesh.surface_set_material(s, material)
	mesh.set_meta(COPY, mesh.get_meta(COPY, []) + [shape])
