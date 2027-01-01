class_name ChaletHouse
extends Node3D
## The walls, the roof and the terrace of the chalet: a stone floor in the slope, timber above, and a front all in glass up to the
## ridge. Its origin is on the living-room floor, in the middle of the front, which looks towards +z; x goes to the right for
## someone who faces it.

const HALF := 5.6  ## half its width (m)
const DEPTH := 12.5
const EAVES := 3.2  ## height of the side walls (m)
const RIDGE := 7.1
const PITCH := (RIDGE - EAVES) / HALF
const OVERHANG := Vector3(1.35, 2.3, 1.7)  ## of the roof: at the sides, over the terrace, over the door (m)
const THICK := 0.28  ## of the roof (m)
const PLINTH := 0.85  ## stone at the foot of the walls (m)
const TRANSOM := 2.62  ## top of the sliding windows (m)
const POSTS: Array[float] = [-5.45, -2.75, 2.75, 5.45]  ## of the front (m)
const DECK := Vector2(6.6, 4.4)  ## half the width of the terrace, and how far it goes (m)
const BAND := 0.3  ## beam all around, at the level of the floor (m)
const RAIL := 1.02  ## height of the railing (m)
const DOOR := Vector2(0.9, 1.05)  ## middle and width of the door, at the back (m)
const STACK := Vector2(-3.3, -7.0)  ## the chimney (x, z)
const HONEY := Color(0.32, 0.142, 0.056)
const BROWN := Color(0.135, 0.052, 0.022)
const STONE := Color(0.36, 0.33, 0.29)
const SHINGLES := Color(0.20, 0.17, 0.15)
const LIT_PANE := Color(0.0, 0.135, 0.0)  ## always lit at night, warm, without television: see window.gdshaderinc

var smoke := ChimneySmoke.new(Vector3(STACK.x, RIDGE + 1.25, STACK.y))


static func roof_height(x: float) -> float:
	return RIDGE - absf(x) * PITCH


## depth: of the lowest ground around, under the floor (m).
func build(depth: float) -> void:
	var shapes := TexturedShapes.new()
	_add_base(shapes, depth)
	_add_walls(shapes)
	_add_front(shapes)
	for side: float in [1.0, -1.0]:
		_add_roof_side(shapes, side)
	_add_roof_timbers(shapes)
	_add_stack(shapes)
	_add_porch(shapes)
	_add_terrace(shapes, depth)
	_show(shapes.mesh(), ChaletSite.SEEN)
	_show(_fittings(), ChaletSite.SMALL)
	var panes := _show(_bay(), ChaletSite.SMALL * 2.0)
	panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)
	_build_shapes(depth)


