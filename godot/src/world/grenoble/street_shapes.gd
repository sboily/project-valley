class_name StreetShapes
## Shared rounded masonry for the edges that catch sunlight. The radius is a fraction of each dimension.

const STEPS := 4


static func slab(radius: float, material: Material, hollow := false) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for corner in 4:
		var centre := Vector2(1 if corner in [0, 3] else -1, 1 if corner < 2 else -1) * (0.5 - radius)
		for j in STEPS + 1:
			var angle := (corner + float(j) / STEPS) * PI * 0.5
			var n := Vector3(cos(angle), 0.0, sin(angle))
			var p := Vector3(centre.x, 0, centre.y) + n * radius
			# Separate cap and side vertices share positions but have different normals.
			for up in [-1, 1]:
				for face in 2:
					vertices.append(p + Vector3.UP * 0.5 * up)
					normals.append(n if face == 0 else Vector3.UP * up)
					uv.append(Vector2(p.x, p.z if face == 1 else up * -0.5) + Vector2(0.5, 0.5))
	var count := vertices.size()
	for i in range(0, count, 4):
		var next := (i + 4) % count
		indices.append_array(PackedInt32Array([i, next, i + 2, next, next + 2, i + 2]))
		if hollow:
			# The handrail and its panel follow the outside of the balcony, leaving the inside open.
			var inner := vertices.size()
			for k: int in [i, i + 2, next, next + 2]:
				vertices.append(vertices[k] * Vector3(0.94, 1, 0.88))
				normals.append(-normals[k])
				uv.append(uv[k])
			indices.append_array(PackedInt32Array([
				inner, inner + 1, inner + 2, inner + 1, inner + 3, inner + 2,
				i + 3, next + 3, inner + 1, inner + 1, next + 3, inner + 3,
				i + 1, inner, next + 1, inner, inner + 2, next + 1]))
		elif i > 0 and next != 0:
			indices.append_array(PackedInt32Array([3, i + 3, next + 3, 1, next + 1, i + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	shape.surface_set_material(0, material)
	return shape
