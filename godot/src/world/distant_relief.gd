class_name DistantRelief
extends Node3D
## The mountains of the whole region, always there: a simplified version of each tile, shown while the detailed tile is
## not, and what lies beyond the map.

var _simplified: Dictionary[String, MeshInstance3D] = {}  ## by name of tile
var _beyond: Dictionary[String, MeshInstance3D] = {}  ## by name of piece


func _init() -> void:
	lay_over(TileFiles.ROUTE)


## Adds what this folder holds, instead of the pieces of the same name.
func lay_over(folder: String) -> void:
	_replace(_beyond, _add(folder + "scenery/far.gltf"), "far_")
	_replace(_simplified, _add(folder + "scenery/lod.gltf"), "lod_")


static func _replace(known: Dictionary[String, MeshInstance3D], parts: Array[MeshInstance3D], prefix: String) -> void:
	for part in parts:
		var piece := String(part.name).trim_prefix(prefix)
		if known.has(piece):
			part.visible = known[piece].visible
			known[piece].queue_free()
		known[piece] = part


func _add(file: String) -> Array[MeshInstance3D]:
	var scene: Node = (load(file) as PackedScene).instantiate()
	add_child(scene)
	var parts: Array[MeshInstance3D] = []
	parts.assign(scene.get_children())
	for part in parts:
		part.mesh.surface_set_material(0, Materials.distant((part.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture))
	return parts


func show_tile(tile_name: String, yes: bool) -> void:
	_simplified[tile_name].visible = yes


## Height of the relief at a place: in a tile, or beyond the map if its name is empty. -INF where there is none.
func height_at(place: Vector3, tile_name: String) -> float:
	var parts := _beyond.values()
	if tile_name != "":
		parts = [_simplified[tile_name]]
	var height := -INF
	for part: MeshInstance3D in parts:
		var box := part.mesh.get_aabb()
		var inside := place - part.position
		if inside.x < box.position.x or inside.z < box.position.z or inside.x > box.end.x or inside.z > box.end.z:
			continue
		if not part.has_meta("triangles"):
			part.set_meta("triangles", part.mesh.generate_triangle_mesh())
		var hit: Dictionary = (part.get_meta("triangles") as TriangleMesh).intersect_ray(Vector3(inside.x, 9000.0, inside.z), Vector3.DOWN)
		if not hit.is_empty():
			height = maxf(height, hit.position.y + part.position.y)
	return height