func _show(mesh: Mesh, seen: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = seen
	add_child(node)
	return node


# ------------------------------------------------------------------ walls

## The stone floor, in the slope, with its windows towards the valley.
func _add_base(shapes: TexturedShapes, depth: float) -> void:
	shapes.box("v_stone", Vector3(-HALF, -depth - 0.5, -DEPTH), Vector3(HALF, -BAND, 0.0), STONE)
	for low: Vector3 in [Vector3(-HALF - 0.05, -BAND, -DEPTH - 0.05)]:
		shapes.box("v_wood", low, Vector3(HALF + 0.05, 0.0, 0.05), BROWN)
	for x: float in [-3.9, -1.3, 1.3]:
		_add_window(shapes, Transform3D(Basis(), Vector3(x, -1.75, 0.0)), Vector2(1.15, 1.2), false)
	# the door of the ski room
	shapes.front("v_wood", Vector2(3.3, -2.75), Vector2(4.35, -0.68), 0.05, BROWN)
	for frame_part: Array in [
		[Vector2(3.18, -2.75), Vector2(3.3, -0.56)], [Vector2(4.35, -2.75), Vector2(4.47, -0.56)], [Vector2(3.18, -0.68), Vector2(4.47, -0.56)],
	]:
		shapes.box("v_wood", Vector3(frame_part[0].x, frame_part[0].y, 0.0), Vector3(frame_part[1].x, frame_part[1].y, 0.1), HONEY)


## Stone at the foot, boards above, the gable at the back.
func _add_walls(shapes: TexturedShapes) -> void:
	for side: float in [1.0, -1.0]:
		var from := 0.0 if side > 0.0 else -DEPTH
		var to := -DEPTH - from
		var x := HALF * side
		shapes.face("v_wood", [Vector3(x, 0, from), Vector3(x, 0, to), Vector3(x, EAVES, to), Vector3(x, EAVES, from)], HONEY)
		shapes.box("v_stone", Vector3(minf(x, x + 0.1 * side), 0.0, -DEPTH - 0.1), Vector3(maxf(x, x + 0.1 * side), PLINTH, 0.0), STONE)
		shapes.box("v_stone", Vector3(minf(x, x + 0.14 * side), PLINTH, -DEPTH - 0.14), Vector3(maxf(x, x + 0.14 * side), PLINTH + 0.07, 0.04), STONE * 1.25)
		for z: float in [-DEPTH + 0.1, -8.2, -4.1]:  # the posts of the frame
			shapes.beam("v_wood", Vector3(x + 0.04 * side, PLINTH, z), Vector3(x + 0.04 * side, EAVES, z), Vector2(0.2, 0.2), BROWN)
		var turned := Basis(Vector3.UP, PI / 2 * side)
		for z: float in [-10.4, -6.2, -2.0]:
			_add_window(shapes, Transform3D(turned, Vector3(x, 1.75, z)), Vector2(1.3, 1.25) if z < -3.0 else Vector2(1.9, 1.35), z < -3.0)
	var back := -DEPTH
	shapes.face("v_wood", [
		Vector3(HALF, 0, back), Vector3(-HALF, 0, back), Vector3(-HALF, EAVES, back), Vector3(0, RIDGE, back), Vector3(HALF, EAVES, back),
	], HONEY)
	shapes.box("v_stone", Vector3(-HALF, 0.0, back - 0.1), Vector3(DOOR.x - DOOR.y / 2.0 - 0.12, PLINTH, back), STONE)
	shapes.box("v_stone", Vector3(DOOR.x + DOOR.y / 2.0 + 0.12, 0.0, back - 0.1), Vector3(HALF, PLINTH, back), STONE)
	var behind := Basis(Vector3.UP, PI)
	for place: Vector2 in [Vector2(-3.4, 1.75), Vector2(3.9, 1.75)]:
		_add_window(shapes, Transform3D(behind, Vector3(place.x, place.y, back)), Vector2(1.3, 1.25), true)
	_add_window(shapes, Transform3D(behind, Vector3(0.0, 4.7, back)), Vector2(1.5, 1.2), true)
	shapes.beam("v_wood", Vector3(-HALF, EAVES, back - 0.04), Vector3(HALF, EAVES, back - 0.04), Vector2(0.14, 0.24), BROWN)


## A window in its frame, looking towards +z of its place, with a lintel, a sill, and shutters on both sides.
static func _add_window(shapes: TexturedShapes, place: Transform3D, size: Vector2, shutters: bool) -> void:
	var x := size.x / 2.0
	var y := size.y / 2.0
	var part := func(material: String, low: Vector3, high: Vector3, colour: Color) -> void:
		for k in 5:
			var outline: PackedVector3Array = [
				[Vector3(low.x, low.y, high.z), Vector3(high.x, low.y, high.z), high, Vector3(low.x, high.y, high.z)],
				[Vector3(low.x, high.y, high.z), high, Vector3(high.x, high.y, low.z), Vector3(low.x, high.y, low.z)],
				[low, Vector3(high.x, low.y, low.z), Vector3(high.x, low.y, high.z), Vector3(low.x, low.y, high.z)],
				[Vector3(high.x, low.y, high.z), Vector3(high.x, low.y, low.z), Vector3(high.x, high.y, low.z), high],
				[low, Vector3(low.x, low.y, high.z), Vector3(low.x, high.y, high.z), Vector3(low.x, high.y, low.z)],
			][k]
			shapes.face(material, place * outline, colour)
	part.call("v_glass", Vector3(-x, -y, 0.0), Vector3(x, y, 0.015), LIT_PANE)
	for bar: Array in [[-x - 0.09, -x + 0.05], [x - 0.05, x + 0.09], [-0.04, 0.04]]:
		part.call("v_wood", Vector3(bar[0], -y, 0.0), Vector3(bar[1], y, 0.06), BROWN)
	for bar: Array in [[-y - 0.02, -y + 0.06], [y - 0.06, y + 0.02]]:
		part.call("v_wood", Vector3(-x - 0.09, bar[0], 0.0), Vector3(x + 0.09, bar[1], 0.065), BROWN)
	part.call("v_wood", Vector3(-x - 0.2, y + 0.02, 0.0), Vector3(x + 0.2, y + 0.2, 0.1), BROWN)
	part.call("v_stone", Vector3(-x - 0.15, -y - 0.1, 0.0), Vector3(x + 0.15, -y - 0.02, 0.16), STONE * 1.3)
	if shutters:
		shapes.upright = true
		for side: float in [1.0, -1.0]:
			var middle := side * (x + 0.12 + size.x / 4.0)
			part.call("v_wood", Vector3(middle - size.x / 4.0, -y, 0.12), Vector3(middle + size.x / 4.0, y, 0.16), BROWN)
		shapes.upright = false


# ------------------------------------------------------------------ the front

## The timbers that hold the glass.
func _add_front(shapes: TexturedShapes) -> void:
	for x in POSTS:
		shapes.beam("v_wood", Vector3(x, 0.0, -0.12), Vector3(x, roof_height(x) - 0.1, -0.12), Vector2(0.24, 0.26), HONEY)
	shapes.beam("v_wood", Vector3(-HALF, TRANSOM + 0.1, -0.12), Vector3(HALF, TRANSOM + 0.1, -0.12), Vector2(0.22, 0.2), HONEY)
	shapes.beam("v_wood", Vector3(0, TRANSOM + 0.2, -0.12), Vector3(0, RIDGE - 0.1, -0.12), Vector2(0.18, 0.2), HONEY)
	for side: float in [1.0, -1.0]:  # under the slopes
		shapes.beam("v_wood", Vector3(HALF * side, EAVES - 0.14, -0.12), Vector3(0, RIDGE - 0.14, -0.12), Vector2(0.24, 0.24), HONEY)
		shapes.beam("v_wood", Vector3(2.75 * side, TRANSOM + 0.3, -0.12), Vector3(0.0, 5.35, -0.12), Vector2(0.14, 0.14), HONEY)
	shapes.box("v_wood", Vector3(-HALF, 0.0, -0.22), Vector3(HALF, 0.07, -0.02), BROWN)


## The panes: one surface, seen from both sides.
static func _bay() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.BACK)
	var outline: PackedVector3Array = [
		Vector3(-HALF + 0.05, 0.05, -0.1), Vector3(HALF - 0.05, 0.05, -0.1), Vector3(HALF - 0.05, EAVES, -0.1), Vector3(0, RIDGE, -0.1),
		Vector3(-HALF + 0.05, EAVES, -0.1)]
	for k in range(1, outline.size() - 1):
		for corner: int in [0, k + 1, k]:
			surface.add_vertex(outline[corner])
	var mesh := surface.commit()
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://shaders/bay_window.gdshader")
	mesh.surface_set_material(0, glass)
	return mesh


