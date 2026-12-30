class_name RunPoles
## The poles that mark the edges of the ski runs, in the colour of their level; on the right side going down, the top is
## orange, as in the whole of France.

const EVERY := 5  ## points of the route, 30 m
const SEEN := 700.0  ## from this far (m)
const HEIGHT := 1.9  ## above the snow (m)
const RADIUS := 0.03
const COLOURS: Array[Color] = [Color("127a3a"), Color("1554b0"), Color("c0181c"), Color("17181a")]
const ORANGE := Color("f06a10")
const INSIDE := 0.03  ## share of the width of the run


static func along(route: SkiRoute, bounds: AABB) -> MultiMeshInstance3D:
	var places: Array[Transform3D] = []
	var colours: Array[Color] = []
	if route.kind != SkiRoute.NORDIC:
		for k in range(0, route.left.size(), EVERY):
			if route.groomed[k] != 1:
				continue
			for share: float in [INSIDE, 1.0 - INSIDE]:
				var on_the_right := share > 0.5
				places.append(Transform3D(Basis(), route.place(k * route.pace, share)))
				colours.append(Color(COLOURS[route.levels[k]].srgb_to_linear(), 1.0 if on_the_right else 0.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = _pole()
	node.multimesh.instance_count = places.size()
	for k in places.size():
		node.multimesh.set_instance_transform(k, places[k])
		node.multimesh.set_instance_custom_data(k, colours[k])
	node.custom_aabb = bounds.grow(3.0)
	node.visibility_range_end = SEEN + bounds.size.length() / 2.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static var _mesh: ArrayMesh


static func _pole() -> ArrayMesh:
	if _mesh == null:
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/run_pole.gdshader")
		material.set_shader_parameter("orange", ORANGE)
		var shapes := PaintedShapes.new()
		shapes.tube(Vector3(0, -0.6, 0), Vector3(0, HEIGHT, 0), RADIUS, RADIUS, 5)
		_mesh = shapes.mesh(material)
	return _mesh
