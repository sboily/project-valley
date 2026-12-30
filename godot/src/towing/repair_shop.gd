class_name RepairShop
extends Node3D
## A garage where the breakdown lorry takes the cars: two gates, an office, and a yard down to the road. Everything is
## drawn here. Its origin is on the floor, in the middle of the front, which looks towards +z; x goes to the right for
## someone who faces it.

const HALF := 6.0  ## half its width (m)
const DEPTH := 9.5
const EAVES := 4.2  ## height of the walls (m)
const RIDGE := 6.2
const OVERHANG := Vector2(0.55, 0.7)  ## of the roof, at the sides and in front (m)
const WALL := 0.25  ## thickness (m)
const GATES: Array[Vector2] = [Vector2(-5.2, -1.8), Vector2(-1.2, 2.2)]  ## from left to right; the first one opens (m)
const GATE_HEIGHT := 3.0
const LEAVES := 6  ## parts of the gate that rolls up
const YARD := Vector2(-5.7, 2.7)  ## its sides at the gates; it widens towards the road (m)
const FLARE := 2.2  ## by this much on either side (m)
const COLUMNS := 6  ## of the grid of heights of the yard
const SEEN := 1500.0  ## from this far (m)
const SMALL := 260.0  ## and what is inside (m)
const FLOOR := Color(0.55, 0.56, 0.58)
const GREY := Color(0.20, 0.21, 0.22)
const WHITE := Color(0.80, 0.80, 0.78)
const BLUE := Color(0.02, 0.07, 0.20)

static var _paint: ShaderMaterial
static var _lit: ShaderMaterial  ## letters and lamps, brighter at night

var open := 0.0:  ## of the gate that rolls up: 0 closed, 1 open
	set(share):
		open = share
		_roll_up()
var _leaves: Array[MeshInstance3D] = []
var _gate := CollisionShape3D.new()
var _lamp := OmniLight3D.new()


## colour: of the walls; yard: heights of the ground to be covered, in rows from the gates to the road, each from left
## to right (m, from the floor); reach: length of each column (m); depth: of the lowest ground around, under the floor (m).
func _init(colour: Color, yard: Array, reach: Array, depth: float) -> void:
	if _paint == null:
		_prepare()
	_add(_walls(colour, depth), SEEN)
	_add(_inside(), SMALL)
	_add(_fittings(), SMALL)
	_add(_yard(yard, reach), SEEN).name = "yard"
	_build_gates()
	_write("GARAGE", 0.62, Vector3(0, 4.03, 0.10))
	_write("RÉPARATION · DÉPANNAGE 24 H/24", 0.17, Vector3(0, 3.60, 0.10))
	_build_shapes()
	_lamp.position = Vector3(-2.6, 3.3, -3.6)
	_lamp.light_color = Color(1.0, 0.95, 0.86)
	_lamp.omni_range = 11.0
	_lamp.light_energy = 2.6
	_lamp.shadow_enabled = true
	add_child(_lamp)
	open = 0.0


## The gate comes down by itself.
func close() -> void:
	create_tween().tween_property(self, "open", 0.0, 1.5).set_delay(0.8)


static func _prepare() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://shaders/lift.gdshader")
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.92, 0.90)
	white.roughness = 0.5
	white.emission_enabled = true
	white.emission = Color(1.0, 0.97, 0.90)
	_lit = Materials.relight(white)
	light_up(0.0)


## The letters of all the garages. share: 1 at night.
static func light_up(share: float) -> void:
	if _lit:
		_lit.set_shader_parameter("lamp_strength", 1.6 * share)


## Middle of the gate that opens.
static func gate_x() -> float:
	return (GATES[0].x + GATES[0].y) / 2.0


## What it covers of the ground, and its yard as far as this.
static func bounds(length: float) -> Array[Rect2]:
	return [
		Rect2(-HALF - 0.8, -DEPTH - 0.8, HALF * 2.0 + 1.6, DEPTH + 1.6),
		Rect2(YARD.x - FLARE, 0.0, YARD.y - YARD.x + FLARE * 2.0, length)]


## A place of the yard, on the ground of its grid. row, column: 0 to 1, from the gates to the road, from left to right.
static func yard_place(row: float, column: float, length: float) -> Vector2:
	return Vector2(lerpf(YARD.x - FLARE * row * row, YARD.y + FLARE * row * row, column), length * row)


# ------------------------------------------------------------------ the building