# ------------------------------------------------------------------ the roof

func _add_roof_side(shapes: TexturedShapes, side: float) -> void:
	var edge := (HALF + OVERHANG.x) * side
	var low := roof_height(edge)
	var front := OVERHANG.y
	var back := -DEPTH - OVERHANG.z
	var thick := Vector3(0, THICK, 0)
	var ends: Array[Vector3] = [Vector3(edge, low, front), Vector3(edge, low, back), Vector3(0, RIDGE, back), Vector3(0, RIDGE, front)]
	if side < 0.0:
		ends = [ends[1], ends[0], ends[3], ends[2]]
	shapes.face("v_shingle", ends.map(func(p: Vector3) -> Vector3: return p + thick), SHINGLES)
	shapes.face("v_wood", [ends[3], ends[2], ends[1], ends[0]], HONEY * 0.9)
	for k in 4:  # its edges
		if k != 2:
			var next := (k + 1) % 4
			shapes.lay("v_wood", [ends[k], ends[next], ends[next] + thick, ends[k] + thick], BROWN, (ends[next] - ends[k]).normalized())


## Purlins that stick out over the terrace and the door, and the braces under them.
func _add_roof_timbers(shapes: TexturedShapes) -> void:
	for x: float in [-5.6, -2.9, 0.0, 2.9, 5.6]:
		var y := roof_height(x) - 0.13
		shapes.beam("v_wood", Vector3(x, y, -0.3), Vector3(x, y, OVERHANG.y - 0.15), Vector2(0.2, 0.26), BROWN)
		shapes.beam("v_wood", Vector3(x, y, -DEPTH + 0.1), Vector3(x, y, -DEPTH - OVERHANG.z + 0.15), Vector2(0.2, 0.26), BROWN)
		if x != 0.0:
			shapes.beam("v_wood", Vector3(x, y - 1.15, 0.0), Vector3(x, y - 0.1, 1.25), Vector2(0.13, 0.15), BROWN)
	for side: float in [1.0, -1.0]:  # the ends of the rafters, along the eaves
		for k in 15:
			var z := 1.9 - k * 1.13
			var x := (HALF - 0.1) * side
			var far := (HALF + OVERHANG.x - 0.12) * side
			shapes.beam("v_wood", Vector3(x, roof_height(x) - 0.08, z), Vector3(far, roof_height(far) - 0.08, z), Vector2(0.1, 0.15), BROWN)
	var top := RIDGE + THICK + 0.01
	shapes.beam("v_wood", Vector3(0, top, OVERHANG.y + 0.03), Vector3(0, top, -DEPTH - OVERHANG.z - 0.03), Vector2(0.34, 0.08), BROWN)


