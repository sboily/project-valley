class_name RoadPaint
## Older scenery packs sampled the solid and dashed stretches independently. Their
## end sections are one sample (3 m) apart. Close only transitions between styles,
## not streets, parallel lines, crossing bands or gaps between two equal strokes.


static func join_styles(part: MeshInstance3D) -> void:
	var mesh: ArrayMesh = part.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_name(0) != "paint":
		return
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var starts := {}
	var ends := {}
	# One cross section per triangle. U runs across the stripe, V along it.
	for j in range(0, indices.size(), 3):
		var a := indices[j]
		if colours[a].r < 0.11 or colours[a].r > 0.17 or colours[a].g > 0.01 and colours[a].g < 0.14:
			continue
		var b := indices[j + 1]
		var c := indices[j + 2]
		if uv[a].y == uv[c].y:
			var tmp := b
			b = c
			c = tmp
		elif uv[b].y == uv[c].y:
			var tmp := a
			a = c
			c = tmp
		if uv[a].y != uv[b].y or uv[a].x * uv[b].x >= 0:
			continue
		var edge := Vector3i(a, b, c) if uv[a].x < 0 else Vector3i(b, a, c)
		var side := starts if uv[a].y < uv[c].y else ends
		side[v[edge.x]] = edge
	# Only unmatched ends can be transitions. Most tiles have none.
	for p: Vector3 in starts.keys():
		if ends.erase(p):
			starts.erase(p)
	var changed := false
	for p: Vector3 in ends:
		var a: Vector3i = ends[p]
		for q: Vector3 in starts:
			var distance := p.distance_squared_to(q)
			if distance < 7.0 or distance > 11.4:
				continue
			var b: Vector3i = starts[q]
			var first := colours[a.x]
			var next := colours[b.x]
			if first.r != next.r or first.b == next.b:
				continue
			var direction := p.direction_to(q)
			if direction.dot(v[a.z].direction_to(p)) < 0.96 or direction.dot(q.direction_to(v[b.z])) < 0.96:
				continue
			# Extend the solid stripe, or the closely spaced warning dashes. Advance
			# both texture coordinates by the same amount to preserve their cadence.
			var src := a if first.b < next.b else b
			var dest := b if first.b < next.b else a
			var advance := sqrt(distance) * (1 if first.b < next.b else -1)
			v[src.x] = v[dest.x]
			v[src.y] = v[dest.y]
			uv[src.x].y += advance
			uv[src.y].y += advance
			changed = true
			break
	if changed:
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_TEX_UV] = uv
		RoadCrossings.replace_surface(part, arrays)