func _add(mesh: Mesh, seen: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = seen
	add_child(node)
	return node


static func _roof_height(x: float) -> float:
	return RIDGE - absf(x) * (RIDGE - EAVES) / HALF


static func _walls(colour: Color, depth: float) -> ArrayMesh:
	var shapes := TexturedShapes.new()
	var plinth := colour * 0.45
	# the front, around the gates, then above them
	for part: Vector2 in [Vector2(-HALF, GATES[0].x), Vector2(GATES[0].y, GATES[1].x), Vector2(GATES[1].y, HALF)]:
		shapes.front("v_plaster", Vector2(part.x, 0.0), Vector2(part.y, GATE_HEIGHT), 0.0, colour)
		shapes.front("v_plaster", Vector2(part.x, 0.0), Vector2(part.y, 0.75), 0.015, plinth)
	shapes.face("v_plaster", [Vector3(-HALF, GATE_HEIGHT, 0), Vector3(HALF, GATE_HEIGHT, 0), Vector3(HALF, EAVES, 0),
		Vector3(0, RIDGE, 0), Vector3(-HALF, EAVES, 0)], colour)
	for gate in GATES:  # thickness of the wall
		shapes.box("v_plaster", Vector3(gate.x - 0.08, 0, -WALL), Vector3(gate.x, GATE_HEIGHT, 0.03), GREY)
		shapes.box("v_plaster", Vector3(gate.y, 0, -WALL), Vector3(gate.y + 0.08, GATE_HEIGHT, 0.03), GREY)
		shapes.box("v_plaster", Vector3(gate.x - 0.08, GATE_HEIGHT, -WALL), Vector3(gate.y + 0.08, GATE_HEIGHT + 0.12, 0.03), GREY)
	shapes.face("v_plaster", [Vector3(HALF, 0, -DEPTH), Vector3(-HALF, 0, -DEPTH), Vector3(-HALF, EAVES, -DEPTH),
		Vector3(0, RIDGE, -DEPTH), Vector3(HALF, EAVES, -DEPTH)], colour)
	for side: float in [1.0, -1.0]:
		var x := HALF * side
		var from := 0.0 if side > 0.0 else -DEPTH
		var to := -DEPTH - from
		shapes.face("v_plaster", [Vector3(x, 0, from), Vector3(x, 0, to), Vector3(x, EAVES, to), Vector3(x, EAVES, from)], colour)
		x += 0.015 * side
		shapes.face("v_plaster", [Vector3(x, 0, from), Vector3(x, 0, to), Vector3(x, 0.75, to), Vector3(x, 0.75, from)], plinth)
		_add_roof_side(shapes, side)
	shapes.box("concrete", Vector3(-HALF - 0.1, -depth - 0.4, -DEPTH - 0.1), Vector3(HALF + 0.1, 0.0, 0.05), FLOOR)
	return shapes.mesh()


static func _add_roof_side(shapes: TexturedShapes, side: float) -> void:
	var edge := (HALF + OVERHANG.x) * side
	var low := _roof_height(edge)
	var front := OVERHANG.y
	var back := -DEPTH - 0.4
	var thick := Vector3(0, 0.16, 0)
	var ends: Array[Vector3] = [Vector3(edge, low, front), Vector3(edge, low, back), Vector3(0, RIDGE, back), Vector3(0, RIDGE, front)]
	if side < 0.0:
		ends = [ends[1], ends[0], ends[3], ends[2]]
	shapes.face("v_metal", ends.map(func(p: Vector3) -> Vector3: return p + thick), Color(0.16, 0.10, 0.08))
	shapes.face("v_wood", [ends[3], ends[2], ends[1], ends[0]], Color(0.30, 0.21, 0.13))
	for k in 4:  # its edges
		if k != 2:
			var next := (k + 1) % 4
			shapes.face("v_wood", [ends[k], ends[next], ends[next] + thick, ends[k] + thick], Color(0.22, 0.14, 0.09))


## White walls, seen when the gate is open.
static func _inside() -> ArrayMesh:
	var shapes := TexturedShapes.new()
	var x := HALF - WALL
	var back := -DEPTH + WALL
	var top := 4.0
	shapes.front("v_plaster", Vector2(-x, 0), Vector2(x, top), back, WHITE)
	shapes.face("v_plaster", [Vector3(-x, 0, -WALL), Vector3(-x, 0, back), Vector3(-x, top, back), Vector3(-x, top, -WALL)], WHITE)
	shapes.face("v_plaster", [Vector3(x, 0, back), Vector3(x, 0, -WALL), Vector3(x, top, -WALL), Vector3(x, top, back)], WHITE)
	shapes.face("v_plaster", [Vector3(-x, top, back), Vector3(x, top, back), Vector3(x, top, -WALL), Vector3(-x, top, -WALL)], WHITE)
	shapes.face("v_plaster", [Vector3(x, 0, -WALL), Vector3(-x, 0, -WALL), Vector3(-x, top, -WALL), Vector3(x, top, -WALL)], WHITE)
	return shapes.mesh()


## What is painted: the closed gate, the office, the sign, and the tools at the back.
static func _fittings() -> ArrayMesh:
	var shapes := PaintedShapes.new()
	var gate := GATES[1]
	for k in LEAVES:
		_add_leaf(shapes, Vector3((gate.x + gate.y) / 2.0, GATE_HEIGHT * (k + 0.5) / LEAVES, -WALL * 0.6), k)
	shapes.use(BLUE, 0.0, 0.4).box(Vector3(0, 3.95, 0.045), Vector3(5.4, 1.1, 0.09))
	# the office: door and window, in white frames
	for opening: Array in [[Vector2(3.35, 1.05), Vector2(0.95, 2.1)], [Vector2(4.85, 1.5), Vector2(1.35, 1.2)]]:
		var middle: Vector2 = opening[0]
		var size: Vector2 = opening[1]
		shapes.use(Color(0.62, 0.62, 0.60), 0.0, 0.4).box(Vector3(middle.x, middle.y, 0.03), Vector3(size.x, size.y, 0.06))
		shapes.glass().box(Vector3(middle.x, middle.y + 0.02, 0.045), Vector3(size.x - 0.16, size.y - 0.18, 0.05))
	for k in 3:  # tyres to be thrown away
		shapes.use(PaintedShapes.RUBBER, 0.0, 0.8).tube(Vector3(5.5, 0.02 + k * 0.23, 0.55), Vector3(5.5, 0.23 + k * 0.23, 0.55), 0.32, 0.32, 14)
	# workbench, tool trolley, shelves, tyres, a two-post lift behind the other gate
	shapes.use(PaintedShapes.WOOD, 0.0, 0.7).box(Vector3(-3.6, 0.92, -8.7), Vector3(3.6, 0.07, 0.7))
	shapes.steel().box(Vector3(-3.6, 0.45, -8.8), Vector3(3.4, 0.85, 0.45))
	shapes.use(Color(0.45, 0.02, 0.02), 0.0, 0.35).box(Vector3(-1.3, 0.55, -8.6), Vector3(0.75, 1.0, 0.5))
	shapes.use(BLUE * 2.0, 0.0, 0.5).box(Vector3(-3.6, 1.9, -9.18), Vector3(3.2, 1.1, 0.03))
	for k in 9:
		shapes.steel().box(Vector3(-5.0 + k * 0.35, 1.9 + 0.12 * (k % 3), -9.14), Vector3(0.05, 0.45 - 0.08 * (k % 2), 0.03))
	for x: float in [-0.6, 2.4]:
		shapes.use(Color(0.55, 0.30, 0.01), 0.0, 0.4).box(Vector3(x, 1.45, -4.6), Vector3(0.28, 2.9, 0.32))
	for k in 4:
		shapes.use(PaintedShapes.RUBBER, 0.0, 0.8).tube(Vector3(-5.35, k * 0.22, -7.2), Vector3(-5.35, 0.20 + k * 0.22, -7.2), 0.33, 0.33, 14)
	shapes.use(Color(0.9, 0.9, 0.86), 0.0, 0.3).box(Vector3(-3.5, 3.95, -4.5), Vector3(0.2, 0.08, 5.0))
	return shapes.mesh(_paint)


## One part of a gate, with its groove.
static func _add_leaf(shapes: PaintedShapes, middle: Vector3, k: int) -> void:
	var width := GATES[0].y - GATES[0].x
	var height := GATE_HEIGHT / LEAVES
	shapes.use(Color(0.50, 0.52, 0.53), 0.2, 0.45).box(middle, Vector3(width, height - 0.02, 0.05))
	shapes.use(Color(0.22, 0.23, 0.24), 0.2, 0.5).box(middle, Vector3(width, height, 0.03))
	if k == 3:  # a row of small windows
		for n in 4:
			shapes.glass().box(middle + Vector3((n - 1.5) * width / 4.4, 0, 0.01), Vector3(0.55, height * 0.55, 0.05))


func _build_gates() -> void:
	for k in LEAVES:
		var shapes := PaintedShapes.new()
		_add_leaf(shapes, Vector3.ZERO, k)
		_leaves.append(_add(shapes.mesh(_paint), SEEN))


func _roll_up() -> void:
	for k in LEAVES:
		var height := GATE_HEIGHT * ((k + 0.5) / LEAVES + open)
		_leaves[k].position = Vector3(gate_x(), height, -WALL * 0.6)
		_leaves[k].visible = height < GATE_HEIGHT + GATE_HEIGHT / LEAVES * 0.6
	_gate.disabled = open > 0.0
	_lamp.visible = open > 0.0


func _write(words: String, height: float, place: Vector3) -> void:
	var text := TextMesh.new()
	text.text = words
	text.font = Look.bold(800)
	text.font_size = 48
	text.pixel_size = height / 48.0 / 0.72
	text.depth = 0.02
	var letters := _add(text, SEEN if height > 0.3 else SMALL)
	letters.material_override = _lit
	letters.position = place


# ------------------------------------------------------------------ the yard, and what stops the cars

## A slab laid on the ground, from the gates to the asphalt of the road, with edges that go down into the earth.
static func _yard(heights: Array, reach: Array) -> ArrayMesh:
	var shapes := TexturedShapes.new()
	var grid: Array[PackedVector3Array] = []
	for row in heights.size():
		var line := PackedVector3Array()
		for column in COLUMNS:
			var share := float(column) / (COLUMNS - 1)
			var place := yard_place(float(row) / (heights.size() - 1), share, reach[column])
			line.append(Vector3(place.x, heights[row][column], place.y))
		grid.append(line)
	for row in grid.size() - 1:
		for column in COLUMNS - 1:
			var a := grid[row][column]
			var b := grid[row][column + 1]
			var c := grid[row + 1][column + 1]
			var d := grid[row + 1][column]
			shapes.face("concrete", [d, c, b], FLOOR * 0.8)
			shapes.face("concrete", [d, b, a], FLOOR * 0.8)
		for side: int in [0, COLUMNS - 1]:
			var near := grid[row][side]
			var far := grid[row + 1][side]
			var deep := Vector3.DOWN * 0.5
			shapes.face("concrete", [near + deep, far + deep, far, near] if side == 0 else [far + deep, near + deep, near, far], FLOOR * 0.7)
	return shapes.mesh()


func _build_shapes() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Car.GROUND_LAYER
	body.collision_mask = 0
	add_child(body)
	var inner := HALF - WALL / 2.0
	for part: Array in [
		[Vector3(-inner, 0, -DEPTH / 2.0), Vector3(WALL, EAVES, DEPTH)], [Vector3(inner, 0, -DEPTH / 2.0), Vector3(WALL, EAVES, DEPTH)],
		[Vector3(0, 0, -DEPTH + WALL / 2.0), Vector3(HALF * 2.0, EAVES, WALL)],
		[Vector3((-HALF + GATES[0].x) / 2.0, 0, -WALL / 2.0), Vector3(GATES[0].x + HALF, EAVES, WALL)],
		[Vector3((GATES[0].y + HALF) / 2.0, 0, -WALL / 2.0), Vector3(HALF - GATES[0].y, EAVES, WALL)],
		[Vector3(gate_x(), GATE_HEIGHT, -WALL / 2.0), Vector3(GATES[0].y - GATES[0].x, EAVES - GATE_HEIGHT, WALL)],
		[Vector3(0, EAVES, (-DEPTH + OVERHANG.y) / 2.0), Vector3((HALF + OVERHANG.x) * 2.0, 0.6, DEPTH + OVERHANG.y)],
		[Vector3(0, -0.5, -DEPTH / 2.0), Vector3(HALF * 2.0, 0.5, DEPTH)],
	]:
		var shape := CollisionShape3D.new()
		_shape_box(shape, part[0], part[1])
		body.add_child(shape)
	_shape_box(_gate, Vector3(gate_x(), 0, -WALL * 0.6), Vector3(GATES[0].y - GATES[0].x, GATE_HEIGHT, 0.1))
	body.add_child(_gate)
	var ground := CollisionShape3D.new()
	ground.shape = (get_node("yard") as MeshInstance3D).mesh.create_trimesh_shape()
	body.add_child(ground)


## foot: middle of its base.
static func _shape_box(shape: CollisionShape3D, foot: Vector3, size: Vector3) -> void:
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = foot + Vector3.UP * size.y / 2.0