func _add_stack(shapes: TexturedShapes) -> void:
	var middle := Vector3(STACK.x, 0, STACK.y)
	var low := roof_height(STACK.x) - 0.3
	shapes.box("v_stone", middle + Vector3(-0.5, low, -0.45), middle + Vector3(0.5, RIDGE + 0.85, 0.45), STONE)
	shapes.box("v_stone", middle + Vector3(-0.57, RIDGE + 0.7, -0.52), middle + Vector3(0.57, RIDGE + 0.85, 0.52), STONE * 1.2)
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.37, 0.37]:
			shapes.box("v_stone", middle + Vector3(x - 0.07, RIDGE + 0.85, z - 0.07), middle + Vector3(x + 0.07, RIDGE + 1.15, z + 0.07), STONE)
	shapes.box("v_stone", middle + Vector3(-0.62, RIDGE + 1.15, -0.57), middle + Vector3(0.62, RIDGE + 1.23, 0.57), STONE * 1.1)


# ------------------------------------------------------------------ the door, towards the court

func _add_porch(shapes: TexturedShapes) -> void:
	var z := -DEPTH
	var x := DOOR.x
	var half := DOOR.y / 2.0
	shapes.upright = true
	var leaf := z - 0.03
	shapes.face("v_wood", [Vector3(x + half, 0.05, leaf), Vector3(x - half, 0.05, leaf), Vector3(x - half, 2.1, leaf), Vector3(x + half, 2.1, leaf)], BROWN * 1.5)
	shapes.upright = false
	for side: float in [1.0, -1.0]:
		shapes.beam("v_wood", Vector3(x + side * (half + 0.06), 0, z - 0.05), Vector3(x + side * (half + 0.06), 2.2, z - 0.05), Vector2(0.14, 0.14), BROWN)
		# the two posts and the little roof
		var post := x + side * 1.25
		shapes.beam("v_wood", Vector3(post, -0.2, z - 1.45), Vector3(post, 2.35, z - 1.45), Vector2(0.18, 0.18), HONEY)
		shapes.beam("v_wood", Vector3(post, 2.35, z), Vector3(post, 2.35, z - 1.7), Vector2(0.16, 0.18), HONEY)
		var edge := x + side * 1.65
		var ends: Array[Vector3] = [Vector3(edge, 2.35, z - 1.85), Vector3(edge, 2.35, z), Vector3(x, 3.1, z), Vector3(x, 3.1, z - 1.85)]
		if side > 0.0:
			ends.reverse()
		shapes.face("v_shingle", ends.map(func(p: Vector3) -> Vector3: return p + Vector3(0, 0.12, 0)), SHINGLES)
		shapes.face("v_wood", [ends[3], ends[2], ends[1], ends[0]], HONEY)
		shapes.beam("v_wood", Vector3(edge, 2.42, z - 1.86), Vector3(x, 3.17, z - 1.86), Vector2(0.06, 0.16), BROWN)
	shapes.beam("v_wood", Vector3(x - half - 0.15, 2.17, z - 0.05), Vector3(x + half + 0.15, 2.17, z - 0.05), Vector2(0.14, 0.14), BROWN)
	shapes.beam("v_wood", Vector3(x - 1.35, 2.38, z - 1.45), Vector3(x + 1.35, 2.38, z - 1.45), Vector2(0.16, 0.18), HONEY)
	shapes.box("v_stone", Vector3(x - 1.5, -0.5, z - 1.7), Vector3(x + 1.5, 0.0, z), STONE * 1.2)


