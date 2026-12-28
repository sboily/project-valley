class_name WheelMesh
extends RefCounted
## Tyre and rim edge of the Car Concept, properly round: those of the original model have visible facets.

const SIDES := 96
const RIM := Vector2(0.118, 0.291)  ## middle of the rim edge: offset from the centre of the wheel, radius (m)


static func tyre() -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/tyre.gdshader")
	return _instance(_revolve(_tyre_profile(), false), material)


## side: 1 on the left of the car, -1 on the right.
static func rim_edge(side: float) -> MeshInstance3D:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.6, 0.61, 0.63)
	metal.metallic = 0.95
	metal.roughness = 0.22
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _instance(_revolve(_rim_profile(side), side > 0.0), Materials.relight(metal))


static func _instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance


## Tyre section: (sideways offset, radius), from the inner bead to the outer bead.
static func _tyre_profile() -> PackedVector2Array:
	var profile := PackedVector2Array([
		Vector2(-0.112, 0.288), Vector2(-0.131, 0.305), Vector2(-0.141, 0.326), Vector2(-0.142, 0.346),
		Vector2(-0.137, 0.363), Vector2(-0.126, 0.376), Vector2(-0.108, 0.3825), Vector2(-0.06, 0.3848)])
	for i in range(profile.size() - 1, -1, -1):
		profile.append(Vector2(-profile[i].x, profile[i].y))
	return profile


static func _rim_profile(side: float) -> PackedVector2Array:
	var profile := PackedVector2Array()
	for i in 9:
		var angle := PI * i / 8.0
		profile.append(Vector2(side * (RIM.x + 0.014 * sin(angle)), RIM.y - 0.010 * cos(angle)))
	if side > 0.0:
		profile.reverse()
	return profile


## Surface of revolution around the axis of the wheel, with smooth normals. flipped: the profile is described the other
## way round, its normals and faces must be turned over.
static func _revolve(profile: PackedVector2Array, flipped: bool) -> Mesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var faces := PackedInt32Array()
	var count := profile.size()
	for i in SIDES + 1:
		var angle := TAU * i / SIDES
		var outwards := Vector3(0, cos(angle), sin(angle))
		for k in count:
			var tangent := profile[mini(k + 1, count - 1)] - profile[maxi(k - 1, 0)]
			vertices.append(outwards * profile[k].y + Vector3.RIGHT * profile[k].x)
			normals.append((outwards * tangent.x - Vector3.RIGHT * tangent.y).normalized() * (-1.0 if flipped else 1.0))
			uv.append(Vector2(float(i) / SIDES, profile[k].x))
			if i < SIDES and k < count - 1:
				var q := i * count + k
				faces.append_array([q, q + count, q + 1, q + 1, q + count, q + count + 1] if flipped else [q, q + 1, q + count, q + 1, q + count + 1, q + count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
