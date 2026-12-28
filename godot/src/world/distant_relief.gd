class_name DistantRelief
extends Node3D
## The mountains of the whole region, always there: a simplified version of each tile, shown while the detailed tile is
## not, and what lies beyond the map.

var _simplified: Dictionary[String, MeshInstance3D] = {}  ## by name of tile
var _beyond: Array[MeshInstance3D] = []


func _init() -> void:
	_beyond = _add("res://assets/scenery/far.gltf")
	for part in _add("res://assets/scenery/lod.gltf"):
		_simplified[String(part.name).trim_prefix("lod_")] = part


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
	var parts := _beyond
	if tile_name != "":
		parts = [_simplified[tile_name]]
	var height := -INF
	for part in parts:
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
