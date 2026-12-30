class_name SnowGuns
extends MultiMeshInstance3D
## The snow guns along the runs, each where OpenStreetMap has it: a fan on a mast, turned towards the run.

const SEEN := 1600.0  ## from this far (m)
const YELLOW := Color(0.72, 0.42, 0.02)


## Each one: x, y, z in the game, angle around the vertical.
func build(places: Array) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _gun()
	multimesh.instance_count = places.size()
	for k in places.size():
		var at: Array = places[k]
		multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, at[3]), Vector3(at[0], at[1], at[2])))


static func _gun() -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/lift.gdshader")
	material.set_shader_parameter("seen", SEEN)
	var shapes := PaintedShapes.new()
	shapes.steel().tube(Vector3(0, -1.0, 0), Vector3(0, 2.9, 0), 0.11, 0.09, 7)
	shapes.box(Vector3(0, 0.55, 0.16), Vector3(0.42, 0.8, 0.24))  # the box of the water and of the electricity
	shapes.rod([Vector3(-0.42, 3.35, 0), Vector3(-0.42, 2.9, 0), Vector3(0.42, 2.9, 0), Vector3(0.42, 3.35, 0)], 0.04, 4)
	var tilt := Vector3(0, 0.42, 0.9).normalized()
	var centre := Vector3(0, 3.35, 0)
	shapes.use(YELLOW, 0.0, 0.45).tube(centre - tilt * 0.62, centre + tilt * 0.62, 0.4, 0.36, 12)
	shapes.use(PaintedShapes.DARK).tube(centre + tilt * 0.6, centre + tilt * 0.63, 0.35, 0.0, 12)
	shapes.tube(centre - tilt * 0.63, centre - tilt * 0.6, 0.0, 0.39, 12)
	return shapes.mesh(material)