# ------------------------------------------------------------------ the terrace

func _add_terrace(shapes: TexturedShapes, depth: float) -> void:
	var far := DECK.y
	shapes.lay("v_wood", [
		Vector3(-DECK.x, -0.06, far), Vector3(DECK.x, -0.06, far), Vector3(DECK.x, -0.06, 0), Vector3(-DECK.x, -0.06, 0),
	], Color(0.27, 0.16, 0.09), Vector3.RIGHT)
	shapes.lay("v_wood", [Vector3(-DECK.x, -0.12, 0), Vector3(DECK.x, -0.12, 0), Vector3(DECK.x, -0.12, far), Vector3(-DECK.x, -0.12, far)], BROWN, Vector3.RIGHT)
	for edge: Array in [
		[Vector3(-DECK.x, -0.2, far), Vector3(DECK.x, -0.2, far)], [Vector3(-DECK.x, -0.2, 0), Vector3(-DECK.x, -0.2, far)],
		[Vector3(DECK.x, -0.2, 0), Vector3(DECK.x, -0.2, far)],
	]:
		shapes.beam("v_wood", edge[0], edge[1], Vector2(0.12, 0.3), BROWN)
	for k in 7:
		var x := -5.4 + k * 1.8
		shapes.beam("v_wood", Vector3(x, -0.25, 0), Vector3(x, -0.25, far - 0.1), Vector2(0.12, 0.22), BROWN)
	for x: float in [-5.6, -1.9, 1.9, 5.6]:
		shapes.box("v_stone", Vector3(x - 0.3, -depth - 0.5, far - 0.95), Vector3(x + 0.3, -depth + 1.1, far - 0.35), STONE)
		shapes.beam("v_wood", Vector3(x, -depth + 1.1, far - 0.65), Vector3(x, -0.36, far - 0.65), Vector2(0.22, 0.22), BROWN)
		for side: float in [1.0, -1.0]:
			shapes.beam("v_wood", Vector3(x, -1.35, far - 0.65), Vector3(x + side * 0.95, -0.4, far - 0.65), Vector2(0.12, 0.13), BROWN)
	shapes.beam("v_wood", Vector3(-DECK.x, -0.45, far - 0.65), Vector3(DECK.x, -0.45, far - 0.65), Vector2(0.18, 0.2), BROWN)
	for post in _railing_posts():
		shapes.beam("v_wood", post + Vector3(0, -0.3, 0), post + Vector3(0, RAIL, 0), Vector2(0.1, 0.1), HONEY)
	for run in _railing():
		shapes.beam("v_wood", run[0] + Vector3(0, RAIL + 0.03, 0), run[1] + Vector3(0, RAIL + 0.03, 0), Vector2(0.15, 0.06), HONEY)


