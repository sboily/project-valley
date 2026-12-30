extends RefCounted
## The outside of a car, to check that what is added to it lies on it: number plates, lamps.

var _shapes: Array[Array] = []  ## the visible parts, as [triangles, place in the car]


func _init(body: Node3D) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var only_shadow := part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if not part.mesh or not part.is_visible_in_tree() or part.name == "Plates" or only_shadow or part.material_override:
			continue
		var triangles := part.mesh.generate_triangle_mesh()
		if triangles:
			_shapes.append([triangles, body.global_transform.affine_inverse() * part.global_transform])


## Distance to the bodywork from a point of the car, in this direction (m); INF if there is nothing there.
func distance(from: Vector3, way: Vector3) -> float:
	var nearest := INF
	for shape in _shapes:
		var inside: Transform3D = (shape[1] as Transform3D).affine_inverse()
		var hit: Dictionary = shape[0].intersect_ray(inside * from, (inside.basis * way).normalized())
		if hit:
			nearest = minf(nearest, ((shape[1] as Transform3D) * (hit.position as Vector3)).distance_to(from))
	return nearest
