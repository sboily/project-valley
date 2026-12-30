class_name Skiers
## Those who ski, and some snowboarders. The graphics card moves them (see skier.gdshader): each one goes down a route
## again and again, in turns, at their own speed.

const SPACING: Array[float] = [24.0, 26.0, 30.0, 70.0]  ## between two of them on a crowded day, by level of the run (m)
const SPEEDS: Array[float] = [5.0, 8.0, 10.5, 10.0]  ## m/s
const NORDIC_SPACING := 110.0
const NORDIC_SPEED := 3.8
const PACES := Vector2(0.75, 1.3)  ## from the slowest to the fastest, as shares of the usual speed
const DETAILED := 260.0  ## a simpler shape is enough further away (m)
const SEEN := 3800.0  ## from this far (m)
const JACKET := 0.4  ## numbers of the colours that the shader chooses
const TROUSERS := 0.6
const HELMET := 0.8
const ARMS := 1  ## limbs: this one and its opposite; the shader swings them on cross-country skis
const LEGS := 2
const SKIS := 5  ## not on a snowboard
const BOARD := 6  ## only there


static func look(near: bool, borders: Texture2D, pace: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/skier.gdshader")
	material.set_shader_parameter("borders", borders)
	material.set_shader_parameter("pace", pace)
	material.set_shader_parameter("furthest", DETAILED if near else SEEN)
	return material


## Whether some of them are close enough to a player for the detailed shapes, which cost ten times more.
static func bring_near(group: Node3D, near: bool) -> void:
	(group.get_child(0) as MultiMeshInstance3D).visible = near
	(group.get_child(1) as MultiMeshInstance3D).set_instance_shader_parameter("nearest", DETAILED if near else 0.0)


## Everyone on a route: the detailed shapes, then the simple ones. looks: of the first, and of the others.
static func crowd(route: SkiRoute, looks: Array[ShaderMaterial], bounds: AABB, rank: int) -> Node3D:
	var nordic := route.kind == SkiRoute.NORDIC
	var level := route.usual_level()
	var number := maxi(1, roundi(route.length() / (NORDIC_SPACING if nordic else SPACING[level])))
	var speed := NORDIC_SPEED if nordic else SPEEDS[level]
	var random := RandomNumberGenerator.new()
	random.seed = 1000 + rank
	var group := Node3D.new()
	var shared: MultiMesh
	for near: bool in [true, false]:
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.use_custom_data = true
		node.multimesh.mesh = _detailed(looks[0]) if near else _simple(looks[1])
		node.multimesh.instance_count = number
		for k in number:
			node.multimesh.set_instance_transform(k, Transform3D())
			node.multimesh.set_instance_custom_data(k, shared.get_instance_custom_data(k) if shared else Color(
				random.randf(), speed * random.randf_range(PACES.x, PACES.y), random.randf(), random.randf()))
		shared = node.multimesh
		node.set_instance_shader_parameter("first", route.first)
		node.set_instance_shader_parameter("points", route.left.size())
		node.set_instance_shader_parameter("stride", 1.0 if nordic else 0.0)
		node.custom_aabb = bounds.grow(4.0)
		if not near:
			node.visibility_range_end = SEEN + bounds.size.length() / 2.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(node)
	bring_near(group, false)
	return group


## Feet at the origin, looking towards +z, knees bent.
static func _detailed(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	for side: float in [-1.0, 1.0]:
		var knee := Vector3(side * 0.15, 0.54, 0.17)
		var hip := Vector3(side * 0.1, 0.88, -0.08)
		var leg := int(side) * LEGS
		shapes.limb(leg, hip.y).painted(TROUSERS, 0.8)
		shapes.tube(Vector3(side * 0.14, 0.24, 0.02), knee, 0.085, 0.09, 7)
		shapes.tube(knee, hip, 0.09, 0.125, 7)
		shapes.use(PaintedShapes.DARK, 0.0, 0.4).box(Vector3(side * 0.14, 0.19, 0.04), Vector3(0.12, 0.28, 0.29))
		shapes.limb(SKIS)
		shapes.painted(HELMET, 0.3).box(Vector3(side * 0.14, 0.035, 0.08), Vector3(0.085, 0.03, 1.55))
		shapes.box(Vector3(side * 0.14, 0.085, 0.92), Vector3(0.08, 0.025, 0.2), Basis(Vector3.RIGHT, -0.5))
		var shoulder := Vector3(side * 0.2, 1.33, 0.1)
		var elbow := Vector3(side * 0.32, 1.1, 0.2)
		var hand := Vector3(side * 0.28, 1.04, 0.46)
		shapes.limb(int(side) * ARMS, shoulder.y).painted(JACKET, 0.8)
		shapes.tube(shoulder, elbow, 0.075, 0.065, 6)
		shapes.tube(elbow, hand, 0.065, 0.05, 6)
		shapes.use(PaintedShapes.DARK, 0.0, 0.8).box(hand, Vector3(0.09, 0.11, 0.12))
		shapes.steel().tube(hand + Vector3(0, 0.08, 0.02), Vector3(side * 0.42, 0.3, -0.12), 0.011, 0.009, 4)
	shapes.limb().painted(JACKET, 0.8)
	shapes.egg(Vector3(0, 0.93, -0.07), Vector3(0.36, 0.34, 0.3), 7, 4)
	shapes.tube(Vector3(0, 0.9, -0.07), Vector3(0, 1.3, 0.1), 0.17, 0.2, 7)
	shapes.egg(Vector3(0, 1.32, 0.1), Vector3(0.46, 0.26, 0.3), 7, 4)
	shapes.use(Color(0.42, 0.24, 0.17), 0.0, 0.6).egg(Vector3(0, 1.54, 0.2), Vector3(0.17, 0.24, 0.2), 6, 4)
	shapes.painted(HELMET, 0.25).egg(Vector3(0, 1.61, 0.17), Vector3(0.25, 0.23, 0.29), 8, 5)
	shapes.use(PaintedShapes.GLASS, 0.0, 0.1).box(Vector3(0, 1.57, 0.29), Vector3(0.18, 0.08, 0.05))
	_board(shapes)
	return shapes.mesh(material)


## A few triangles: from this far, a skier is ten pixels tall at most.
static func _simple(material: Material) -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.painted(TROUSERS, 0.8).tube(Vector3(0, 0.05, 0.05), Vector3(0, 0.92, -0.05), 0.14, 0.17, 4)
	shapes.painted(JACKET, 0.8).tube(Vector3(0, 0.86, -0.06), Vector3(0, 1.42, 0.12), 0.24, 0.27, 5)
	shapes.painted(HELMET, 0.3).box(Vector3(0, 1.58, 0.17), Vector3(0.24, 0.26, 0.27))
	shapes.limb(SKIS).use(PaintedShapes.DARK).box(Vector3(0, 0.04, 0.08), Vector3(0.34, 0.04, 1.6))
	_board(shapes)
	return shapes.mesh(material)


static func _board(shapes: PaintedShapes) -> void:
	shapes.limb(BOARD).painted(HELMET, 0.3).box(Vector3(0, 0.05, 0), Vector3(0.27, 0.03, 1.45))