## Its three sides, from the house and back to it.
static func _railing() -> Array[PackedVector3Array]:
	var x := DECK.x - 0.08
	var z := DECK.y - 0.08
	return [
		PackedVector3Array([Vector3(-x, 0, 0.05), Vector3(-x, 0, z)]), PackedVector3Array([Vector3(-x, 0, z), Vector3(x, 0, z)]),
		PackedVector3Array([Vector3(x, 0, z), Vector3(x, 0, 0.05)])]


static func _railing_posts() -> PackedVector3Array:
	var posts := PackedVector3Array()
	for run in _railing():
		var count := roundi(run[0].distance_to(run[1]) / 2.2)
		for k in count:
			posts.append(run[0].lerp(run[1], float(k) / count))
	posts.append(_railing()[2][1])
	return posts


## What is painted: the cables of the railing, the handle of the door, the lanterns.
static func _fittings() -> ArrayMesh:
	var shapes := PaintedShapes.new()
	shapes.steel()
	for run in _railing():
		for k in 7:
			var up := Vector3(0, 0.1 + k * 0.125, 0)
			shapes.tube(run[0] + up, run[1] + up, 0.006, 0.006, 4)
	shapes.use(PaintedShapes.DARK, 0.4, 0.4).box(Vector3(DOOR.x - 0.4, 1.05, -DEPTH - 0.08), Vector3(0.04, 0.24, 0.05))
	for side: float in [-1.0, 1.0]:  # gutters
		var x := side * (HALF + OVERHANG.x + 0.05)
		var height := roof_height(x) + 0.12
		shapes.use(Color(0.12, 0.07, 0.045), 0.5, 0.45).tube(Vector3(x, height, OVERHANG.y), Vector3(x, height, -DEPTH - OVERHANG.z), 0.07, 0.07, 8)
	return shapes.mesh(ChaletRooms.paint())


# ------------------------------------------------------------------ what stops the cars, and the microlight

func _build_shapes(depth: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Car.GROUND_LAYER
	body.collision_mask = 0
	add_child(body)
	for part: Array in [
		[Vector3(-HALF, -depth - 0.5, -DEPTH), Vector3(HALF, EAVES, 0.0)], [Vector3(-DECK.x, -0.6, 0.0), Vector3(DECK.x, -0.06, DECK.y)],
		[Vector3(-DECK.x, -0.06, DECK.y - 0.15), Vector3(DECK.x, RAIL, DECK.y)], [Vector3(DOOR.x - 1.5, -0.5, -DEPTH - 1.7), Vector3(DOOR.x + 1.5, 0.0, -DEPTH)],
		[Vector3(-5.9, -depth - 0.5, DECK.y - 0.95), Vector3(5.9, -0.5, DECK.y - 0.35)],
	]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[1] - part[0]
		shape.position = (part[0] + part[1]) / 2.0
		body.add_child(shape)
	var roof := CollisionShape3D.new()
	roof.shape = ConvexPolygonShape3D.new()
	var edge := HALF + OVERHANG.x
	var outline := PackedVector3Array()
	for z: float in [OVERHANG.y, -DEPTH - OVERHANG.z]:
		outline.append_array([Vector3(-edge, roof_height(edge), z), Vector3(edge, roof_height(edge), z), Vector3(0, RIDGE + THICK, z)])
	roof.shape.points = outline
	body.add_child(roof)
